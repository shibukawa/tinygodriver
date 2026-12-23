//go:build !tinygo && !force_tinygo_logic

package hmacsha256

import "crypto/sha256"

// hash returns SHA-256 of prefix, when it is not nil, followed by data.
//
// Standard Go's Sum256 keeps its argument in this frame, so the concatenation
// lives on the stack up to the buffer's size; HMAC's inputs, a signing string
// or a token's signing input, fit it. Longer data goes to the heap, which only
// costs one allocation here and none under TinyGo.
func hash(prefix *[blockSize]byte, data []byte) [Size]byte {
	if prefix == nil {
		return sha256.Sum256(data)
	}
	var stack [blockSize + 512]byte
	buf := stack[:0]
	if blockSize+len(data) > len(stack) {
		buf = make([]byte, 0, blockSize+len(data))
	}
	buf = append(buf, prefix[:]...)
	buf = append(buf, data...)
	return sha256.Sum256(buf)
}
