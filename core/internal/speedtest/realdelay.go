package speedtest

import (
	"bytes"
	"context"
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"net"
	"os"
	"os/exec"
	"path/filepath"
	"sync"
	"time"

	"vela-core/internal/clashapi"
	"vela-core/internal/winutil"
)

// ProxyProbeNode describes a sing-box outbound or endpoint to measure end-to-end.
type ProxyProbeNode struct {
	ID         string          `json:"id"`
	Outbound   json.RawMessage `json:"outbound"`
	IsEndpoint bool            `json:"isEndpoint"`
}

// RealDelayResult reports real end-to-end HTTP proxy delay (or error) for one node.
type RealDelayResult struct {
	ID        string `json:"id"`
	LatencyMs int    `json:"latencyMs"`
	Error     string `json:"error,omitempty"`
}

// MeasureRealDelayStream boots an isolated ephemeral sing-box probe (no TUN/SystemProxy),
// runs Clash API URLTest delays concurrently for all nodes, and invokes onResult per node.
func MeasureRealDelayStream(
	ctx context.Context,
	singBoxPath string,
	nodes []ProxyProbeNode,
	testURL string,
	timeoutMs int,
	onResult func(RealDelayResult),
) error {
	if len(nodes) == 0 {
		return nil
	}
	if singBoxPath == "" {
		return errors.New("sing-box binary not found")
	}
	if testURL == "" {
		testURL = "https://www.gstatic.com/generate_204"
	}
	if timeoutMs <= 0 {
		timeoutMs = 4500
	}

	tmpDir, err := os.MkdirTemp("", "vela-probe-*")
	if err != nil {
		return fmt.Errorf("create probe tempdir: %w", err)
	}
	defer os.RemoveAll(tmpDir)

	validNodes := make([]ProxyProbeNode, 0, len(nodes))
	tagByIndex := make(map[int]string)

	// Fast batch config check; if combined fails, validate individually so 1 bad node doesn't break the rest.
	if err := writeAndCheckProbeConfig(ctx, singBoxPath, tmpDir, nodes, 19999, "probe"); err != nil {
		for _, n := range nodes {
			if singleErr := writeAndCheckProbeConfig(ctx, singBoxPath, tmpDir, []ProxyProbeNode{n}, 19999, "probe"); singleErr != nil {
				onResult(RealDelayResult{
					ID:        n.ID,
					LatencyMs: -1,
					Error:     singleErr.Error(),
				})
			} else {
				idx := len(validNodes)
				tagByIndex[idx] = fmt.Sprintf("probe-%d", idx)
				validNodes = append(validNodes, n)
			}
		}
	} else {
		for i, n := range nodes {
			tagByIndex[i] = fmt.Sprintf("probe-%d", i)
			validNodes = append(validNodes, n)
		}
	}

	if len(validNodes) == 0 {
		return nil
	}

	clashPort, err := freePort()
	if err != nil {
		return fmt.Errorf("reserve clash probe port: %w", err)
	}
	secret := randomToken(12)
	cfgPath := filepath.Join(tmpDir, "probe-run.json")
	if err := writeProbeConfigFile(cfgPath, validNodes, clashPort, secret); err != nil {
		return err
	}

	job, err := winutil.NewKillOnCloseJob()
	if err != nil {
		return err
	}
	defer job.Close()

	cmd := exec.CommandContext(ctx, singBoxPath, "run", "-c", cfgPath, "-D", tmpDir)
	configureHiddenProc(cmd)
	var stderrBuf bytes.Buffer
	cmd.Stderr = &stderrBuf
	if err := cmd.Start(); err != nil {
		return fmt.Errorf("start probe sing-box: %w", err)
	}
	_ = job.AssignPID(cmd.Process.Pid)

	waitDone := make(chan struct{})
	go func() {
		_ = cmd.Wait()
		close(waitDone)
	}()
	defer func() {
		if cmd.Process != nil {
			_ = cmd.Process.Kill()
		}
		select {
		case <-waitDone:
		case <-time.After(2 * time.Second):
		}
	}()

	clash := clashapi.NewClient(fmt.Sprintf("http://127.0.0.1:%d", clashPort), secret)
	readyDeadline := time.NewTimer(6 * time.Second)
	defer readyDeadline.Stop()
	ticker := time.NewTicker(80 * time.Millisecond)
	defer ticker.Stop()

ReadyLoop:
	for {
		if clash.Ready(ctx) {
			break ReadyLoop
		}
		select {
		case <-waitDone:
			return fmt.Errorf("probe sing-box exited early: %s", stderrBuf.String())
		case <-readyDeadline.C:
			return errors.New("timed out waiting for probe sing-box Clash API")
		case <-ctx.Done():
			return ctx.Err()
		case <-ticker.C:
		}
	}

	jobs := make(chan int, len(validNodes))
	for i := range validNodes {
		jobs <- i
	}
	close(jobs)

	workers := 8
	if len(validNodes) < workers {
		workers = len(validNodes)
	}

	var wg sync.WaitGroup
	for w := 0; w < workers; w++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			for idx := range jobs {
				if ctx.Err() != nil {
					return
				}
				tag := tagByIndex[idx]
				delay, dErr := clash.TestProxyDelay(ctx, tag, testURL, timeoutMs)
				res := RealDelayResult{
					ID:        validNodes[idx].ID,
					LatencyMs: delay,
				}
				if dErr != nil {
					res.LatencyMs = -1
					res.Error = dErr.Error()
				}
				onResult(res)
			}
		}()
	}
	wg.Wait()
	return nil
}

func writeAndCheckProbeConfig(
	ctx context.Context,
	singBoxPath string,
	dir string,
	nodes []ProxyProbeNode,
	clashPort int,
	secret string,
) error {
	path := filepath.Join(dir, "probe-check.json")
	if err := writeProbeConfigFile(path, nodes, clashPort, secret); err != nil {
		return err
	}
	cctx, cancel := context.WithTimeout(ctx, 5*time.Second)
	defer cancel()
	cmd := exec.CommandContext(cctx, singBoxPath, "check", "-c", path)
	configureHiddenProc(cmd)
	var stderr bytes.Buffer
	cmd.Stderr = &stderr
	if err := cmd.Run(); err != nil {
		msg := stderr.String()
		if msg == "" {
			msg = err.Error()
		}
		return errors.New(msg)
	}
	return nil
}

func writeProbeConfigFile(path string, nodes []ProxyProbeNode, clashPort int, secret string) error {
	outbounds := make([]map[string]any, 0, len(nodes)+1)
	endpoints := make([]map[string]any, 0)

	for i, n := range nodes {
		var m map[string]any
		if err := json.Unmarshal(n.Outbound, &m); err != nil {
			return fmt.Errorf("invalid outbound json for %s: %w", n.ID, err)
		}
		m["tag"] = fmt.Sprintf("probe-%d", i)
		if n.IsEndpoint {
			endpoints = append(endpoints, m)
		} else {
			outbounds = append(outbounds, m)
		}
	}
	outbounds = append(outbounds, map[string]any{
		"type": "direct",
		"tag":  "direct",
	})

	cfg := map[string]any{
		"log": map[string]any{"level": "error"},
		"dns": map[string]any{
			"servers": []map[string]any{
				{"type": "udp", "tag": "probe-dns", "server": "8.8.8.8"},
			},
			"final": "probe-dns",
		},
		"inbounds":  []any{},
		"outbounds": outbounds,
		"route": map[string]any{
			"default_domain_resolver": "probe-dns",
			"final":                   "direct",
		},
		"experimental": map[string]any{
			"clash_api": map[string]any{
				"external_controller": fmt.Sprintf("127.0.0.1:%d", clashPort),
				"secret":              secret,
			},
		},
	}
	if len(endpoints) > 0 {
		cfg["endpoints"] = endpoints
	}

	raw, err := json.Marshal(cfg)
	if err != nil {
		return err
	}
	return os.WriteFile(path, raw, 0o600)
}

func freePort() (int, error) {
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		return 0, err
	}
	defer ln.Close()
	return ln.Addr().(*net.TCPAddr).Port, nil
}

func randomToken(n int) string {
	b := make([]byte, n)
	_, _ = rand.Read(b)
	return hex.EncodeToString(b)
}
