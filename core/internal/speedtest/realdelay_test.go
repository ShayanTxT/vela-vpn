package speedtest

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"sync"
	"testing"
	"time"
)

func TestMeasureRealDelayStreamWithLocalHttpProbe(t *testing.T) {
	candidate := filepath.Join("..", "..", "bin", "sing-box.exe")
	if _, err := os.Stat(candidate); err != nil {
		t.Skip("sing-box.exe not present locally; skipping real delay probe test")
	}

	// Start a local HTTP target returning 204 so the test works offline cleanly.
	targetSrv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusNoContent)
	}))
	defer targetSrv.Close()

	nodes := []ProxyProbeNode{
		{
			ID:       "direct-node",
			Outbound: json.RawMessage(`{"type":"direct"}`),
		},
		{
			ID:       "broken-dummy",
			Outbound: json.RawMessage(`{"type":"vless","server":"127.0.0.1","server_port":1,"uuid":"bad"}`),
		},
	}

	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()

	var mu sync.Mutex
	got := make(map[string]RealDelayResult)
	err := MeasureRealDelayStream(ctx, candidate, nodes, targetSrv.URL, 4000, func(res RealDelayResult) {
		mu.Lock()
		got[res.ID] = res
		mu.Unlock()
	})
	if err != nil {
		t.Fatalf("MeasureRealDelayStream failed: %v", err)
	}

	if r, ok := got["direct-node"]; !ok || r.LatencyMs < 0 {
		t.Fatalf("expected direct-node to succeed, got %+v", r)
	}
	if r, ok := got["broken-dummy"]; !ok || r.LatencyMs != -1 {
		t.Fatalf("expected broken-dummy to fail with -1, got %+v", r)
	}
	_ = fmt.Sprint(got)
}
