package sysproxy

import "testing"

type memoryStore struct {
	snap       Snapshot
	refreshCnt int
}

func (m *memoryStore) Read() (*Snapshot, error) {
	copySnap := m.snap
	return &copySnap, nil
}

func (m *memoryStore) Write(enable uint32, server string, override string, removeServer bool, removeOverride bool) error {
	m.snap.ProxyEnable = enable
	m.snap.HasProxyEnable = true
	if removeServer {
		m.snap.ProxyServer = ""
		m.snap.HasProxyServer = false
	} else {
		m.snap.ProxyServer = server
		m.snap.HasProxyServer = true
	}
	if removeOverride {
		m.snap.ProxyOverride = ""
		m.snap.HasProxyOverride = false
	} else {
		m.snap.ProxyOverride = override
		m.snap.HasProxyOverride = true
	}
	return nil
}

func (m *memoryStore) Refresh() error {
	m.refreshCnt++
	return nil
}

func TestApplyAndRestorePreservesPreviousProxy(t *testing.T) {
	store := &memoryStore{
		snap: Snapshot{
			ProxyEnable:      1,
			HasProxyEnable:   true,
			ProxyServer:      "10.0.0.5:8080",
			HasProxyServer:   true,
			ProxyOverride:    "*.corp.local",
			HasProxyOverride: true,
		},
	}
	ctrl := NewController(store)

	snap, err := ctrl.Apply("127.0.0.1", 10808, "")
	if err != nil {
		t.Fatalf("Apply failed: %v", err)
	}
	if store.snap.ProxyServer != "127.0.0.1:10808" || store.snap.ProxyEnable != 1 {
		t.Fatalf("unexpected proxy state after Apply: %+v", store.snap)
	}
	if store.refreshCnt != 1 {
		t.Fatalf("expected 1 refresh, got %d", store.refreshCnt)
	}

	if err := ctrl.Restore(snap); err != nil {
		t.Fatalf("Restore failed: %v", err)
	}
	if store.snap.ProxyEnable != 1 || store.snap.ProxyServer != "10.0.0.5:8080" || store.snap.ProxyOverride != "*.corp.local" {
		t.Fatalf("snapshot not restored accurately: %+v", store.snap)
	}
	if store.refreshCnt != 2 {
		t.Fatalf("expected 2 refreshes, got %d", store.refreshCnt)
	}
}

func TestApplyAndRestoreDeletesPreviouslyUnsetKeys(t *testing.T) {
	store := &memoryStore{
		snap: Snapshot{
			ProxyEnable:    0,
			HasProxyEnable: true,
		},
	}
	ctrl := NewController(store)

	snap, err := ctrl.Apply("127.0.0.1", 10808, "localhost")
	if err != nil {
		t.Fatalf("Apply failed: %v", err)
	}
	if !store.snap.HasProxyServer || !store.snap.HasProxyOverride {
		t.Fatalf("expected proxy keys to be set")
	}

	if err := ctrl.Restore(snap); err != nil {
		t.Fatalf("Restore failed: %v", err)
	}
	if store.snap.ProxyEnable != 0 || store.snap.HasProxyServer || store.snap.HasProxyOverride {
		t.Fatalf("expected unset keys to be removed on restore: %+v", store.snap)
	}
}

func TestApplyRejectsInvalidPort(t *testing.T) {
	ctrl := NewController(&memoryStore{})
	if _, err := ctrl.Apply("127.0.0.1", 70000, ""); err == nil {
		t.Fatal("expected error for out-of-range port")
	}
}
