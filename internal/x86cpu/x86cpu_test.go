package x86cpu

import (
	"os"
	"testing"
)

// The CI's Intel SDE job sets TINYGODRIVER_EXPECT_AVX512VBMI=1 so that a
// detection regression cannot silently skip the AVX-512 kernels.
func TestReport(t *testing.T) {
	t.Logf("SSSE3=%v AVX2=%v AVX512VBMI=%v Best=%d", HasSSSE3, HasAVX2, HasAVX512VBMI, Best)
	if os.Getenv("TINYGODRIVER_EXPECT_AVX512VBMI") == "1" && !HasAVX512VBMI {
		t.Fatal("AVX-512 VBMI expected but not detected")
	}
}
