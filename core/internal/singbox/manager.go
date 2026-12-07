package singbox

import (
	"bufio"
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"sync"
	"time"

	"vela-core/internal/clashapi"
	"vela-core/internal/sysproxy"
	"vela-core/internal/winutil"
)

type State string

const (
	StateDisconnected State = "disconnected"
	StateConnecting   State = "connecting"
	StateConnected    State = "connected"
	StateError        State = "error"
)

type Mode string

const (
	ModeSystemProxy Mode = "system_proxy"
	ModeTun         Mode = "tun"
	ModeManual      Mode = "manual"
)

var (
	ErrElevationRequired = errors.New("administrator privileges are required for TUN mode")
	ErrSingBoxNotFound   = errors.New("sing-box binary not found")
)

type StartRequest struct {
	Config      json.RawMessage `json:"config"`
	Mode        Mode            `json:"mode"`
	ProxyHost   string          `json:"proxyHost"`
	ProxyPort   int             `json:"proxyPort"`
	ProxyBypass string          `json:"proxyBypass"`
	ClashPort   int             `json:"clashPort"`
	ClashSecret string          `json:"clashSecret"`
	KillSwitch  bool            `json:"killSwitch"`
}

type Status struct {
	State          State  `json:"state"`
	Mode           Mode   `json:"mode"`
	ConnectedSince string `json:"connectedSince,omitempty"`
	UptimeSeconds  int64  `json:"uptimeSeconds"`
	UpBps          int64  `json:"upBps"`
	DownBps        int64  `json:"downBps"`
	UploadTotal    int64  `json:"uploadTotal"`
	DownloadTotal  int64  `json:"downloadTotal"`
	IsAdmin        bool   `json:"isAdmin"`
	SingBoxPath    string `json:"singBoxPath"`
	SingBoxVersion string `json:"singBoxVersion,omitempty"`
	ClashPort      int    `json:"clashPort"`
	LastError      string `json:"lastError,omitempty"`
}

// Manager supervises the sing-box process, WinINet System Proxy, and telemetry streams.
type Manager struct {
	singBoxPath string
	workDir     string
	proxyCtrl   *sysproxy.Controller
	logs        *LogRing

	opMu sync.Mutex

	mu            sync.RWMutex
	state         State
	mode          Mode
	startedAt     time.Time
	upBps         int64
	downBps       int64
	uploadTotal   int64
	downloadTotal int64
	lastError     string
	clashPort     int
	clashSecret   string
	proxyPort     int
	killSwitch    bool
	lastReq       *StartRequest
	clashClient   *clashapi.Client
	singBoxVer    string

	cmd           *exec.Cmd
	job           *winutil.JobObject
	proxySnapshot *sysproxy.Snapshot
	heldSnapshot  *sysproxy.Snapshot
	trafficCancel context.CancelFunc
	waitDone      chan struct{}
}

// NewManager creates a sing-box lifecycle Manager.
func NewManager(singBoxPath, workDir string, proxyCtrl *sysproxy.Controller) (*Manager, error) {
	if workDir == "" {
		workDir = filepath.Join(os.TempDir(), "vela-vpn")
	}
	if err := os.MkdirAll(workDir, 0o755); err != nil {
		return nil, fmt.Errorf("create workdir %s: %w", workDir, err)
	}
	if proxyCtrl == nil {
		proxyCtrl = sysproxy.NewController(nil)
	}

	m := &Manager{
		singBoxPath: singBoxPath,
		workDir:     workDir,
		proxyCtrl:   proxyCtrl,
		logs:        NewLogRing(500),
		state:       StateDisconnected,
		mode:        ModeSystemProxy,
	}
	if singBoxPath != "" {
		if ver, err := m.detectVersion(context.Background()); err == nil {
			m.singBoxVer = ver
		}
	}
	return m, nil
}

func (m *Manager) detectVersion(ctx context.Context) (string, error) {
	if m.singBoxPath == "" {
		return "", ErrSingBoxNotFound
	}
	cctx, cancel := context.WithTimeout(ctx, 3*time.Second)
	defer cancel()
	cmd := exec.CommandContext(cctx, m.singBoxPath, "version")
	configureChildProcess(cmd)
	out, err := cmd.Output()
	if err != nil {
		return "", err
	}
	firstLine := strings.Split(strings.TrimSpace(string(out)), "\n")[0]
	return strings.TrimSpace(firstLine), nil
}

// CheckConfig validates a sing-box JSON configuration using `sing-box check`.
func (m *Manager) CheckConfig(ctx context.Context, rawConfig json.RawMessage) error {
	if m.singBoxPath == "" {
		return ErrSingBoxNotFound
	}
	if len(bytes.TrimSpace(rawConfig)) == 0 {
		return errors.New("empty sing-box configuration")
	}

	tmpFile, err := os.CreateTemp(m.workDir, "check-*.json")
	if err != nil {
		return fmt.Errorf("create temp config: %w", err)
	}
	tmpPath := tmpFile.Name()
	defer os.Remove(tmpPath)

	if _, err := tmpFile.Write(rawConfig); err != nil {
		_ = tmpFile.Close()
		return err
	}
	if err := tmpFile.Close(); err != nil {
		return err
	}

	cctx, cancel := context.WithTimeout(ctx, 5*time.Second)
	defer cancel()
	cmd := exec.CommandContext(cctx, m.singBoxPath, "check", "-c", tmpPath)
	configureChildProcess(cmd)
	var stderr bytes.Buffer
	cmd.Stderr = &stderr
	if err := cmd.Run(); err != nil {
		msg := strings.TrimSpace(stderr.String())
		if msg == "" {
			msg = err.Error()
		}
		return fmt.Errorf("invalid sing-box config: %s", msg)
	}
	return nil
}

// Start validates the config, launches sing-box, and configures Windows proxy if requested.
func (m *Manager) Start(ctx context.Context, req StartRequest) error {
	m.opMu.Lock()
	defer m.opMu.Unlock()

	if m.singBoxPath == "" {
		return ErrSingBoxNotFound
	}
	if req.Mode == "" {
		req.Mode = ModeSystemProxy
	}
	if req.Mode == ModeTun && !winutil.IsElevated() {
		return ErrElevationRequired
	}
	if req.ClashPort <= 0 {
		req.ClashPort = 19090
	}
	if req.ProxyHost == "" {
		req.ProxyHost = "127.0.0.1"
	}
	if req.ProxyPort <= 0 {
		req.ProxyPort = 10808
	}

	if err := m.CheckConfig(ctx, req.Config); err != nil {
		m.setError(err.Error())
		return err
	}

	m.stopLocked()

	reqCopy := req
	m.mu.Lock()
	m.state = StateConnecting
	m.mode = req.Mode
	m.lastError = ""
	m.clashPort = req.ClashPort
	m.clashSecret = req.ClashSecret
	m.proxyPort = req.ProxyPort
	m.killSwitch = req.KillSwitch
	m.lastReq = &reqCopy
	m.upBps = 0
	m.downBps = 0
	m.uploadTotal = 0
	m.downloadTotal = 0
	m.mu.Unlock()

	configPath := filepath.Join(m.workDir, "active-config.json")
	if err := os.WriteFile(configPath, req.Config, 0o600); err != nil {
		m.setError(err.Error())
		return fmt.Errorf("write active config: %w", err)
	}

	job, err := winutil.NewKillOnCloseJob()
	if err != nil {
		m.setError(err.Error())
		return err
	}

	cmd := exec.Command(m.singBoxPath, "run", "-c", configPath, "-D", m.workDir)
	configureChildProcess(cmd)
	stdoutPipe, err := cmd.StdoutPipe()
	if err != nil {
		_ = job.Close()
		return err
	}
	stderrPipe, err := cmd.StderrPipe()
	if err != nil {
		_ = job.Close()
		return err
	}

	m.logs.Append("vela", fmt.Sprintf("Starting sing-box in %s mode...", req.Mode))
	if err := cmd.Start(); err != nil {
		_ = job.Close()
		m.setError(err.Error())
		return fmt.Errorf("launch sing-box: %w", err)
	}

	if err := job.AssignPID(cmd.Process.Pid); err != nil {
		m.logs.Append("vela", fmt.Sprintf("Warning: job assignment failed: %v", err))
	}

	waitDone := make(chan struct{})
	var exitErr error
	go m.pipeLogs("stdout", stdoutPipe)
	go m.pipeLogs("stderr", stderrPipe)
	go func() {
		exitErr = cmd.Wait()
		close(waitDone)
		m.handleUnexpectedExit(cmd, exitErr)
	}()

	clashClient := clashapi.NewClient(fmt.Sprintf("http://127.0.0.1:%d", req.ClashPort), req.ClashSecret)
	if err := m.waitForCoreReady(ctx, clashClient, waitDone, &exitErr); err != nil {
		_ = cmd.Process.Kill()
		<-waitDone
		_ = job.Close()
		m.setError(err.Error())
		return err
	}

	var snap *sysproxy.Snapshot
	if req.Mode == ModeSystemProxy {
		snap, err = m.proxyCtrl.Apply(req.ProxyHost, req.ProxyPort, req.ProxyBypass)
		if err != nil {
			_ = cmd.Process.Kill()
			<-waitDone
			_ = job.Close()
			m.setError(err.Error())
			return err
		}
		m.logs.Append("vela", fmt.Sprintf("Windows system proxy set to %s:%d", req.ProxyHost, req.ProxyPort))
	}

	tCtx, tCancel := context.WithCancel(context.Background())

	m.mu.Lock()
	m.cmd = cmd
	m.job = job
	m.proxySnapshot = snap
	m.clashClient = clashClient
	m.trafficCancel = tCancel
	m.waitDone = waitDone
	m.startedAt = time.Now()
	m.state = StateConnected
	m.lastError = ""
	m.mu.Unlock()

	go m.runTelemetryLoop(tCtx, clashClient)
	m.logs.Append("vela", "Connected")
	return nil
}

func (m *Manager) waitForCoreReady(ctx context.Context, client *clashapi.Client, waitDone <-chan struct{}, exitErr *error) error {
	deadline := time.NewTimer(8 * time.Second)
	defer deadline.Stop()
	ticker := time.NewTicker(120 * time.Millisecond)
	defer ticker.Stop()

	for {
		if client.Ready(ctx) {
			return nil
		}
		select {
		case <-waitDone:
			if *exitErr != nil {
				return fmt.Errorf("sing-box exited unexpectedly: %v", *exitErr)
			}
			return errors.New("sing-box exited immediately after launch")
		case <-deadline.C:
			return errors.New("timed out waiting for sing-box Clash API to become ready")
		case <-ctx.Done():
			return ctx.Err()
		case <-ticker.C:
		}
	}
}

func (m *Manager) handleUnexpectedExit(exitedCmd *exec.Cmd, exitErr error) {
	m.mu.Lock()
	if m.cmd != exitedCmd {
		m.mu.Unlock()
		return
	}
	snap := m.proxySnapshot
	mode := m.mode
	tCancel := m.trafficCancel
	job := m.job
	killSwitch := m.killSwitch && exitErr != nil
	lastReq := m.lastReq

	m.cmd = nil
	m.job = nil
	if killSwitch && snap != nil && m.heldSnapshot == nil {
		m.heldSnapshot = snap
	}
	m.proxySnapshot = nil
	m.clashClient = nil
	m.trafficCancel = nil
	m.upBps = 0
	m.downBps = 0
	if exitErr != nil {
		m.state = StateError
		m.lastError = exitErr.Error()
	} else {
		m.state = StateDisconnected
	}
	m.mu.Unlock()

	if tCancel != nil {
		tCancel()
	}
	if !killSwitch && (mode == ModeSystemProxy || snap != nil) {
		if err := m.proxyCtrl.Restore(snap); err != nil {
			m.logs.Append("vela", fmt.Sprintf("Failed to restore system proxy: %v", err))
		}
	} else if killSwitch {
		m.logs.Append("vela", "Kill Switch: holding proxy fail-closed and attempting auto-reconnect")
	}
	if job != nil {
		_ = job.Close()
	}
	if exitErr != nil {
		m.logs.Append("vela", fmt.Sprintf("sing-box stopped unexpectedly: %v", exitErr))
	}
	if killSwitch && lastReq != nil {
		go m.autoReconnectAfterCrash(*lastReq)
	}
}

func (m *Manager) autoReconnectAfterCrash(req StartRequest) {
	time.Sleep(600 * time.Millisecond)
	m.mu.RLock()
	shouldRetry := m.killSwitch && m.cmd == nil
	m.mu.RUnlock()
	if !shouldRetry {
		return
	}
	ctx, cancel := context.WithTimeout(context.Background(), 12*time.Second)
	defer cancel()
	if err := m.Start(ctx, req); err != nil {
		m.logs.Append("vela", fmt.Sprintf("Kill Switch auto-reconnect failed: %v", err))
	}
}

func (m *Manager) runTelemetryLoop(ctx context.Context, client *clashapi.Client) {
	go func() {
		ticker := time.NewTicker(2 * time.Second)
		defer ticker.Stop()
		for {
			select {
			case <-ctx.Done():
				return
			case <-ticker.C:
				c, err := client.GetConnections(ctx)
				if err == nil {
					m.mu.Lock()
					m.uploadTotal = c.UploadTotal
					m.downloadTotal = c.DownloadTotal
					m.mu.Unlock()
				}
			}
		}
	}()

	for {
		if ctx.Err() != nil {
			return
		}
		_ = client.StreamTraffic(ctx, func(sample clashapi.TrafficSample) {
			m.mu.Lock()
			m.upBps = sample.Up
			m.downBps = sample.Down
			m.mu.Unlock()
		})
		select {
		case <-ctx.Done():
			return
		case <-time.After(500 * time.Millisecond):
		}
	}
}

func (m *Manager) pipeLogs(stream string, r io.Reader) {
	scanner := bufio.NewScanner(r)
	buf := make([]byte, 0, 64*1024)
	scanner.Buffer(buf, 512*1024)
	for scanner.Scan() {
		m.logs.Append(stream, scanner.Text())
	}
}

// Stop disconnects cleanly, restores system proxy, and stops sing-box.
func (m *Manager) Stop() error {
	m.opMu.Lock()
	defer m.opMu.Unlock()
	return m.stopLocked()
}

func (m *Manager) stopLocked() error {
	m.mu.Lock()
	cmd := m.cmd
	job := m.job
	snap := m.proxySnapshot
	held := m.heldSnapshot
	mode := m.mode
	tCancel := m.trafficCancel
	waitDone := m.waitDone

	m.cmd = nil
	m.job = nil
	m.proxySnapshot = nil
	m.heldSnapshot = nil
	m.killSwitch = false
	m.clashClient = nil
	m.trafficCancel = nil
	m.waitDone = nil
	m.upBps = 0
	m.downBps = 0
	m.state = StateDisconnected
	m.mu.Unlock()

	if snap == nil {
		snap = held
	}

	if tCancel != nil {
		tCancel()
	}

	var firstErr error
	if mode == ModeSystemProxy || snap != nil {
		if err := m.proxyCtrl.Restore(snap); err != nil {
			firstErr = err
		} else {
			m.logs.Append("vela", "Restored Windows system proxy")
		}
	}

	if cmd != nil && cmd.Process != nil {
		_ = cmd.Process.Kill()
		if waitDone != nil {
			select {
			case <-waitDone:
			case <-time.After(3 * time.Second):
			}
		}
	}
	if job != nil {
		_ = job.Close()
	}
	return firstErr
}

func (m *Manager) setError(msg string) {
	m.mu.Lock()
	m.state = StateError
	m.lastError = msg
	m.mu.Unlock()
	m.logs.Append("vela", "Error: "+msg)
}

// Status returns a point-in-time snapshot of core state and traffic telemetry.
func (m *Manager) Status() Status {
	m.mu.RLock()
	defer m.mu.RUnlock()

	var uptime int64
	var since string
	if m.state == StateConnected && !m.startedAt.IsZero() {
		uptime = int64(time.Since(m.startedAt).Seconds())
		since = m.startedAt.Format(time.RFC3339)
	}
	return Status{
		State:          m.state,
		Mode:           m.mode,
		ConnectedSince: since,
		UptimeSeconds:  uptime,
		UpBps:          m.upBps,
		DownBps:        m.downBps,
		UploadTotal:    m.uploadTotal,
		DownloadTotal:  m.downloadTotal,
		IsAdmin:        winutil.IsElevated(),
		SingBoxPath:    m.singBoxPath,
		SingBoxVersion: m.singBoxVer,
		ClashPort:      m.clashPort,
		LastError:      m.lastError,
	}
}

// Logs returns the LogRing for reading or streaming logs.
func (m *Manager) Logs() *LogRing {
	return m.logs
}

// Clash returns the active Clash API client if connected.
func (m *Manager) Clash() *clashapi.Client {
	m.mu.RLock()
	defer m.mu.RUnlock()
	return m.clashClient
}

// SingBoxPath returns the configured sing-box executable path.
func (m *Manager) SingBoxPath() string {
	return m.singBoxPath
}

// ActiveProxyPort returns the local mixed inbound port when connected, or 0.
func (m *Manager) ActiveProxyPort() int {
	m.mu.RLock()
	defer m.mu.RUnlock()
	if m.state != StateConnected {
		return 0
	}
	return m.proxyPort
}
