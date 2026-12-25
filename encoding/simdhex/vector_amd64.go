//go:build amd64 && !tinygo && !hex_c && !purego

package simdhex

import "github.com/shibukawa/tinygodriver/internal/x86cpu"

// Go assembly kernels. The SSE2 ones need only the amd64 baseline
// (GOAMD64=v1), so neither a GOEXPERIMENT nor a CPU check is needed; inputs of
// at least 256 raw bytes (or 512 characters) use AVX-512 VBMI where available.
const vectorAvailable = true

var useAVX512 = x86cpu.HasAVX512VBMI

//go:noescape
func encodeSSE2(dst, src []byte) int

//go:noescape
func decodeSSE2(dst, src []byte) int

//go:noescape
func encodeAVX512(dst, src []byte) int

//go:noescape
func decodeAVX512(dst, src []byte) int

// The AVX-512 kernels stop at 64-byte (128-character) or 64-character block
// boundaries and before a rejected block; the SSE2 kernels then continue in
// their 16-byte and 32-character blocks, so the combined counts match the
// SSE2 contract exactly.
func encodeVector(dst, src []byte) int {
	n := 0
	if useAVX512 && len(src) >= 256 {
		n = encodeAVX512(dst, src)
	}
	return n + encodeSSE2(dst[2*n:], src[n:])
}

func decodeVector(dst, src []byte) int {
	n := 0
	if useAVX512 && len(src) >= 512 {
		n = decodeAVX512(dst, src)
	}
	return n + decodeSSE2(dst[n/2:], src[n:])
}
