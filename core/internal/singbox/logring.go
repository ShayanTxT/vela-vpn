package singbox

import (
	"sync"
	"time"
)

// LogEntry captures a single core log line with timestamp and stream source.
type LogEntry struct {
	Timestamp string `json:"timestamp"`
	Stream    string `json:"stream"`
	Line      string `json:"line"`
}

// LogRing stores bounded recent logs and notifies live subscribers.
type LogRing struct {
	mu      sync.RWMutex
	maxSize int
	entries []LogEntry
	subs    map[chan LogEntry]struct{}
}

// NewLogRing creates a circular log buffer with capacity maxSize.
func NewLogRing(maxSize int) *LogRing {
	if maxSize <= 0 {
		maxSize = 500
	}
	return &LogRing{
		maxSize: maxSize,
		entries: make([]LogEntry, 0, maxSize),
		subs:    make(map[chan LogEntry]struct{}),
	}
}

// Append records a log line and broadcasts it without blocking slow subscribers.
func (r *LogRing) Append(stream, line string) {
	entry := LogEntry{
		Timestamp: time.Now().Format(time.RFC3339),
		Stream:    stream,
		Line:      line,
	}
	r.mu.Lock()
	if len(r.entries) >= r.maxSize {
		copy(r.entries, r.entries[1:])
		r.entries[len(r.entries)-1] = entry
	} else {
		r.entries = append(r.entries, entry)
	}
	for ch := range r.subs {
		select {
		case ch <- entry:
		default:
		}
	}
	r.mu.Unlock()
}

// Recent returns a copy of buffered log entries.
func (r *LogRing) Recent() []LogEntry {
	r.mu.RLock()
	defer r.mu.RUnlock()
	out := make([]LogEntry, len(r.entries))
	copy(out, r.entries)
	return out
}

// Clear empties the buffered logs.
func (r *LogRing) Clear() {
	r.mu.Lock()
	r.entries = r.entries[:0]
	r.mu.Unlock()
}

// Subscribe registers a live log listener and returns an unsubscribe function.
func (r *LogRing) Subscribe() (<-chan LogEntry, func()) {
	ch := make(chan LogEntry, 64)
	r.mu.Lock()
	r.subs[ch] = struct{}{}
	r.mu.Unlock()
	return ch, func() {
		r.mu.Lock()
		if _, ok := r.subs[ch]; ok {
			delete(r.subs, ch)
			close(ch)
		}
		r.mu.Unlock()
	}
}
