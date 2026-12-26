//go:build amd64 && !tinygo && !base64_c && !purego

package simdbase64

import "github.com/shibukawa/tinygodriver/internal/x86cpu"

// Go assembly kernels. The SSSE3 ones port vector_tinygo.c's x86 path;
// SSSE3 (PSHUFB, PMADDUBSW) is beyond the GOAMD64=v1 baseline, so they are
// guarded by a CPUID check. Larger inputs use AVX2 or AVX-512 VBMI,
// whichever x86cpu selects. No GOEXPERIMENT is needed.
var vectorAvailable = x86cpu.HasSSSE3

// level is fixed at init; see internal/bytealg for why a switch on it is
// used instead of function values.
var level = x86cpu.Best

//go:noescape
func decodeSSSE3(dst, src []byte, url bool) (read, written int)

//go:noescape
func encodeSSSE3(dst, src []byte, url bool) int

//go:noescape
func decodeAVX2(dst, src []byte, url bool) (read, written int)

//go:noescape
func encodeAVX2(dst, src []byte, url bool) int

//go:noescape
func decodeAVX512(dst, src []byte, url bool) (read, written int)

//go:noescape
func encodeAVX512(dst, src []byte, url bool) int

// The wide kernels consume only complete quanta, and CR/LF between them;
// the SSSE3 kernel continues from where they stop, including the fringes.
func decodeVector(dst, src []byte, url bool) (int, int) {
	if len(src) >= 256 && level != x86cpu.SSE {
		var read, written int
		if level == x86cpu.AVX512 {
			read, written = decodeAVX512(dst, src, url)
		} else {
			read, written = decodeAVX2(dst, src, url)
		}
		r, w := decodeSSSE3(dst[written:], src[read:], url)
		return read + r, written + w
	}
	return decodeSSSE3(dst, src, url)
}

func encodeVector(dst, src []byte, url bool) int {
	n := 0
	if len(src) >= 192 {
		switch level {
		case x86cpu.AVX512:
			n = encodeAVX512(dst, src, url)
		case x86cpu.AVX2:
			n = encodeAVX2(dst, src, url)
		}
	}
	return n + encodeSSSE3(dst[n/3*4:], src[n:], url)
}
