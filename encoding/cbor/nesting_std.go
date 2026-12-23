//go:build !tinygo

package cbor

// defaultMaxNestedLevels is a safety net, not a budget. Every walk in this
// package recurses, and nothing else stops deeply nested input from exhausting
// the stack. Host Go grows goroutine stacks and dies only at roughly two
// million levels, with a diagnosable "fatal error: stack overflow".
//
// 10000 is encoding/json's maxNestingDepth, chosen there for the same reason.
// It is far past any schema and far short of the crash, so it stops being
// something to configure. Callers who want a tight structural check on a known
// schema can still ask for one; see Profile.WithMaxNestedLevels.
//
// TinyGo cannot afford this number; see nesting_tinygo.go.
const defaultMaxNestedLevels = 10000
