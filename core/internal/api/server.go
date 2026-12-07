package api

import (
	"context"
	"crypto/subtle"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"net/url"
	"os"
	"strings"
	"sync"
	"time"

	"vela-core/internal/singbox"
	"vela-core/internal/speedtest"
	"vela-core/internal/winutil"
)

type Server struct {
	manager    *singbox.Manager
	token      string
	boundAddr  string
	singBoxArg string
	workDir    string
	parentPID  int
	onShutdown func()
	mux        *http.ServeMux
}

type Config struct {
	Manager    *singbox.Manager
	Token      string
	BoundAddr  string
	SingBoxArg string
	WorkDir    string
	ParentPID  int
	OnShutdown func()
}

func NewServer(cfg Config) *Server {
	s := &Server{
		manager:    cfg.Manager,
		token:      cfg.Token,
		boundAddr:  cfg.BoundAddr,
		singBoxArg: cfg.SingBoxArg,
		workDir:    cfg.WorkDir,
		parentPID:  cfg.ParentPID,
		onShutdown: cfg.OnShutdown,
		mux:        http.NewServeMux(),
	}
	s.routes()
	return s
}

func (s *Server) Handler() http.Handler {
	return s.authMiddleware(s.mux)
}

func (s *Server) SetBoundAddr(addr string) {
	s.boundAddr = addr
}

func (s *Server) routes() {
	s.mux.HandleFunc("GET /health", s.handleHealth)
	s.mux.HandleFunc("GET /status", s.handleStatus)
	s.mux.HandleFunc("POST /config/check", s.handleCheckConfig)
	s.mux.HandleFunc("POST /connect", s.handleConnect)
	s.mux.HandleFunc("POST /disconnect", s.handleDisconnect)
	s.mux.HandleFunc("GET /connections", s.handleConnections)
	s.mux.HandleFunc("DELETE /connections", s.handleCloseConnections)
	s.mux.HandleFunc("POST /delay", s.handleProxyDelay)
	s.mux.HandleFunc("POST /ping", s.handlePing)
	s.mux.HandleFunc("POST /ping/real", s.handleRealPingStream)
	s.mux.HandleFunc("GET /ipcheck", s.handleIPCheck)
	s.mux.HandleFunc("GET /processes", s.handleProcesses)
	s.mux.HandleFunc("GET /startup", s.handleGetStartup)
	s.mux.HandleFunc("POST /startup", s.handleSetStartup)
	s.mux.HandleFunc("GET /logs", s.handleLogs)
	s.mux.HandleFunc("DELETE /logs", s.handleClearLogs)
	s.mux.HandleFunc("GET /logs/stream", s.handleLogsStream)
	s.mux.HandleFunc("POST /elevate", s.handleElevate)
	s.mux.HandleFunc("POST /shutdown", s.handleShutdown)
}

func (s *Server) authMiddleware(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if s.token != "" {
			provided := ""
			authHeader := r.Header.Get("Authorization")
			if strings.HasPrefix(authHeader, "Bearer ") {
				provided = strings.TrimPrefix(authHeader, "Bearer ")
			} else if q := r.URL.Query().Get("token"); q != "" {
				provided = q
			}
			if subtle.ConstantTimeCompare([]byte(provided), []byte(s.token)) != 1 {
				writeJSON(w, http.StatusUnauthorized, map[string]string{"error": "unauthorized"})
				return
			}
		}
		next.ServeHTTP(w, r)
	})
}

func (s *Server) handleHealth(w http.ResponseWriter, r *http.Request) {
	st := s.manager.Status()
	writeJSON(w, http.StatusOK, map[string]any{
		"ok":             true,
		"state":          st.State,
		"isAdmin":        st.IsAdmin,
		"singBoxFound":   st.SingBoxPath != "",
		"singBoxVersion": st.SingBoxVersion,
	})
}

func (s *Server) handleStatus(w http.ResponseWriter, r *http.Request) {
	writeJSON(w, http.StatusOK, s.manager.Status())
}

func (s *Server) handleCheckConfig(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Config json.RawMessage `json:"config"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"valid": false, "error": err.Error()})
		return
	}
	if err := s.manager.CheckConfig(r.Context(), body.Config); err != nil {
		writeJSON(w, http.StatusOK, map[string]any{"valid": false, "error": err.Error()})
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"valid": true})
}

func (s *Server) handleConnect(w http.ResponseWriter, r *http.Request) {
	var req singbox.StartRequest
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]string{"error": err.Error()})
		return
	}
	if err := s.manager.Start(r.Context(), req); err != nil {
		code := "START_FAILED"
		status := http.StatusBadRequest
		if errors.Is(err, singbox.ErrElevationRequired) {
			code = "ELEVATION_REQUIRED"
			status = http.StatusConflict
		} else if errors.Is(err, singbox.ErrSingBoxNotFound) {
			code = "SINGBOX_NOT_FOUND"
			status = http.StatusPreconditionFailed
		}
		writeJSON(w, status, map[string]string{"error": err.Error(), "code": code})
		return
	}
	writeJSON(w, http.StatusOK, s.manager.Status())
}

func (s *Server) handleDisconnect(w http.ResponseWriter, r *http.Request) {
	if err := s.manager.Stop(); err != nil {
		writeJSON(w, http.StatusInternalServerError, map[string]string{"error": err.Error()})
		return
	}
	writeJSON(w, http.StatusOK, s.manager.Status())
}

func (s *Server) handleConnections(w http.ResponseWriter, r *http.Request) {
	clash := s.manager.Clash()
	if clash == nil {
		writeJSON(w, http.StatusOK, map[string]any{
			"downloadTotal": 0,
			"uploadTotal":   0,
			"connections":   []any{},
		})
		return
	}
	conns, err := clash.GetConnections(r.Context())
	if err != nil {
		writeJSON(w, http.StatusBadGateway, map[string]string{"error": err.Error()})
		return
	}
	writeJSON(w, http.StatusOK, conns)
}

func (s *Server) handleCloseConnections(w http.ResponseWriter, r *http.Request) {
	clash := s.manager.Clash()
	if clash == nil {
		writeJSON(w, http.StatusOK, map[string]bool{"ok": true})
		return
	}
	if err := clash.CloseAllConnections(r.Context()); err != nil {
		writeJSON(w, http.StatusBadGateway, map[string]string{"error": err.Error()})
		return
	}
	writeJSON(w, http.StatusOK, map[string]bool{"ok": true})
}

func (s *Server) handleProxyDelay(w http.ResponseWriter, r *http.Request) {
	clash := s.manager.Clash()
	if clash == nil {
		writeJSON(w, http.StatusConflict, map[string]string{"error": "core is not connected"})
		return
	}
	var body struct {
		Tag       string `json:"tag"`
		URL       string `json:"url"`
		TimeoutMs int    `json:"timeoutMs"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]string{"error": err.Error()})
		return
	}
	if body.Tag == "" {
		body.Tag = "proxy"
	}
	delay, err := clash.TestProxyDelay(r.Context(), body.Tag, body.URL, body.TimeoutMs)
	if err != nil {
		writeJSON(w, http.StatusOK, map[string]any{"delayMs": -1, "error": err.Error()})
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"delayMs": delay})
}

func (s *Server) handlePing(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Targets   []speedtest.Target `json:"targets"`
		TimeoutMs int                `json:"timeoutMs"`
		Workers   int                `json:"workers"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]string{"error": err.Error()})
		return
	}
	timeout := time.Duration(body.TimeoutMs) * time.Millisecond
	if timeout <= 0 {
		timeout = 3 * time.Second
	}
	results := speedtest.MeasureTCPBatch(r.Context(), body.Targets, timeout, body.Workers)
	writeJSON(w, http.StatusOK, map[string]any{"results": results})
}

func (s *Server) handleRealPingStream(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Nodes     []speedtest.ProxyProbeNode `json:"nodes"`
		TestURL   string                     `json:"testUrl"`
		TimeoutMs int                        `json:"timeoutMs"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]string{"error": err.Error()})
		return
	}

	w.Header().Set("Content-Type", "application/x-ndjson")
	w.Header().Set("Cache-Control", "no-cache")
	w.WriteHeader(http.StatusOK)

	flusher, _ := w.(http.Flusher)
	var writeMu sync.Mutex

	err := speedtest.MeasureRealDelayStream(
		r.Context(),
		s.manager.SingBoxPath(),
		body.Nodes,
		body.TestURL,
		body.TimeoutMs,
		func(res speedtest.RealDelayResult) {
			line, mErr := json.Marshal(res)
			if mErr != nil {
				return
			}
			writeMu.Lock()
			_, _ = w.Write(line)
			_, _ = w.Write([]byte("\n"))
			if flusher != nil {
				flusher.Flush()
			}
			writeMu.Unlock()
		},
	)
	if err != nil {
		line, _ := json.Marshal(map[string]string{"error": err.Error()})
		writeMu.Lock()
		_, _ = w.Write(line)
		_, _ = w.Write([]byte("\n"))
		if flusher != nil {
			flusher.Flush()
		}
		writeMu.Unlock()
	}
}

func (s *Server) handleIPCheck(w http.ResponseWriter, r *http.Request) {
	st := s.manager.Status()
	transport := &http.Transport{}
	viaProxy := false

	if st.State == singbox.StateConnected {
		if st.Mode == singbox.ModeTun {
			viaProxy = true
		} else if port := s.manager.ActiveProxyPort(); port > 0 {
			proxyURL, _ := url.Parse(fmt.Sprintf("http://127.0.0.1:%d", port))
			transport.Proxy = http.ProxyURL(proxyURL)
			viaProxy = true
		}
	}

	client := &http.Client{
		Transport: transport,
		Timeout:   6 * time.Second,
	}

	providers := []struct {
		name string
		url  string
	}{
		{"ipwho.is", "https://ipwho.is/"},
		{"ipinfo.io", "https://ipinfo.io/json"},
		{"ipify.org", "https://api.ipify.org?format=json"},
	}

	var lastErr error
	for _, p := range providers {
		info, err := fetchIPFromProvider(r.Context(), client, p.name, p.url)
		if err != nil {
			lastErr = err
			continue
		}
		info["viaProxy"] = viaProxy
		info["provider"] = p.name
		writeJSON(w, http.StatusOK, info)
		return
	}

	msg := "all IP check providers failed"
	if lastErr != nil {
		msg = lastErr.Error()
	}
	writeJSON(w, http.StatusBadGateway, map[string]string{"error": msg})
}

func fetchIPFromProvider(ctx context.Context, client *http.Client, name, rawURL string) (map[string]any, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, rawURL, nil)
	if err != nil {
		return nil, err
	}
	req.Header.Set("User-Agent", "VelaVPN/1.0")
	resp, err := client.Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		return nil, fmt.Errorf("%s returned HTTP %d", name, resp.StatusCode)
	}

	var payload map[string]any
	if err := json.NewDecoder(resp.Body).Decode(&payload); err != nil {
		return nil, err
	}
	ip, _ := payload["ip"].(string)
	if strings.TrimSpace(ip) == "" {
		return nil, fmt.Errorf("%s returned empty IP", name)
	}

	out := map[string]any{
		"ip":          ip,
		"country":     "",
		"countryCode": "",
		"city":        "",
		"isp":         "",
		"org":         "",
		"asn":         0,
	}

	switch name {
	case "ipwho.is":
		out["country"], _ = payload["country"].(string)
		out["countryCode"], _ = payload["country_code"].(string)
		out["city"], _ = payload["city"].(string)
		if conn, ok := payload["connection"].(map[string]any); ok {
			out["isp"], _ = conn["isp"].(string)
			out["org"], _ = conn["org"].(string)
			if asnNum, ok := conn["asn"].(float64); ok {
				out["asn"] = int(asnNum)
			}
		}
	case "ipinfo.io":
		cc, _ := payload["country"].(string)
		out["countryCode"] = cc
		out["country"] = cc
		out["city"], _ = payload["city"].(string)
		org, _ := payload["org"].(string)
		out["org"] = org
		out["isp"] = org
	}
	return out, nil
}

func (s *Server) handleProcesses(w http.ResponseWriter, r *http.Request) {
	procs, err := winutil.ListProcessNames()
	if err != nil {
		writeJSON(w, http.StatusInternalServerError, map[string]string{"error": err.Error()})
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"processes": procs})
}

func (s *Server) handleGetStartup(w http.ResponseWriter, r *http.Request) {
	enabled, err := winutil.GetStartupEnabled("VelaVPN")
	if err != nil {
		writeJSON(w, http.StatusInternalServerError, map[string]string{"error": err.Error()})
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"enabled": enabled})
}

func (s *Server) handleSetStartup(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Enabled        bool   `json:"enabled"`
		ExecutablePath string `json:"executablePath"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]string{"error": err.Error()})
		return
	}
	if err := winutil.SetStartupEnabled("VelaVPN", body.ExecutablePath, body.Enabled); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]string{"error": err.Error()})
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"enabled": body.Enabled})
}

func (s *Server) handleLogs(w http.ResponseWriter, r *http.Request) {
	writeJSON(w, http.StatusOK, map[string]any{"entries": s.manager.Logs().Recent()})
}

func (s *Server) handleClearLogs(w http.ResponseWriter, r *http.Request) {
	s.manager.Logs().Clear()
	writeJSON(w, http.StatusOK, map[string]bool{"ok": true})
}

func (s *Server) handleLogsStream(w http.ResponseWriter, r *http.Request) {
	flusher, ok := w.(http.Flusher)
	if !ok {
		http.Error(w, "streaming unsupported", http.StatusInternalServerError)
		return
	}
	w.Header().Set("Content-Type", "text/event-stream")
	w.Header().Set("Cache-Control", "no-cache")
	w.Header().Set("Connection", "keep-alive")

	for _, entry := range s.manager.Logs().Recent() {
		if data, err := json.Marshal(entry); err == nil {
			_, _ = fmt.Fprintf(w, "data: %s\n\n", data)
		}
	}
	flusher.Flush()

	ch, unsub := s.manager.Logs().Subscribe()
	defer unsub()

	keepAlive := time.NewTicker(15 * time.Second)
	defer keepAlive.Stop()

	for {
		select {
		case <-r.Context().Done():
			return
		case entry, ok := <-ch:
			if !ok {
				return
			}
			if data, err := json.Marshal(entry); err == nil {
				_, _ = fmt.Fprintf(w, "data: %s\n\n", data)
				flusher.Flush()
			}
		case <-keepAlive.C:
			_, _ = fmt.Fprint(w, ": ping\n\n")
			flusher.Flush()
		}
	}
}

func (s *Server) handleElevate(w http.ResponseWriter, r *http.Request) {
	if winutil.IsElevated() {
		writeJSON(w, http.StatusOK, map[string]any{"alreadyAdmin": true})
		return
	}
	exe, err := os.Executable()
	if err != nil {
		writeJSON(w, http.StatusInternalServerError, map[string]string{"error": err.Error()})
		return
	}
	args := []string{
		"--listen", s.boundAddr,
		"--token", s.token,
		"--workdir", s.workDir,
	}
	if s.singBoxArg != "" {
		args = append(args, "--singbox", s.singBoxArg)
	}
	if s.parentPID > 0 {
		args = append(args, "--parent-pid", fmt.Sprintf("%d", s.parentPID))
	}

	_ = s.manager.Stop()
	if err := winutil.LaunchElevated(exe, args); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]string{"error": err.Error()})
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"relaunching": true, "addr": s.boundAddr})
	if s.onShutdown != nil {
		go func() {
			time.Sleep(100 * time.Millisecond)
			s.onShutdown()
		}()
	}
}

func (s *Server) handleShutdown(w http.ResponseWriter, r *http.Request) {
	_ = s.manager.Stop()
	writeJSON(w, http.StatusOK, map[string]bool{"ok": true})
	if s.onShutdown != nil {
		go func() {
			ctx, cancel := context.WithTimeout(context.Background(), 200*time.Millisecond)
			defer cancel()
			<-ctx.Done()
			s.onShutdown()
		}()
	}
}

func writeJSON(w http.ResponseWriter, status int, v any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(v)
}
