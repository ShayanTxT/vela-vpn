//go:build windows

package sysproxy

import (
	"errors"
	"syscall"

	"golang.org/x/sys/windows/registry"
)

const (
	internetSettingsKey            = `Software\Microsoft\Windows\CurrentVersion\Internet Settings`
	internetOptionSettingsChanged  = uintptr(39)
	internetOptionRefresh          = uintptr(37)
)

var (
	wininet                  = syscall.NewLazyDLL("wininet.dll")
	procInternetSetOptionW   = wininet.NewProc("InternetSetOptionW")
)

type windowsStore struct{}

func defaultStore() Store {
	return &windowsStore{}
}

func (w *windowsStore) Read() (*Snapshot, error) {
	k, err := registry.OpenKey(registry.CURRENT_USER, internetSettingsKey, registry.QUERY_VALUE)
	if err != nil {
		return nil, err
	}
	defer k.Close()

	snap := &Snapshot{}
	if val, _, err := k.GetIntegerValue("ProxyEnable"); err == nil {
		snap.ProxyEnable = uint32(val)
		snap.HasProxyEnable = true
	} else if !errors.Is(err, registry.ErrNotExist) {
		return nil, err
	}

	if val, _, err := k.GetStringValue("ProxyServer"); err == nil {
		snap.ProxyServer = val
		snap.HasProxyServer = true
	} else if !errors.Is(err, registry.ErrNotExist) {
		return nil, err
	}

	if val, _, err := k.GetStringValue("ProxyOverride"); err == nil {
		snap.ProxyOverride = val
		snap.HasProxyOverride = true
	} else if !errors.Is(err, registry.ErrNotExist) {
		return nil, err
	}

	return snap, nil
}

func (w *windowsStore) Write(enable uint32, server string, override string, removeServer bool, removeOverride bool) error {
	k, err := registry.OpenKey(registry.CURRENT_USER, internetSettingsKey, registry.SET_VALUE)
	if err != nil {
		return err
	}
	defer k.Close()

	if err := k.SetDWordValue("ProxyEnable", enable); err != nil {
		return err
	}

	if removeServer {
		if err := k.DeleteValue("ProxyServer"); err != nil && !errors.Is(err, registry.ErrNotExist) {
			return err
		}
	} else if err := k.SetStringValue("ProxyServer", server); err != nil {
		return err
	}

	if removeOverride {
		if err := k.DeleteValue("ProxyOverride"); err != nil && !errors.Is(err, registry.ErrNotExist) {
			return err
		}
	} else if err := k.SetStringValue("ProxyOverride", override); err != nil {
		return err
	}

	return nil
}

func (w *windowsStore) Refresh() error {
	r1, _, err := procInternetSetOptionW.Call(0, internetOptionSettingsChanged, 0, 0)
	if r1 == 0 {
		return err
	}
	r2, _, err := procInternetSetOptionW.Call(0, internetOptionRefresh, 0, 0)
	if r2 == 0 {
		return err
	}
	return nil
}
