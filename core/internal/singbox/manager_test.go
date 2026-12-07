package singbox

import (
	"context"
	"encoding/json"
	"fmt"
	"net"
	"os"
	"path/filepath"
	"testing"
	"time"

	"vela-core/internal/sysproxy"
)

type fakeProxyStore struct {
	snap sysproxy.Snapshot
}

func (f *fakeProxyStore) Read() (*sysproxy.Snapshot, error) {
	c := f.snap
	return &c, nil
}

func (f *fakeProxyStore) Write(enable uint32, server, override string, rmServer, rmOverride bool) error {
	f.snap.ProxyEnable = enable
	f.snap.ProxyServer = server
	f.snap.ProxyOverride = override
	f.snap.HasProxyServer = !rmServer
	f.snap.HasProxyOverride = !rmOverride
	return nil
}

func (f *fakeProxyStore) Refresh() error { return nil }

func TestLogRingCapacityAndSubscribe(t *testing.T) {
	ring := NewLogRing(3)
	ch, unsub := ring.Subscribe()
	defer unsub()

	ring.Append("stdout", "line-1")
	ring.Append("stdout", "line-2")
	ring.Append("stdout", "line-3")
	ring.Append("stdout", "line-4")

	recent := ring.Recent()
	if len(recent) != 3 {
		t.Fatalf("expected 3 entries, got %d", len(recent))
	}
	if recent[0].Line != "line-2" || recent[2].Line != "line-4" {
		t.Fatalf("unexpected ring order: %+v", recent)
	}

	e := <-ch
	if e.Line != "line-1" {
		t.Fatalf("expected first streamed log to be line-1, got %q", e.Line)
	}
}

func TestManagerCheckConfigWithRealSingBoxIfPresent(t *testing.T) {
	candidate := filepath.Join("..", "..", "bin", "sing-box.exe")
	if _, err := os.Stat(candidate); err != nil {
		t.Skip("sing-box.exe not present locally; skipping live check test")
	}

	mgr, err := NewManager(candidate, t.TempDir(), sysproxy.NewController(&fakeProxyStore{}))
	if err != nil {
		t.Fatalf("NewManager failed: %v", err)
	}

	validCfg := json.RawMessage(`{
		"log": {"level": "info"},
		"inbounds": [{"type": "mixed", "tag": "mixed-in", "listen": "127.0.0.1", "listen_port": 10808}],
		"outbounds": [{"type": "direct", "tag": "direct"}]
	}`)
	if err := mgr.CheckConfig(context.Background(), validCfg); err != nil {
		t.Fatalf("expected valid config to pass sing-box check, got: %v", err)
	}

	invalidCfg := json.RawMessage(`{"inbounds": [{"type": "unknown-proto"}]}`)
	if err := mgr.CheckConfig(context.Background(), invalidCfg); err == nil {
		t.Fatal("expected invalid config to fail sing-box check")
	}
}

func freeLocalPort(t *testing.T) int {
	t.Helper()
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("reserve port: %v", err)
	}
	defer ln.Close()
	return ln.Addr().(*net.TCPAddr).Port
}

func TestManagerStartAndStopRealSingBoxManualMode(t *testing.T) {
	candidate := filepath.Join("..", "..", "bin", "sing-box.exe")
	if _, err := os.Stat(candidate); err != nil {
		t.Skip("sing-box.exe not present locally; skipping live lifecycle test")
	}

	mixedPort := freeLocalPort(t)
	clashPort := freeLocalPort(t)
	store := &fakeProxyStore{}
	mgr, err := NewManager(candidate, t.TempDir(), sysproxy.NewController(store))
	if err != nil {
		t.Fatalf("NewManager failed: %v", err)
	}

	cfg := json.RawMessage(fmt.Sprintf(`{
		"log": {"level": "info"},
		"inbounds": [{"type": "mixed", "tag": "mixed-in", "listen": "127.0.0.1", "listen_port": %d}],
		"outbounds": [{"type": "direct", "tag": "direct"}],
		"experimental": {"clash_api": {"external_controller": "127.0.0.1:%d", "secret": "testsec"}}
	}`, mixedPort, clashPort))

	ctx, cancel := context.WithTimeout(context.Background(), 12*time.Second)
	defer cancel()

	err = mgr.Start(ctx, StartRequest{
		Config:      cfg,
		Mode:        ModeManual,
		ProxyHost:   "127.0.0.1",
		ProxyPort:   mixedPort,
		ClashPort:   clashPort,
		ClashSecret: "testsec",
	})
	if err != nil {
		t.Fatalf("Start failed: %v", err)
	}

	st := mgr.Status()
	if st.State != StateConnected || st.ClashPort != clashPort {
		t.Fatalf("unexpected connected status: %+v", st)
	}
	if mgr.Clash() == nil {
		t.Fatal("expected Clash API client to be active")
	}
	if _, err := mgr.Clash().GetConnections(ctx); err != nil {
		t.Fatalf("Clash GetConnections failed: %v", err)
	}

	if err := mgr.Stop(); err != nil {
		t.Fatalf("Stop failed: %v", err)
	}
	if mgr.Status().State != StateDisconnected {
		t.Fatalf("expected StateDisconnected after Stop, got %s", mgr.Status().State)
	}
}
