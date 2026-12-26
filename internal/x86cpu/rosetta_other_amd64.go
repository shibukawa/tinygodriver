//go:build amd64 && !darwin && !tinygo

package x86cpu

func rosetta() bool { return false }
