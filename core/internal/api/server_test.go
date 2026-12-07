package api

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"runtime"
	"testing"

	"vela-core/internal/singbox"
	"vela-core/internal/sysproxy"
)

type noopStore struct{}

func (n *noopStore) Read() (*sysproxy.Snapshot, error)               { return &sysproxy.Snapshot{}, nil }
func (n *noopStore) Write(uint32, string, string, bool, bool) error { return nil }
func (n *noopStore) Refresh() error                                 { return nil }

func TestAPIAuthAndHealthAndPing(t *testing.T) {
	mgr, err := singbox.NewManager("", t.TempDir(), sysproxy.NewController(&noopStore{}))
	if err != nil {
		t.Fatalf("NewManager failed: %v", err)
	}
	srv := NewServer(Config{
		Manager: mgr,
		Token:   "secret-token",
	})
	ts := httptest.NewServer(srv.Handler())
	defer ts.Close()

	// Unauthenticated request rejected
	resp, err := http.Get(ts.URL + "/health")
	if err != nil {
		t.Fatalf("GET /health error: %v", err)
	}
	resp.Body.Close()
	if resp.StatusCode != http.StatusUnauthorized {
		t.Fatalf("expected 401 without token, got %d", resp.StatusCode)
	}

	// Authenticated request accepted
	req, _ := http.NewRequest(http.MethodGet, ts.URL+"/health", nil)
	req.Header.Set("Authorization", "Bearer secret-token")
	resp, err = http.DefaultClient.Do(req)
	if err != nil {
		t.Fatalf("GET /health authed error: %v", err)
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		t.Fatalf("expected 200 with token, got %d", resp.StatusCode)
	}

	// Ping endpoint returns bounded structure
	pingBody := bytes.NewBufferString(`{"targets":[{"id":"bad","host":"","port":0}],"timeoutMs":500}`)
	pingReq, _ := http.NewRequest(http.MethodPost, ts.URL+"/ping", pingBody)
	pingReq.Header.Set("Authorization", "Bearer secret-token")
	pingResp, err := http.DefaultClient.Do(pingReq)
	if err != nil {
		t.Fatalf("POST /ping error: %v", err)
	}
	defer pingResp.Body.Close()
	if pingResp.StatusCode != http.StatusOK {
		t.Fatalf("expected 200 on /ping, got %d", pingResp.StatusCode)
	}
	var parsed struct {
		Results []struct {
			ID        string `json:"id"`
			LatencyMs int    `json:"latencyMs"`
		} `json:"results"`
	}
	if err := json.NewDecoder(pingResp.Body).Decode(&parsed); err != nil {
		t.Fatalf("decode ping response: %v", err)
	}
	if len(parsed.Results) != 1 || parsed.Results[0].LatencyMs != -1 {
		t.Fatalf("unexpected ping results: %+v", parsed.Results)
	}

	// Processes endpoint lists running process names on Windows
	procReq, _ := http.NewRequest(http.MethodGet, ts.URL+"/processes", nil)
	procReq.Header.Set("Authorization", "Bearer secret-token")
	procResp, err := http.DefaultClient.Do(procReq)
	if err != nil {
		t.Fatalf("GET /processes error: %v", err)
	}
	defer procResp.Body.Close()
	if procResp.StatusCode != http.StatusOK {
		t.Fatalf("expected 200 on /processes, got %d", procResp.StatusCode)
	}
	var procBody struct {
		Processes []string `json:"processes"`
	}
	if err := json.NewDecoder(procResp.Body).Decode(&procBody); err != nil {
		t.Fatalf("decode processes: %v", err)
	}
	if runtime.GOOS == "windows" && len(procBody.Processes) == 0 {
		t.Fatalf("expected non-empty processes list on Windows")
	}

	// Startup status endpoint responds cleanly
	stReq, _ := http.NewRequest(http.MethodGet, ts.URL+"/startup", nil)
	stReq.Header.Set("Authorization", "Bearer secret-token")
	stResp, err := http.DefaultClient.Do(stReq)
	if err != nil {
		t.Fatalf("GET /startup error: %v", err)
	}
	defer stResp.Body.Close()
	if stResp.StatusCode != http.StatusOK {
		t.Fatalf("expected 200 on /startup, got %d", stResp.StatusCode)
	}
}
