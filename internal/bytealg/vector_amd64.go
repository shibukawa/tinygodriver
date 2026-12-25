//go:build amd64 && !tinygo && !bytealg_c && !purego

package bytealg

import "github.com/shibukawa/tinygodriver/internal/x86cpu"

// Go assembly kernels. The SSE2 ones need only the amd64 baseline
// (GOAMD64=v1), so neither a GOEXPERIMENT nor a CPU check is needed; inputs of
// at least avx512Min bytes use 64-byte AVX-512BW vectors where available.
const Available = true

const avx512Min = 256

var useAVX512 = x86cpu.HasAVX512VBMI

//go:noescape
func maskSSE2(b []byte, key uint32)

//go:noescape
func headerSSE2(b []byte) bool

//go:noescape
func maskAVX512(b []byte, key uint32)

//go:noescape
func headerAVX512(b []byte) bool

// The kernels mask len(b)&^15 bytes. Computing that count here keeps a
// stack-returned result off the caller's critical path (ABI0 passes results
// in memory).
func maskVector(b []byte, key uint32) int {
	n := len(b) &^ 15
	if useAVX512 && n >= avx512Min {
		wide := n &^ 63
		maskAVX512(b[:wide], key)
		b = b[wide:]
	}
	maskSSE2(b, key)
	return n
}

func headerVector(b []byte) bool {
	if useAVX512 && len(b) >= avx512Min {
		wide := len(b) &^ 63
		if !headerAVX512(b[:wide]) {
			return false
		}
		b = b[wide:]
	}
	n := len(b) &^ 15
	return headerSSE2(b[:n]) && validHeaderScalar(b[n:])
}
