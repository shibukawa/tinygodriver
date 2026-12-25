//go:build arm64 && !tinygo && !bytealg_c && !purego

package bytealg

// Go assembly NEON kernels; NEON is part of the arm64 baseline, so neither a
// GOEXPERIMENT nor a CPU check is needed.
const Available = true

//go:noescape
func maskNEON(b []byte, key uint32)

//go:noescape
func headerNEON(b []byte) bool

// The kernel masks len(b)&^15 bytes. Computing that count here keeps a
// stack-returned result off the caller's critical path (ABI0 passes results
// in memory), which measured about 1.6 ns per call at 512 bytes on Apple M1.
func maskVector(b []byte, key uint32) int {
	maskNEON(b, key)
	return len(b) &^ 15
}

func headerVector(b []byte) bool {
	n := len(b) &^ 15
	return headerNEON(b[:n]) && validHeaderScalar(b[n:])
}
