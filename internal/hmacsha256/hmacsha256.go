// Package hmacsha256 computes HMAC-SHA256 digests without the hash objects
// crypto/hmac builds for each MAC. Those objects were five allocations on every
// SigV4 signature and every HS256 verification, which is a cost a TinyGo
// program pays in collector time on each request.
//
// Standard Go hashes with crypto/sha256, whose Sum256 allocates nothing there
// and uses the CPU's SHA instructions. TinyGo's crypto/sha256 allocates twice
// per Sum256, so TinyGo builds hash with the package's own SHA-256 instead
// (sha256_tinygo.go). force_tinygo_logic selects it under standard Go, which
// is how it is tested against crypto/hmac.
package hmacsha256

// Size is the length of an HMAC-SHA256 digest.
const Size = 32

// blockSize is SHA-256's block size, which is the width HMAC pads its key to.
const blockSize = 64

// Sum returns HMAC-SHA256 of data under key, as RFC 2104 defines it. It
// allocates nothing, for any length of key or data.
func Sum(key, data []byte) [Size]byte {
	var k [blockSize]byte
	if len(key) > blockSize {
		sum := hash(nil, key)
		copy(k[:], sum[:])
	} else {
		copy(k[:], key)
	}

	var pad [blockSize]byte
	for i, b := range k {
		pad[i] = b ^ 0x36
	}
	innerSum := hash(&pad, data)

	for i, b := range k {
		pad[i] = b ^ 0x5c
	}
	return hash(&pad, innerSum[:])
}
