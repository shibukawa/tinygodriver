//go:build amd64 && !tinygo

package x86cpu

import "runtime"

func cpuid(leaf, subleaf uint32) (eax, ebx, ecx, edx uint32)
func xgetbv() (eax uint32)

func init() {
	detect()
	translated := rosetta()
	if translated {
		// Rosetta 2 on macOS 15 and later executes AVX and AVX2 but does not
		// report them in CPUID; Go's internal/cpu makes the same exception.
		HasAVX2 = true
	}
	switch {
	case HasAVX512VBMI:
		Best = AVX512
	case HasAVX2 && !translated:
		// Under Rosetta the 256-bit kernels are translated less efficiently
		// than the 128-bit ones, so they are available but not the default.
		Best = AVX2
	}
}

func detect() {
	maxLeaf, _, _, _ := cpuid(0, 0)
	_, _, ecx1, _ := cpuid(1, 0)
	HasSSSE3 = ecx1&(1<<9) != 0
	if maxLeaf < 7 || ecx1&(1<<27) == 0 { // OSXSAVE
		return
	}
	// XCR0: SSE (1), AVX (2), opmask (5), ZMM_Hi256 (6), Hi16_ZMM (7).
	const ymmState = 1<<1 | 1<<2
	const zmmState = ymmState | 1<<5 | 1<<6 | 1<<7
	xcr0 := xgetbv()
	if xcr0&ymmState != ymmState {
		return
	}
	_, ebx7, ecx7, _ := cpuid(7, 0)
	HasAVX2 = ecx1&(1<<28) != 0 && ebx7&(1<<5) != 0 // AVX, AVX2
	if xcr0&zmmState != zmmState {
		return
	}
	// macOS enables AVX-512 state lazily, so XCR0 does not describe it; Go's
	// runtime consults the commpage there instead. Few Macs have AVX-512, so
	// darwin keeps the 128-bit kernels rather than duplicating that check.
	if runtime.GOOS == "darwin" {
		return
	}
	// The kernels also use TZCNT (BMI1) and BZHI (BMI2), present on every
	// AVX-512 CPU but checked anyway.
	const bmi1, bmi2, f, bw, vbmi = 1 << 3, 1 << 8, 1 << 16, 1 << 30, 1 << 1
	const ebxBits = bmi1 | bmi2 | f | bw
	HasAVX512VBMI = ebx7&ebxBits == ebxBits && ecx7&vbmi != 0
}
