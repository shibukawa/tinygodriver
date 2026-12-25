# Byte kernels for protocol parsers

`Mask`, `IndexByte` and `ValidHeaderValue` provide bounded fast paths for the
repository's WebSocket and XML implementations. They allocate nothing.

| Build | Backend |
|---|---|
| Go, arm64 | Go assembly, NEON; no experiment needed |
| Go, amd64 | Go assembly, baseline SSE2; no experiment or CPU check needed. From 256 bytes, AVX2 or AVX-512BW, whichever `internal/x86cpu` selects at init |
| TinyGo with cgo, darwin/linux/windows arm64 | Clang vectors, NEON |
| TinyGo with cgo, darwin/linux/windows amd64 | Clang vectors, baseline SSE2 |
| Go with the `purego` tag, other builds | Scalar masking/validation and standard-library byte search |

Standard Go always uses `bytes.IndexByte`, retaining its existing architecture
optimizations. TinyGo uses the bounded C vector search on inputs of at least
64 bytes. Masking and header validation also select vectors at 64 bytes.

`Mask` consumes a multiple-of-16 prefix with a repeating little-endian 32-bit
key. Callers keep their existing scalar tail and key-position handling. Both
WebSocket forks use this kernel. `ValidHeaderValue` preserves HTAB, visible
ASCII and obs-text, rejecting other controls and DEL. It has no caller since
the fasthttp fork moved to v1.76.0, whose scanner validates each value in the
same pass that finds the end of its line. XML uses `IndexByte`
without changing refill offsets or token boundaries.

All loads and stores stay inside the slice's length, including unaligned
inputs. The Go assembly kernels (`vector_arm64.s`, `vector_amd64.s`) replace
the earlier `simd/archsimd` code, which needed `GOEXPERIMENT=simd` on Go 1.27
and no longer builds on Go 1.28 with this module's `go 1.27` directive. They
use no stack frame. `Mask` computes its processed length in Go rather than
returning it from the ABI0 kernel, keeping a stack-returned result off the
caller's critical path. C uses fixed-size `memcpy` operations for unaligned vector access and
requires no intrinsic headers or external library. The optional `bytealg_c`
tag selects this backend under host Go for validation with Clang.

```sh
go test ./internal/bytealg
go test -tags purego ./internal/bytealg
GOARCH=amd64 go test ./internal/bytealg   # Rosetta on Apple silicon
CC=clang go test -tags bytealg_c ./internal/bytealg
tinygo test ./internal/bytealg
clang -O2 -g -fsanitize=address,undefined \
  internal/bytealg/testdata/vector_bounds.c -o /tmp/bytealg-bounds
/tmp/bytealg-bounds
```

See [measurements](../../SIMD_BENCHMARKS.md) for workloads and measured gains.
