//go:build amd64 && !tinygo && !base64_c && !purego

package simdbase64

import (
	"os"

	"github.com/shibukawa/tinygodriver/internal/x86cpu"
)

// TINYGODRIVER_X86LEVEL=sse, avx2 or avx512 selects the kernel family, so one
// binary can test and benchmark each one the CPU supports.
func init() { level = x86cpu.TestLevel(os.Getenv) }
