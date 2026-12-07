package sysproxy

import (
	"fmt"
	"strings"
)

const DefaultBypassList = "localhost;127.*;10.*;172.16.*;172.17.*;172.18.*;172.19.*;172.20.*;172.21.*;172.22.*;172.23.*;172.24.*;172.25.*;172.26.*;172.27.*;172.28.*;172.29.*;172.30.*;172.31.*;192.168.*;<local>"

// Snapshot captures prior Windows Internet Settings proxy state so it can be restored cleanly.
type Snapshot struct {
	ProxyEnable       uint32
	HasProxyEnable    bool
	ProxyServer       string
	HasProxyServer    bool
	ProxyOverride     string
	HasProxyOverride  bool
}

// Store abstracts Windows registry + WinINet refresh so capture/apply/restore logic is unit-testable.
type Store interface {
	Read() (*Snapshot, error)
	Write(enable uint32, server string, override string, removeServer bool, removeOverride bool) error
	Refresh() error
}

// Controller applies and restores system proxy settings using a Store.
type Controller struct {
	store Store
}

// NewController constructs a Controller with the given Store (or OS default if nil).
func NewController(store Store) *Controller {
	if store == nil {
		store = defaultStore()
	}
	return &Controller{store: store}
}

// Apply snapshots current proxy state, writes the new HTTP/SOCKS proxy, and refreshes WinINet.
func (c *Controller) Apply(host string, port int, bypass string) (*Snapshot, error) {
	if strings.TrimSpace(host) == "" {
		host = "127.0.0.1"
	}
	if port <= 0 || port > 65535 {
		return nil, fmt.Errorf("invalid proxy port: %d", port)
	}
	if strings.TrimSpace(bypass) == "" {
		bypass = DefaultBypassList
	}

	snap, err := c.store.Read()
	if err != nil {
		return nil, fmt.Errorf("read current system proxy: %w", err)
	}

	serverAddr := fmt.Sprintf("%s:%d", host, port)
	if err := c.store.Write(1, serverAddr, bypass, false, false); err != nil {
		return nil, fmt.Errorf("write system proxy: %w", err)
	}
	if err := c.store.Refresh(); err != nil {
		return nil, fmt.Errorf("refresh WinINet proxy settings: %w", err)
	}
	return snap, nil
}

// Restore reverts Windows proxy settings back to the captured Snapshot.
func (c *Controller) Restore(snap *Snapshot) error {
	if snap == nil {
		return c.Clear()
	}
	enable := uint32(0)
	if snap.HasProxyEnable {
		enable = snap.ProxyEnable
	}
	if err := c.store.Write(
		enable,
		snap.ProxyServer,
		snap.ProxyOverride,
		!snap.HasProxyServer,
		!snap.HasProxyOverride,
	); err != nil {
		return fmt.Errorf("restore system proxy: %w", err)
	}
	if err := c.store.Refresh(); err != nil {
		return fmt.Errorf("refresh WinINet proxy settings: %w", err)
	}
	return nil
}

// Clear disables Windows System Proxy without altering unrelated overrides.
func (c *Controller) Clear() error {
	snap, err := c.store.Read()
	if err != nil {
		if writeErr := c.store.Write(0, "", "", true, true); writeErr != nil {
			return writeErr
		}
		return c.store.Refresh()
	}
	if err := c.store.Write(0, snap.ProxyServer, snap.ProxyOverride, !snap.HasProxyServer, !snap.HasProxyOverride); err != nil {
		return err
	}
	return c.store.Refresh()
}
