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
// 64 leaves room for the caller's own frames below the shallowest walk and is
// still past any schema a CBOR application meets. A target whose
// -stack-size is smaller than the hosted default wants a smaller number still,
// set through DecoderOptions, EncoderOptions or Profile.WithMaxNestedLevels.
// TestEveryWalkSurvivesTheDefaultDepthOnAGoroutine holds the number to the
// stack it has to fit.
const defaultMaxNestedLevels = 64
