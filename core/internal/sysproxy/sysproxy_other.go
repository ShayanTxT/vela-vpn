//go:build !windows

package sysproxy

type noopStore struct{}

func defaultStore() Store {
	return &noopStore{}
}

func (n *noopStore) Read() (*Snapshot, error) {
	return &Snapshot{}, nil
}

func (n *noopStore) Write(uint32, string, string, bool, bool) error {
	return nil
}

func (n *noopStore) Refresh() error {
	return nil
}
