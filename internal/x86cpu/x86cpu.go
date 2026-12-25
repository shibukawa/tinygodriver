// Package x86cpu reports the x86 vector extensions that the repository's
// assembly kernels use. Every field is false on other architectures.
package x86cpu

var (
	// HasSSSE3 reports SSSE3 (PSHUFB, PMADDUBSW).
	HasSSSE3 bool
	// HasAVX512VBMI reports AVX-512 F, BW and VBMI plus BMI1 and BMI2, with
	// the operating system saving opmask and ZMM state. It is always false
	// on darwin.
	HasAVX512VBMI bool
)
