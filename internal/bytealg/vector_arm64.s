//go:build arm64 && !tinygo && !bytealg_c && !purego

#include "textflag.h"

// Both kernels touch only whole 16-byte vectors inside len(b), use no stack
// frame and call nothing.

// func maskNEON(b []byte, key uint32)
TEXT ·maskNEON(SB), NOSPLIT, $0-28
	MOVD	b_base+0(FP), R0
	MOVD	b_len+8(FP), R1
	MOVWU	key+24(FP), R2
	VDUP	R2, V0.S4
	LSR	$6, R1, R4
	CBZ	R4, mask16
mask64:
	VLD1	(R0), [V1.B16, V2.B16, V3.B16, V4.B16]
	VEOR	V0.B16, V1.B16, V1.B16
	VEOR	V0.B16, V2.B16, V2.B16
	VEOR	V0.B16, V3.B16, V3.B16
	VEOR	V0.B16, V4.B16, V4.B16
	VST1.P	[V1.B16, V2.B16, V3.B16, V4.B16], 64(R0)
	SUBS	$1, R4
	BNE	mask64
mask16:
	AND	$48, R1, R4
	CBZ	R4, maskdone
mask16loop:
	VLD1	(R0), [V1.B16]
	VEOR	V0.B16, V1.B16, V1.B16
	VST1.P	[V1.B16], 16(R0)
	SUBS	$16, R4
	BNE	mask16loop
maskdone:
	RET

// V20 = 32, V21 = HTAB, V22 = DEL. ok is all ones for x >= 32 or HTAB,
// excluding DEL: UMAX(x, 32) == x is the unsigned x >= 32 test.
#define HEADEROK(x, ok, t) \
	VUMAX	V20.B16, x, ok \
	VCMEQ	x, ok, ok \
	VCMEQ	V21.B16, x, t \
	VORR	t, ok, ok \
	VCMEQ	V22.B16, x, t \
	VBIC	t, ok, ok

// func headerNEON(b []byte) bool
// Validates the multiple-of-16 prefix of b; the caller checks the tail.
TEXT ·headerNEON(SB), NOSPLIT, $0-25
	MOVD	b_base+0(FP), R0
	MOVD	b_len+8(FP), R1
	VMOVI	$32, V20.B16
	VMOVI	$9, V21.B16
	VMOVI	$127, V22.B16
	LSR	$6, R1, R4
	CBZ	R4, header16
header64:
	VLD1.P	64(R0), [V0.B16, V1.B16, V2.B16, V3.B16]
	HEADEROK(V0.B16, V4.B16, V8.B16)
	HEADEROK(V1.B16, V5.B16, V9.B16)
	HEADEROK(V2.B16, V6.B16, V10.B16)
	HEADEROK(V3.B16, V7.B16, V11.B16)
	VAND	V5.B16, V4.B16, V4.B16
	VAND	V7.B16, V6.B16, V6.B16
	VAND	V6.B16, V4.B16, V4.B16
	VUMINV	V4.B16, V4
	VMOV	V4.B[0], R6
	CBZ	R6, headerbad
	SUBS	$1, R4
	BNE	header64
header16:
	AND	$48, R1, R4
	CBZ	R4, headergood
header16loop:
	VLD1.P	16(R0), [V0.B16]
	HEADEROK(V0.B16, V4.B16, V8.B16)
	VUMINV	V4.B16, V4
	VMOV	V4.B[0], R6
	CBZ	R6, headerbad
	SUBS	$16, R4
	BNE	header16loop
headergood:
	MOVD	$1, R6
	MOVB	R6, ret+24(FP)
	RET
headerbad:
	MOVB	ZR, ret+24(FP)
	RET
