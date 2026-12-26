//go:build amd64 && !tinygo && !hex_c && !purego

package simdhex

import "github.com/shibukawa/tinygodriver/internal/x86cpu"

// Go assembly kernels. The SSE2 ones need only the amd64 baseline
// (GOAMD64=v1), so neither a GOEXPERIMENT nor a CPU check is needed; inputs of
// at least 256 raw bytes (or 512 characters) use AVX2 or AVX-512 VBMI,
// whichever x86cpu selects.
const vectorAvailable = true

// level is fixed at init; see internal/bytealg for why a switch on it is
// used instead of function values.
var level = x86cpu.Best

//go:noescape
func encodeSSE2(dst, src []byte) int

//go:noescape
func decodeSSE2(dst, src []byte) int

//go:noescape
func encodeAVX2(dst, src []byte) int

//go:noescape
func decodeAVX2(dst, src []byte) int

//go:noescape
func encodeAVX512(dst, src []byte) int

//go:noescape
func decodeAVX512(dst, src []byte) int

// The wide kernels stop at their block boundaries (32 or 64 raw bytes, 64
// characters) and before a rejected block; the SSE2 kernels then continue in
// their 16-byte and 32-character blocks, so the combined counts match the
// SSE2 contract exactly.
func encodeVector(dst, src []byte) int {
	n := 0
	if len(src) >= 256 {
		switch level {
		case x86cpu.AVX512:
			n = encodeAVX512(dst, src)
		case x86cpu.AVX2:
			n = encodeAVX2(dst, src)
		}
	}
	return n + encodeSSE2(dst[2*n:], src[n:])
}

func decodeVector(dst, src []byte) int {
	n := 0
	if len(src) >= 512 {
		switch level {
		case x86cpu.AVX512:
			n = decodeAVX512(dst, src)
		case x86cpu.AVX2:
			n = decodeAVX2(dst, src)
		}
	}
	return n + decodeSSE2(dst[n/2:], src[n:])
}
