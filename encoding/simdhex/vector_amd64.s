//go:build amd64 && !tinygo && !hex_c && !purego

#include "textflag.h"

// SSE2 kernels (the GOAMD64=v1 baseline). Each function computes its block
// count from both slice lengths before touching memory: the encoder reads 16
// source bytes per 32 destination bytes, the decoder 32 per 16, so no load or
// store crosses a slice's length. Decoded output never overtakes unread
// input, which keeps in-place decoding safe. Neither function uses a stack
// frame or calls another function.

#define SPLAT(c, x) \
	MOVL	$c, AX \
	MOVQ	AX, X15 \
	PSHUFD	$0, X15, x

// X8 = 15, X9 = '0', X10 = 9, X11 = 'a'-'0'-10 = 39. Replace nibble n with
// '0'+n, plus 39 for n > 9; PCMPGTB is signed but nibbles are 0..15.
#define DIGIT(n, t) \
	MOVO	n, t \
	PCMPGTB	X10, t \
	PAND	X11, t \
	PADDB	X9, n \
	PADDB	t, n

// Encode 16 bytes at off(SI) into 32 characters at 2*off(DI).
#define ENCODE16(off, hi, lo, t) \
	MOVOU	off(SI), lo \
	MOVO	lo, hi \
	PSRLW	$4, hi \
	PAND	X8, hi \
	PAND	X8, lo \
	DIGIT(hi, t) \
	DIGIT(lo, t) \
	MOVO	hi, t \
	PUNPCKLBW	lo, hi \
	PUNPCKHBW	lo, t \
	MOVOU	hi, (2*off)(DI) \
	MOVOU	t, (2*off+16)(DI)

// func encodeSSE2(dst, src []byte) int
TEXT ·encodeSSE2(SB), NOSPLIT, $0-56
	MOVQ	dst_len+8(FP), BX
	MOVQ	src_len+32(FP), CX
	SHRQ	$5, BX
	SHRQ	$4, CX
	CMPQ	BX, CX
	CMOVQLT	BX, CX
	MOVQ	CX, DX
	SHLQ	$4, DX
	MOVQ	DX, ret+48(FP)
	TESTQ	CX, CX
	JZ	encdone
	MOVQ	dst_base+0(FP), DI
	MOVQ	src_base+24(FP), SI
	SPLAT(0x0f0f0f0f, X8)
	SPLAT(0x30303030, X9)
	SPLAT(0x09090909, X10)
	SPLAT(0x27272727, X11)
encode32:
	CMPQ	CX, $2
	JLT	encode16
	ENCODE16(0, X0, X1, X2)
	ENCODE16(16, X3, X4, X5)
	ADDQ	$32, SI
	ADDQ	$64, DI
	SUBQ	$2, CX
	JMP	encode32
encode16:
	TESTQ	CX, CX
	JZ	encdone
	ENCODE16(0, X0, X1, X2)
encdone:
	RET

// X10 = '0', X11 = 9, X12 = 0x20, X13 = 'a', X14 = 5, X15 = 15. Leave the
// all-ones validity mask in ok and replace x with its nibble value: a digit
// is x-'0' <= 9 and a letter (x|0x20)-'a' <= 5, both unsigned, tested as
// PMINUB(v, limit) == v.
#define VALUE(x, ok, a, t) \
	MOVO	x, ok \
	PSUBB	X10, ok \
	MOVO	ok, t \
	PMINUB	X11, t \
	PCMPEQB	t, ok \
	MOVO	x, a \
	POR	X12, a \
	PSUBB	X13, a \
	MOVO	a, t \
	PMINUB	X14, t \
	PCMPEQB	t, a \
	POR	a, ok \
	PAND	X15, x \
	PAND	X11, a \
	PADDB	a, x

// Each little-endian word holds a (high, low) nibble pair; form high<<4|low,
// at most 255, in the word's low byte so PACKUSWB never saturates.
#define JOIN(x, t) \
	MOVO	x, t \
	PSLLW	$12, t \
	PSRLW	$8, t \
	PSRLW	$8, x \
	POR	t, x

// func decodeSSE2(dst, src []byte) int
TEXT ·decodeSSE2(SB), NOSPLIT, $0-56
	MOVQ	dst_len+8(FP), BX
	MOVQ	src_len+32(FP), CX
	SHRQ	$4, BX
	SHRQ	$5, CX
	CMPQ	BX, CX
	CMOVQLT	BX, CX
	MOVQ	CX, R8
	TESTQ	CX, CX
	JZ	decdone
	MOVQ	dst_base+0(FP), DI
	MOVQ	src_base+24(FP), SI
	SPLAT(0x30303030, X10)
	SPLAT(0x09090909, X11)
	SPLAT(0x20202020, X12)
	SPLAT(0x61616161, X13)
	SPLAT(0x05050505, X14)
	SPLAT(0x0f0f0f0f, X15)
	// Validate all 32 characters before the single store, so a rejected
	// block leaves the output and any in-place input untouched.
decode32:
	MOVOU	(SI), X0
	MOVOU	16(SI), X1
	VALUE(X0, X2, X3, X4)
	VALUE(X1, X5, X6, X7)
	PAND	X5, X2
	PMOVMSKB	X2, AX
	CMPL	AX, $0xffff
	JNE	decdone
	JOIN(X0, X3)
	JOIN(X1, X6)
	PACKUSWB	X1, X0
	MOVOU	X0, (DI)
	ADDQ	$32, SI
	ADDQ	$16, DI
	DECQ	CX
	JNZ	decode32
decdone:
	SUBQ	CX, R8
	SHLQ	$5, R8
	MOVQ	R8, ret+48(FP)
	RET

// 0: alphabet in each 128-bit lane (VPSHUFB); 64, 128: VPERMI2B indices that
// interleave the high-nibble (first) and low-nibble (second) digits; 192:
// 128-entry character value table, 0x80 for anything but a hex digit.
DATA	hexTablesAVX512<>+0(SB)/8, $0x3736353433323130
DATA	hexTablesAVX512<>+8(SB)/8, $0x6665646362613938
DATA	hexTablesAVX512<>+16(SB)/8, $0x3736353433323130
DATA	hexTablesAVX512<>+24(SB)/8, $0x6665646362613938
DATA	hexTablesAVX512<>+32(SB)/8, $0x3736353433323130
DATA	hexTablesAVX512<>+40(SB)/8, $0x6665646362613938
DATA	hexTablesAVX512<>+48(SB)/8, $0x3736353433323130
DATA	hexTablesAVX512<>+56(SB)/8, $0x6665646362613938
DATA	hexTablesAVX512<>+64(SB)/8, $0x4303420241014000
DATA	hexTablesAVX512<>+72(SB)/8, $0x4707460645054404
DATA	hexTablesAVX512<>+80(SB)/8, $0x4b0b4a0a49094808
DATA	hexTablesAVX512<>+88(SB)/8, $0x4f0f4e0e4d0d4c0c
DATA	hexTablesAVX512<>+96(SB)/8, $0x5313521251115010
DATA	hexTablesAVX512<>+104(SB)/8, $0x5717561655155414
DATA	hexTablesAVX512<>+112(SB)/8, $0x5b1b5a1a59195818
DATA	hexTablesAVX512<>+120(SB)/8, $0x5f1f5e1e5d1d5c1c
DATA	hexTablesAVX512<>+128(SB)/8, $0x6323622261216020
DATA	hexTablesAVX512<>+136(SB)/8, $0x6727662665256424
DATA	hexTablesAVX512<>+144(SB)/8, $0x6b2b6a2a69296828
DATA	hexTablesAVX512<>+152(SB)/8, $0x6f2f6e2e6d2d6c2c
DATA	hexTablesAVX512<>+160(SB)/8, $0x7333723271317030
DATA	hexTablesAVX512<>+168(SB)/8, $0x7737763675357434
DATA	hexTablesAVX512<>+176(SB)/8, $0x7b3b7a3a79397838
DATA	hexTablesAVX512<>+184(SB)/8, $0x7f3f7e3e7d3d7c3c
DATA	hexTablesAVX512<>+192(SB)/8, $0x8080808080808080
DATA	hexTablesAVX512<>+200(SB)/8, $0x8080808080808080
DATA	hexTablesAVX512<>+208(SB)/8, $0x8080808080808080
DATA	hexTablesAVX512<>+216(SB)/8, $0x8080808080808080
DATA	hexTablesAVX512<>+224(SB)/8, $0x8080808080808080
DATA	hexTablesAVX512<>+232(SB)/8, $0x8080808080808080
DATA	hexTablesAVX512<>+240(SB)/8, $0x0706050403020100
DATA	hexTablesAVX512<>+248(SB)/8, $0x8080808080800908
DATA	hexTablesAVX512<>+256(SB)/8, $0x800f0e0d0c0b0a80
DATA	hexTablesAVX512<>+264(SB)/8, $0x8080808080808080
DATA	hexTablesAVX512<>+272(SB)/8, $0x8080808080808080
DATA	hexTablesAVX512<>+280(SB)/8, $0x8080808080808080
DATA	hexTablesAVX512<>+288(SB)/8, $0x800f0e0d0c0b0a80
DATA	hexTablesAVX512<>+296(SB)/8, $0x8080808080808080
DATA	hexTablesAVX512<>+304(SB)/8, $0x8080808080808080
DATA	hexTablesAVX512<>+312(SB)/8, $0x8080808080808080
GLOBL	hexTablesAVX512<>(SB), RODATA|NOPTR, $320

// func encodeAVX512(dst, src []byte) int
// Encodes 64-byte blocks bounded by both lengths into 128 characters each.
TEXT ·encodeAVX512(SB), NOSPLIT, $0-56
	MOVQ	dst_len+8(FP), BX
	MOVQ	src_len+32(FP), CX
	SHRQ	$7, BX
	SHRQ	$6, CX
	CMPQ	BX, CX
	CMOVQLT	BX, CX
	MOVQ	CX, DX
	SHLQ	$6, DX
	MOVQ	DX, ret+48(FP)
	TESTQ	CX, CX
	JZ	enc512done
	MOVQ	dst_base+0(FP), DI
	MOVQ	src_base+24(FP), SI
	LEAQ	hexTablesAVX512<>(SB), R9
	VMOVDQU64	(R9), Z9
	VMOVDQU64	64(R9), Z10
	VMOVDQU64	128(R9), Z11
	MOVL	$15, AX
	VPBROADCASTB	AX, Z8
enc512loop:
	VMOVDQU8	(SI), Z0
	VPSRLW	$4, Z0, Z1
	VPANDQ	Z8, Z1, Z1
	VPANDQ	Z8, Z0, Z0
	VPSHUFB	Z1, Z9, Z1
	VPSHUFB	Z0, Z9, Z0
	VMOVDQU64	Z10, Z2
	VPERMI2B	Z0, Z1, Z2
	VMOVDQU64	Z11, Z3
	VPERMI2B	Z0, Z1, Z3
	VMOVDQU8	Z2, (DI)
	VMOVDQU8	Z3, 64(DI)
	ADDQ	$64, SI
	ADDQ	$128, DI
	DECQ	CX
	JNZ	enc512loop
	VZEROUPPER
enc512done:
	RET

// func decodeAVX512(dst, src []byte) int
// Decodes 64-character blocks bounded by both lengths into 32 bytes each,
// stopping before the first block with a non-hex character.
TEXT ·decodeAVX512(SB), NOSPLIT, $0-56
	MOVQ	dst_len+8(FP), BX
	MOVQ	src_len+32(FP), CX
	SHRQ	$5, BX
	SHRQ	$6, CX
	CMPQ	BX, CX
	CMOVQLT	BX, CX
	MOVQ	CX, R8
	TESTQ	CX, CX
	JZ	dec512ret
	MOVQ	dst_base+0(FP), DI
	MOVQ	src_base+24(FP), SI
	LEAQ	hexTablesAVX512<>(SB), R9
	VMOVDQU64	192(R9), Z10
	VMOVDQU64	256(R9), Z11
	// Words of (16, 1) weights: VPMADDUBSW forms high*16+low in each word.
	MOVL	$0x01100110, AX
	VPBROADCASTD	AX, Z12
dec512loop:
	VMOVDQU8	(SI), Z0
	VMOVDQU64	Z0, Z1
	VPERMI2B	Z11, Z10, Z1
	// The table looks up the low seven bits, so also reject input >= 0x80.
	VPORQ	Z0, Z1, Z2
	VPMOVB2M	Z2, K1
	KORTESTQ	K1, K1
	JNZ	dec512done
	VPMADDUBSW	Z12, Z1, Z1
	VPMOVWB	Z1, Y1
	VMOVDQU	Y1, (DI)
	ADDQ	$64, SI
	ADDQ	$32, DI
	DECQ	CX
	JNZ	dec512loop
dec512done:
	VZEROUPPER
dec512ret:
	SUBQ	CX, R8
	SHLQ	$6, R8
	MOVQ	R8, ret+48(FP)
	RET

// Broadcast the 32-bit constant c to y using only VEX encodings, avoiding
// SSE/AVX transition penalties after the upper halves are dirty.
#define VSPLAT(c, x, y) \
	MOVL	$c, AX \
	VMOVD	AX, x \
	VPBROADCASTD	x, y

// func encodeAVX2(dst, src []byte) int
// Encodes 32-byte blocks bounded by both lengths into 64 characters each.
// VPUNPCK{L,H}BW interleave within 128-bit lanes; VPERM2I128 restores order.
TEXT ·encodeAVX2(SB), NOSPLIT, $0-56
	MOVQ	dst_len+8(FP), BX
	MOVQ	src_len+32(FP), CX
	SHRQ	$6, BX
	SHRQ	$5, CX
	CMPQ	BX, CX
	CMOVQLT	BX, CX
	MOVQ	CX, DX
	SHLQ	$5, DX
	MOVQ	DX, ret+48(FP)
	TESTQ	CX, CX
	JZ	enc256done
	MOVQ	dst_base+0(FP), DI
	MOVQ	src_base+24(FP), SI
	LEAQ	hexTablesAVX512<>(SB), R9
	VMOVDQU	(R9), Y9
	VSPLAT(0x0f0f0f0f, X8, Y8)
enc256loop:
	VMOVDQU	(SI), Y0
	VPSRLW	$4, Y0, Y1
	VPAND	Y8, Y1, Y1
	VPAND	Y8, Y0, Y0
	VPSHUFB	Y1, Y9, Y1
	VPSHUFB	Y0, Y9, Y0
	VPUNPCKLBW	Y0, Y1, Y2
	VPUNPCKHBW	Y0, Y1, Y3
	VPERM2I128	$0x20, Y3, Y2, Y4
	VPERM2I128	$0x31, Y3, Y2, Y5
	VMOVDQU	Y4, (DI)
	VMOVDQU	Y5, 32(DI)
	ADDQ	$32, SI
	ADDQ	$64, DI
	DECQ	CX
	JNZ	enc256loop
	VZEROUPPER
enc256done:
	RET

// Y9 = '0', Y10 = 9, Y11 = 0x20, Y12 = 'a', Y13 = 5, Y14 = 15. As VALUE:
// leave the validity mask in ok and replace x with its nibble values.
#define VALUE256(x, ok, a, t) \
	VPSUBB	Y9, x, ok \
	VPMINUB	Y10, ok, t \
	VPCMPEQB	t, ok, ok \
	VPOR	Y11, x, a \
	VPSUBB	Y12, a, a \
	VPMINUB	Y13, a, t \
	VPCMPEQB	t, a, a \
	VPOR	a, ok, ok \
	VPAND	Y14, x, x \
	VPAND	Y10, a, a \
	VPADDB	a, x, x

// func decodeAVX2(dst, src []byte) int
// Decodes 64-character blocks bounded by both lengths into 32 bytes each,
// stopping before the first block with a non-hex character.
TEXT ·decodeAVX2(SB), NOSPLIT, $0-56
	MOVQ	dst_len+8(FP), BX
	MOVQ	src_len+32(FP), CX
	SHRQ	$5, BX
	SHRQ	$6, CX
	CMPQ	BX, CX
	CMOVQLT	BX, CX
	MOVQ	CX, R8
	TESTQ	CX, CX
	JZ	dec256ret
	MOVQ	dst_base+0(FP), DI
	MOVQ	src_base+24(FP), SI
	VSPLAT(0x30303030, X9, Y9)
	VSPLAT(0x09090909, X10, Y10)
	VSPLAT(0x20202020, X11, Y11)
	VSPLAT(0x61616161, X12, Y12)
	VSPLAT(0x05050505, X13, Y13)
	VSPLAT(0x0f0f0f0f, X14, Y14)
	// Words of (16, 1) weights: VPMADDUBSW forms high*16+low in each word.
	VSPLAT(0x01100110, X15, Y15)
dec256loop:
	VMOVDQU	(SI), Y0
	VMOVDQU	32(SI), Y1
	VALUE256(Y0, Y2, Y3, Y4)
	VALUE256(Y1, Y5, Y6, Y7)
	VPAND	Y5, Y2, Y2
	VPMOVMSKB	Y2, AX
	CMPL	AX, $0xffffffff
	JNE	dec256done
	VPMADDUBSW	Y15, Y0, Y0
	VPMADDUBSW	Y15, Y1, Y1
	// Pack within lanes, then order the quadwords: x0-7, x8-15, y0-7, y8-15.
	VPACKUSWB	Y1, Y0, Y0
	VPERMQ	$0xd8, Y0, Y0
	VMOVDQU	Y0, (DI)
	ADDQ	$64, SI
	ADDQ	$32, DI
	DECQ	CX
	JNZ	dec256loop
dec256done:
	VZEROUPPER
dec256ret:
	SUBQ	CX, R8
	SHLQ	$6, R8
	MOVQ	R8, ret+48(FP)
	RET
