//go:build amd64 && !tinygo && !hex_c && !purego

package simdhex

import "os"

// TINYGODRIVER_NOAVX512=1 keeps an AVX-512 machine on the 128-bit kernels,
// so one binary can test and benchmark both.
func init() {
	if os.Getenv("TINYGODRIVER_NOAVX512") == "1" {
		useAVX512 = false
	}
}
