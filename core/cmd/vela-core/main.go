package main

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"flag"
	"fmt"
	"net"
	"net/http"
	"os"
	"os/signal"
	"path/filepath"
	"syscall"
	"time"

	"vela-core/internal/api"
	"vela-core/internal/singbox"
	"vela-core/internal/sysproxy"
	"vela-core/internal/winutil"
)

func main() {
	listenAddr := flag.String("listen", "127.0.0.1:0", "HTTP listen address")
	singBoxFlag := flag.String("singbox", "", "Path to sing-box.exe")
	workDirFlag := flag.String("workdir", "", "Runtime working directory")
	tokenFlag := flag.String("token", "", "Bearer auth token (auto-generated if empty)")
	parentPID := flag.Int("parent-pid", 0, "Optional parent process PID to watch")
	flag.Parse()

	singBoxPath := resolveSingBoxPath(*singBoxFlag)
	workDir := *workDirFlag
	if workDir == "" {
		cacheDir, err := os.UserCacheDir()
		if err == nil {
			workDir = filepath.Join(cacheDir, "VelaVPN", "runtime")
		} else {
			workDir = filepath.Join(os.TempDir(), "vela-vpn")
		}
	}

	token := *tokenFlag
	if token == "" {
		token = randomHex(24)
	}

	mgr, err := singbox.NewManager(singBoxPath, workDir, sysproxy.NewController(nil))
	if err != nil {
		fmt.Fprintf(os.Stderr, "vela-core init error: %v\n", err)
		os.Exit(1)
	}

	ln, err := listenWithRetry(*listenAddr, 3*time.Second)
	if err != nil {
		fmt.Fprintf(os.Stderr, "vela-core listen error: %v\n", err)
		os.Exit(1)
	}

	ctx, cancel := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer cancel()

	apiSrv := api.NewServer(api.Config{
		Manager:    mgr,
		Token:      token,
		BoundAddr:  ln.Addr().String(),
		SingBoxArg: singBoxPath,
		WorkDir:    workDir,
		ParentPID:  *parentPID,
		OnShutdown: cancel,
	})

	httpSrv := &http.Server{
		Handler:           apiSrv.Handler(),
		ReadHeaderTimeout: 10 * time.Second,
	}

	if *parentPID > 0 {
		go watchParent(*parentPID, cancel)
	}

	go func() {
		if err := httpSrv.Serve(ln); err != nil && err != http.ErrServerClosed {
			fmt.Fprintf(os.Stderr, "http server error: %v\n", err)
			cancel()
		}
	}()

	readyPayload := map[string]any{
		"event":       "ready",
		"addr":        ln.Addr().String(),
		"token":       token,
		"isAdmin":     winutil.IsElevated(),
		"singBoxPath": singBoxPath,
	}
	if encoded, err := json.Marshal(readyPayload); err == nil {
		fmt.Println(string(encoded))
	}

	<-ctx.Done()

	_ = mgr.Stop()
	shutCtx, shutCancel := context.WithTimeout(context.Background(), 2*time.Second)
	defer shutCancel()
	_ = httpSrv.Shutdown(shutCtx)
}

func listenWithRetry(addr string, maxWait time.Duration) (net.Listener, error) {
	deadline := time.Now().Add(maxWait)
	for {
		ln, err := net.Listen("tcp", addr)
		if err == nil {
			return ln, nil
		}
		if time.Now().After(deadline) {
			return nil, err
		}
		time.Sleep(100 * time.Millisecond)
	}
}

func watchParent(pid int, onExit func()) {
	ticker := time.NewTicker(2 * time.Second)
	defer ticker.Stop()
	for range ticker.C {
		if !winutil.IsProcessAlive(pid) {
			onExit()
			return
		}
	}
}

func resolveSingBoxPath(explicit string) string {
	if explicit != "" {
		if _, err := os.Stat(explicit); err == nil {
			return explicit
		}
	}
	candidates := []string{}
	if exe, err := os.Executable(); err == nil {
		exeDir := filepath.Dir(exe)
		candidates = append(candidates,
			filepath.Join(exeDir, "sing-box.exe"),
			filepath.Join(exeDir, "..", "bin", "sing-box.exe"),
		)
	}
	if wd, err := os.Getwd(); err == nil {
		candidates = append(candidates,
			filepath.Join(wd, "bin", "sing-box.exe"),
			filepath.Join(wd, "core", "bin", "sing-box.exe"),
		)
	}
	for _, c := range candidates {
		if abs, err := filepath.Abs(c); err == nil {
			if _, statErr := os.Stat(abs); statErr == nil {
				return abs
			}
		}
	}
	return ""
}

func randomHex(nBytes int) string {
	b := make([]byte, nBytes)
	if _, err := rand.Read(b); err != nil {
		return fmt.Sprintf("%d", time.Now().UnixNano())
	}
	return hex.EncodeToString(b)
}
