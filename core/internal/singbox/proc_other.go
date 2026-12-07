//go:build !windows

package singbox

import "os/exec"

func configureChildProcess(cmd *exec.Cmd) {}
