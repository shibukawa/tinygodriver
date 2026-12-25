//go:build amd64 && !tinygo && !base64_c && !purego

package simdbase64

import "os"

// TINYGODRIVER_NOAVX512=1 keeps an AVX-512 machine on the 128-bit kernels,
// so one binary can test and benchmark both.
func init() {
	if os.Getenv("TINYGODRIVER_NOAVX512") == "1" {
		useAVX512 = false
	}
}
