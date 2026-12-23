//go:build tinygo || force_tinygo_logic

package hmacsha256

import (
	"crypto/sha256"
	"math/rand"
	"testing"
)

// The package's own SHA-256 is checked against crypto/sha256 directly, at
// every length across the padding boundaries (55, 56, 63, 64 and their
// multiples) and with and without a prefix block.
func TestHashMatchesCryptoSHA256(t *testing.T) {
	rng := rand.New(rand.NewSource(2))
	data := make([]byte, 1100)
	rng.Read(data)
	var prefix [blockSize]byte
	rng.Read(prefix[:])
	for n := 0; n <= len(data); n++ {
		if got, want := hash(nil, data[:n]), sha256.Sum256(data[:n]); got != want {
			t.Fatalf("hash(nil, %d bytes) = %x, want %x", n, got, want)
		}
		joined := append(prefix[:len(prefix):len(prefix)], data[:n]...)
		if got, want := hash(&prefix, data[:n]), sha256.Sum256(joined); got != want {
			t.Fatalf("hash(prefix, %d bytes) = %x, want %x", n, got, want)
		}
	}
}

// Hashing in place rather than joining means no length of data needs a
// buffer, so Sum allocates nothing however long the data is.
func TestSumDoesNotAllocateForLongData(t *testing.T) {
	key := make([]byte, 100)
	data := make([]byte, 64*1024)
	var sink [Size]byte
	if allocs := testing.AllocsPerRun(20, func() { sink = Sum(key, data) }); allocs != 0 {
		t.Fatalf("Sum allocated %.0f times for %d bytes of data", allocs, len(data))
	}
	_ = sink
}
