//go:build amd64 && !tinygo && !bytealg_c && !purego

package bytealg

import "github.com/shibukawa/tinygodriver/internal/x86cpu"

// Go assembly kernels. The SSE2 ones need only the amd64 baseline
// (GOAMD64=v1), so neither a GOEXPERIMENT nor a CPU check is needed; inputs of
// at least wideMin bytes use 32-byte AVX2 or 64-byte AVX-512BW vectors,
// whichever x86cpu selects.
const Available = true

const wideMin = 256

// level is fixed at init. A switch on it costs a predicted branch and keeps
// direct calls: calling the assembly through function values would add an
// ABI wrapper and an indirect call, and would make every argument escape.
var level = x86cpu.Best

//go:noescape
func maskSSE2(b []byte, key uint32)

//go:noescape
func headerSSE2(b []byte) bool

//go:noescape
func maskAVX2(b []byte, key uint32)

//go:noescape
func headerAVX2(b []byte) bool

//go:noescape
func maskAVX512(b []byte, key uint32)

//go:noescape
func headerAVX512(b []byte) bool

// The kernels mask len(b)&^15 bytes. Computing that count here keeps a
// stack-returned result off the caller's critical path (ABI0 passes results
// in memory).
func maskVector(b []byte, key uint32) int {
	n := len(b) &^ 15
	if n >= wideMin {
		switch level {
		case x86cpu.AVX512:
			wide := n &^ 63
			maskAVX512(b[:wide], key)
			b = b[wide:]
		case x86cpu.AVX2:
			wide := n &^ 31
			maskAVX2(b[:wide], key)
			b = b[wide:]
		}
	}
	maskSSE2(b, key)
	return n
}

func headerVector(b []byte) bool {
	if len(b) >= wideMin {
		switch level {
		case x86cpu.AVX512:
			wide := len(b) &^ 63
			if !headerAVX512(b[:wide]) {
				return false
			}
			b = b[wide:]
		case x86cpu.AVX2:
			wide := len(b) &^ 31
			if !headerAVX2(b[:wide]) {
				return false
			}
			b = b[wide:]
		}
	}
	n := len(b) &^ 15
	return headerSSE2(b[:n]) && validHeaderScalar(b[n:])
}
