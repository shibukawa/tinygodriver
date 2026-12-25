//go:build amd64 && !tinygo && !bytealg_c && !purego

#include "textflag.h"

// SSE2 only (the GOAMD64=v1 baseline). Both kernels touch only whole 16-byte
// vectors inside len(b), use no stack frame and call nothing.

// func maskSSE2(b []byte, key uint32)
TEXT ·maskSSE2(SB), NOSPLIT, $0-28
	MOVQ	b_base+0(FP), DI
	MOVQ	b_len+8(FP), CX
	MOVL	key+24(FP), AX
	MOVQ	AX, X0
	PSHUFD	$0, X0, X0
	MOVQ	CX, DX
	SHRQ	$6, DX
	JZ	mask16
mask64:
	MOVOU	(DI), X1
	MOVOU	16(DI), X2
	MOVOU	32(DI), X3
	MOVOU	48(DI), X4
	PXOR	X0, X1
	PXOR	X0, X2
	PXOR	X0, X3
	PXOR	X0, X4
	MOVOU	X1, (DI)
	MOVOU	X2, 16(DI)
	MOVOU	X3, 32(DI)
	MOVOU	X4, 48(DI)
	ADDQ	$64, DI
	DECQ	DX
	JNZ	mask64
mask16:
	ANDQ	$48, CX
	JZ	maskdone
mask16loop:
	MOVOU	(DI), X1
	PXOR	X0, X1
	MOVOU	X1, (DI)
	ADDQ	$16, DI
	SUBQ	$16, CX
	JNZ	mask16loop
maskdone:
	RET

// X8 = 32, X9 = HTAB, X10 = DEL. ok is all ones for x >= 32 or HTAB,
// excluding DEL: PMAXUB(x, 32) == x is the unsigned x >= 32 test.
#define HEADEROK(x, ok, t) \
	MOVO	x, ok \
	PMAXUB	X8, ok \
	PCMPEQB	x, ok \
	MOVO	x, t \
	PCMPEQB	X9, t \
	POR	t, ok \
	PCMPEQB	X10, x \
	PANDN	ok, x

#define SPLAT(c, x) \
	MOVL	$c, AX \
	MOVQ	AX, x \
	PSHUFD	$0, x, x

// func headerSSE2(b []byte) bool
// Validates the multiple-of-16 prefix of b; the caller checks the tail.
TEXT ·headerSSE2(SB), NOSPLIT, $0-25
	MOVQ	b_base+0(FP), SI
	MOVQ	b_len+8(FP), CX
	SPLAT(0x20202020, X8)
	SPLAT(0x09090909, X9)
	SPLAT(0x7f7f7f7f, X10)
	MOVQ	CX, DX
	SHRQ	$6, DX
	JZ	header16
header64:
	MOVOU	(SI), X0
	MOVOU	16(SI), X1
	MOVOU	32(SI), X2
	MOVOU	48(SI), X3
	HEADEROK(X0, X4, X12)
	HEADEROK(X1, X5, X13)
	HEADEROK(X2, X6, X14)
	HEADEROK(X3, X7, X15)
	PAND	X1, X0
	PAND	X3, X2
	PAND	X2, X0
	PMOVMSKB	X0, AX
	CMPL	AX, $0xffff
	JNE	headerbad
	ADDQ	$64, SI
	DECQ	DX
	JNZ	header64
header16:
	ANDQ	$48, CX
	JZ	headergood
header16loop:
	MOVOU	(SI), X0
	HEADEROK(X0, X4, X12)
	PMOVMSKB	X0, AX
	CMPL	AX, $0xffff
	JNE	headerbad
	ADDQ	$16, SI
	SUBQ	$16, CX
	JNZ	header16loop
headergood:
	MOVB	$1, ret+24(FP)
	RET
headerbad:
	MOVB	$0, ret+24(FP)
	RET

// func maskAVX512(b []byte, key uint32)
// Masks the multiple-of-64 prefix of b with 64-byte AVX-512 vectors.
TEXT ·maskAVX512(SB), NOSPLIT, $0-28
	MOVQ	b_base+0(FP), DI
	MOVQ	b_len+8(FP), CX
	MOVL	key+24(FP), AX
	VPBROADCASTD	AX, Z0
	MOVQ	CX, DX
	SHRQ	$8, DX
	JZ	mask512x1
mask512x4:
	VPXORQ	(DI), Z0, Z1
	VPXORQ	64(DI), Z0, Z2
	VPXORQ	128(DI), Z0, Z3
	VPXORQ	192(DI), Z0, Z4
	VMOVDQU64	Z1, (DI)
	VMOVDQU64	Z2, 64(DI)
	VMOVDQU64	Z3, 128(DI)
	VMOVDQU64	Z4, 192(DI)
	ADDQ	$256, DI
	DECQ	DX
	JNZ	mask512x4
mask512x1:
	ANDQ	$192, CX
	JZ	mask512done
mask512loop:
	VPXORQ	(DI), Z0, Z1
	VMOVDQU64	Z1, (DI)
	ADDQ	$64, DI
	SUBQ	$64, CX
	JNZ	mask512loop
mask512done:
	VZEROUPPER
	RET

// Set bad's bits for lanes below space other than HTAB, and for DEL.
#define HEADERBAD512(x, bad, t) \
	VPCMPUB	$1, Z8, x, bad \
	VPCMPEQB	Z9, x, t \
	KANDNQ	bad, t, bad \
	VPCMPEQB	Z10, x, t \
	KORQ	t, bad, bad

// func headerAVX512(b []byte) bool
// Validates the multiple-of-64 prefix of b; the caller checks the rest.
TEXT ·headerAVX512(SB), NOSPLIT, $0-25
	MOVQ	b_base+0(FP), SI
	MOVQ	b_len+8(FP), CX
	MOVL	$32, AX
	VPBROADCASTB	AX, Z8
	MOVL	$9, AX
	VPBROADCASTB	AX, Z9
	MOVL	$127, AX
	VPBROADCASTB	AX, Z10
	MOVQ	CX, DX
	SHRQ	$8, DX
	JZ	header512x1
header512x4:
	VMOVDQU8	(SI), Z0
	VMOVDQU8	64(SI), Z1
	VMOVDQU8	128(SI), Z2
	VMOVDQU8	192(SI), Z3
	HEADERBAD512(Z0, K1, K2)
	HEADERBAD512(Z1, K3, K2)
	HEADERBAD512(Z2, K4, K2)
	HEADERBAD512(Z3, K5, K2)
	KORQ	K3, K1, K1
	KORQ	K5, K4, K4
	KORTESTQ	K1, K4
	JNZ	header512bad
	ADDQ	$256, SI
	DECQ	DX
	JNZ	header512x4
header512x1:
	ANDQ	$192, CX
	SHRQ	$6, CX
	JZ	header512good
header512loop:
	VMOVDQU8	(SI), Z0
	HEADERBAD512(Z0, K1, K2)
	KORTESTQ	K1, K1
	JNZ	header512bad
	ADDQ	$64, SI
	DECQ	CX
	JNZ	header512loop
header512good:
	VZEROUPPER
	MOVB	$1, ret+24(FP)
	RET
header512bad:
	VZEROUPPER
	MOVB	$0, ret+24(FP)
	RET

// func maskAVX2(b []byte, key uint32)
// Masks the multiple-of-32 prefix of b with 32-byte AVX2 vectors.
TEXT ·maskAVX2(SB), NOSPLIT, $0-28
	MOVQ	b_base+0(FP), DI
	MOVQ	b_len+8(FP), CX
	MOVL	key+24(FP), AX
	VMOVD	AX, X0
	VPBROADCASTD	X0, Y0
	MOVQ	CX, DX
	SHRQ	$7, DX
	JZ	mask256x1
mask256x4:
	VPXOR	(DI), Y0, Y1
	VPXOR	32(DI), Y0, Y2
	VPXOR	64(DI), Y0, Y3
	VPXOR	96(DI), Y0, Y4
	VMOVDQU	Y1, (DI)
	VMOVDQU	Y2, 32(DI)
	VMOVDQU	Y3, 64(DI)
	VMOVDQU	Y4, 96(DI)
	ADDQ	$128, DI
	DECQ	DX
	JNZ	mask256x4
mask256x1:
	ANDQ	$96, CX
	JZ	mask256done
mask256loop:
	VPXOR	(DI), Y0, Y1
	VMOVDQU	Y1, (DI)
	ADDQ	$32, DI
	SUBQ	$32, CX
	JNZ	mask256loop
mask256done:
	VZEROUPPER
	RET

// Y8 = 32, Y9 = HTAB, Y10 = DEL; x becomes all ones for allowed lanes.
#define HEADEROK256(x, ok, t) \
	VPMAXUB	Y8, x, ok \
	VPCMPEQB	x, ok, ok \
	VPCMPEQB	Y9, x, t \
	VPOR	t, ok, ok \
	VPCMPEQB	Y10, x, x \
	VPANDN	ok, x, x

// func headerAVX2(b []byte) bool
// Validates the multiple-of-32 prefix of b; the caller checks the rest.
TEXT ·headerAVX2(SB), NOSPLIT, $0-25
	MOVQ	b_base+0(FP), SI
	MOVQ	b_len+8(FP), CX
	MOVL	$32, AX
	VMOVD	AX, X8
	VPBROADCASTB	X8, Y8
	MOVL	$9, AX
	VMOVD	AX, X9
	VPBROADCASTB	X9, Y9
	MOVL	$127, AX
	VMOVD	AX, X10
	VPBROADCASTB	X10, Y10
	MOVQ	CX, DX
	SHRQ	$7, DX
	JZ	header256x1
header256x4:
	VMOVDQU	(SI), Y0
	VMOVDQU	32(SI), Y1
	VMOVDQU	64(SI), Y2
	VMOVDQU	96(SI), Y3
	HEADEROK256(Y0, Y4, Y12)
	HEADEROK256(Y1, Y5, Y13)
	HEADEROK256(Y2, Y6, Y14)
	HEADEROK256(Y3, Y7, Y15)
	VPAND	Y1, Y0, Y0
	VPAND	Y3, Y2, Y2
	VPAND	Y2, Y0, Y0
	VPMOVMSKB	Y0, AX
	CMPL	AX, $0xffffffff
	JNE	header256bad
	ADDQ	$128, SI
	DECQ	DX
	JNZ	header256x4
header256x1:
	ANDQ	$96, CX
	JZ	header256good
header256loop:
	VMOVDQU	(SI), Y0
	HEADEROK256(Y0, Y4, Y12)
	VPMOVMSKB	Y0, AX
	CMPL	AX, $0xffffffff
	JNE	header256bad
	ADDQ	$32, SI
	SUBQ	$32, CX
	JNZ	header256loop
header256good:
	VZEROUPPER
	MOVB	$1, ret+24(FP)
	RET
header256bad:
	VZEROUPPER
	MOVB	$0, ret+24(FP)
	RET
