package speedtest

import (
	"context"
	"fmt"
	"net"
	"sync"
	"time"
)

// Target defines a single server endpoint to latency-test.
type Target struct {
	ID   string `json:"id"`
	Host string `json:"host"`
	Port int    `json:"port"`
}

// Result reports latency in milliseconds (-1 on failure).
type Result struct {
	ID        string `json:"id"`
	LatencyMs int    `json:"latencyMs"`
	Error     string `json:"error,omitempty"`
}

// MeasureTCPBatch tests TCP handshake latency for a batch of targets concurrently.
func MeasureTCPBatch(ctx context.Context, targets []Target, timeout time.Duration, workers int) []Result {
	if timeout <= 0 {
		timeout = 3 * time.Second
	}
	if workers <= 0 {
		workers = 12
	}
	if len(targets) == 0 {
		return []Result{}
	}

	results := make([]Result, len(targets))
	jobs := make(chan int, len(targets))
	for i := range targets {
		jobs <- i
	}
	close(jobs)

	if workers > len(targets) {
		workers = len(targets)
	}

	var wg sync.WaitGroup
	for w := 0; w < workers; w++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			for idx := range jobs {
				results[idx] = measureSingleTCP(ctx, targets[idx], timeout)
			}
		}()
	}
	wg.Wait()
	return results
}

func measureSingleTCP(ctx context.Context, t Target, timeout time.Duration) Result {
	if t.Host == "" || t.Port <= 0 || t.Port > 65535 {
		return Result{ID: t.ID, LatencyMs: -1, Error: "invalid host or port"}
	}
	dialCtx, cancel := context.WithTimeout(ctx, timeout)
	defer cancel()

	addr := net.JoinHostPort(t.Host, fmt.Sprintf("%d", t.Port))
	dialer := &net.Dialer{Timeout: timeout}

	start := time.Now()
	conn, err := dialer.DialContext(dialCtx, "tcp", addr)
	if err != nil {
		return Result{ID: t.ID, LatencyMs: -1, Error: err.Error()}
	}
	elapsed := int(time.Since(start).Milliseconds())
	if elapsed < 1 {
		elapsed = 1
	}
	_ = conn.Close()
	return Result{ID: t.ID, LatencyMs: elapsed}
}
