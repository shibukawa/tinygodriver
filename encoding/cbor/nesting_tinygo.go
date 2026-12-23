//go:build tinygo

package cbor

// defaultMaxNestedLevels is a safety net, not a budget, and on TinyGo it has to
// fit a goroutine stack. TinyGo stacks are fixed in size and it does not detect
// their exhaustion: overflow is a bare SIGSEGV with no message, which ends the
// process. Every walk in this package recurses.
//
// Measured under TinyGo 0.45.0 on darwin/arm64, a walk started on a fresh
// goroutine dies at:
//
//	canonicalizeKey (duplicate-key check)  117 levels
//	Decoder.ReadRaw, Encoder.WriteRaw       209 levels
//	Profile.Validate                        343 levels
//	Reader.Skip                             440 levels
//
// The main goroutine's 8 MB stack goes past forty thousand, which is what the
// old shared default of 10000 was measured against. Most real calls do not run
// there: a server handler, for one, has a goroutine of its own. With 10000, an
// input of a few hundred bytes of nested arrays crashed the process.
//
// 32 leaves room for the caller's own frames below the shallowest walk on any
// architecture, and is still past any schema a CBOR application meets: COSE
// keys and WebAuthn data nest fewer than eight levels. 64 fitted darwin/arm64,
// but frames are larger on linux/amd64, where the package's tinygo test
// binary died without a message in CI. A target whose
// -stack-size is smaller than the hosted default of 64 KiB wants a smaller
// number still, set through DecoderOptions, EncoderOptions or
// Profile.WithMaxNestedLevels. The test holds the number to the stack it has
// to fit.
const defaultMaxNestedLevels = 32
