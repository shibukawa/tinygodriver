// Package x86cpu reports the x86 vector extensions that the repository's
// assembly kernels use. Every field is false on other architectures.
package x86cpu

// Level is the widest kernel family a package should select.
type Level uint8

const (
	// SSE selects the 128-bit SSE2/SSSE3 kernels.
	SSE Level = iota
	// AVX2 selects the 256-bit kernels (Intel Haswell and later, including
	// client CPUs without AVX-512; AMD Zen and later).
	AVX2
	// AVX512 selects the 512-bit AVX-512 F/BW/VBMI kernels.
	AVX512
)

var (
	// HasSSSE3 reports SSSE3 (PSHUFB, PMADDUBSW).
	HasSSSE3 bool
	// HasAVX2 reports AVX2 with the operating system saving YMM state.
	HasAVX2 bool
	// HasAVX512VBMI reports AVX-512 F, BW and VBMI plus BMI1 and BMI2, with
	// the operating system saving opmask and ZMM state. It is always false
	// on darwin.
	HasAVX512VBMI bool
	// Best is the widest Level the CPU supports.
	Best Level
)

// TestLevel returns the Level named by TINYGODRIVER_X86LEVEL ("sse", "avx2"
// or "avx512") for tests and benchmarks, or Best when it is unset. It panics
// for a level the CPU cannot run, so a test never silently checks another
// kernel.
func TestLevel(getenv func(string) string) Level {
	var want Level
	switch v := getenv("TINYGODRIVER_X86LEVEL"); v {
	case "":
		return Best
	case "sse":
		want = SSE
	case "avx2":
		want = AVX2
	case "avx512":
		want = AVX512
	default:
		panic("x86cpu: unknown TINYGODRIVER_X86LEVEL " + v)
	}
	if (want == AVX2 && !HasAVX2) || (want == AVX512 && !HasAVX512VBMI) {
		panic("x86cpu: TINYGODRIVER_X86LEVEL exceeds this CPU")
	}
	return want
}
