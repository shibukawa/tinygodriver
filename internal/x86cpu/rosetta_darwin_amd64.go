//go:build amd64 && darwin && !tinygo

package x86cpu

import (
	"strconv"
	"strings"
	"syscall"
)

// rosetta reports an x86-64 process translated by Rosetta 2 on macOS 15
// (Darwin 24) or later, which supports AVX2.
func rosetta() bool {
	if v, err := syscall.SysctlUint32("sysctl.proc_translated"); err != nil || v != 1 {
		return false
	}
	release, err := syscall.Sysctl("kern.osrelease")
	if err != nil {
		return false
	}
	major, err := strconv.Atoi(strings.Split(release, ".")[0])
	return err == nil && major >= 24
}
