//go:build !windows

package main

func showMessage(title, text string, flags uint32, silent bool) int {
	return 0
}
