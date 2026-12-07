//go:build !windows

package speedtest

import "os/exec"

func configureHiddenProc(cmd *exec.Cmd) {}
