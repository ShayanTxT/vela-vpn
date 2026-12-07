package speedtest

import (
	"context"
	"net"
	"strconv"
	"testing"
	"time"
)

func TestMeasureTCPBatch(t *testing.T) {
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("listen failed: %v", err)
	}
	defer ln.Close()

	go func() {
		for {
			c, err := ln.Accept()
			if err != nil {
				return
			}
			_ = c.Close()
		}
	}()

	_, portStr, _ := net.SplitHostPort(ln.Addr().String())
	port, _ := strconv.Atoi(portStr)

	targets := []Target{
		{ID: "ok", Host: "127.0.0.1", Port: port},
		{ID: "bad-port", Host: "127.0.0.1", Port: 0},
	}
	res := MeasureTCPBatch(context.Background(), targets, time.Second, 4)
	if len(res) != 2 {
		t.Fatalf("expected 2 results, got %d", len(res))
	}
	if res[0].ID != "ok" || res[0].LatencyMs < 1 || res[0].Error != "" {
		t.Fatalf("unexpected ok result: %+v", res[0])
	}
	if res[1].ID != "bad-port" || res[1].LatencyMs != -1 || res[1].Error == "" {
		t.Fatalf("unexpected invalid result: %+v", res[1])
	}
}
