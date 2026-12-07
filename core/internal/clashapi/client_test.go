package clashapi

import (
	"context"
	"fmt"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"
)

func TestClashAPIClientEndpoints(t *testing.T) {
	const secret = "test-secret"
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Header.Get("Authorization") != "Bearer "+secret {
			w.WriteHeader(http.StatusUnauthorized)
			return
		}
		switch r.URL.Path {
		case "/version":
			_, _ = w.Write([]byte(`{"version":"1.14.8"}`))
		case "/connections":
			if r.Method == http.MethodDelete {
				w.WriteHeader(http.StatusNoContent)
				return
			}
			_, _ = w.Write([]byte(`{"downloadTotal":2048,"uploadTotal":512,"connections":[{"id":"c1","upload":100,"download":400,"chains":["proxy"],"rule":"match","metadata":{"network":"tcp","host":"example.com","destinationPort":"443"}}]}`))
		case "/proxies/proxy/delay":
			_, _ = w.Write([]byte(`{"delay":84}`))
		case "/traffic":
			w.Header().Set("Content-Type", "application/json")
			_, _ = fmt.Fprintln(w, `{"up":1200,"down":54000}`)
		default:
			w.WriteHeader(http.StatusNotFound)
		}
	}))
	defer srv.Close()

	client := NewClient(srv.URL, secret)
	ctx := context.Background()

	if !client.Ready(ctx) {
		t.Fatal("expected Ready() == true")
	}

	conns, err := client.GetConnections(ctx)
	if err != nil {
		t.Fatalf("GetConnections failed: %v", err)
	}
	if conns.DownloadTotal != 2048 || len(conns.Connections) != 1 || conns.Connections[0].Metadata.Host != "example.com" {
		t.Fatalf("unexpected connections payload: %+v", conns)
	}

	delay, err := client.TestProxyDelay(ctx, "proxy", "https://www.gstatic.com/generate_204", 2000)
	if err != nil || delay != 84 {
		t.Fatalf("expected delay 84, got %d (err=%v)", delay, err)
	}

	if err := client.CloseAllConnections(ctx); err != nil {
		t.Fatalf("CloseAllConnections failed: %v", err)
	}

	var samples []TrafficSample
	streamCtx, cancel := context.WithTimeout(ctx, time.Second)
	defer cancel()
	if err := client.StreamTraffic(streamCtx, func(s TrafficSample) {
		samples = append(samples, s)
	}); err != nil {
		t.Fatalf("StreamTraffic failed: %v", err)
	}
	if len(samples) != 1 || samples[0].Up != 1200 || samples[0].Down != 54000 {
		t.Fatalf("unexpected traffic samples: %+v", samples)
	}
}
