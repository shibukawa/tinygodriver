//go:build amd64 && !tinygo && !base64_c && !purego

#include "textflag.h"

// Go-assembler port of vector_tinygo.c's SSSE3 kernel. Every load and store
// is bounded by the remaining slice lengths, and decoded output never
// overtakes unread input, so decoding in place is safe. Neither function uses
// a stack frame or calls another function. Callers check the CPU features first.

// 0: hi
DATA	decodeTablesSSSE3<>+0(SB)/8, $0x2010080402010000
DATA	decodeTablesSSSE3<>+8(SB)/8, $0x0000000000000000
// 16: lo std
DATA	decodeTablesSSSE3<>+16(SB)/8, $0x3e3e3e3e3e3e3e2a
DATA	decodeTablesSSSE3<>+24(SB)/8, $0x15141414153c3e3e
// 32: lo url
DATA	decodeTablesSSSE3<>+32(SB)/8, $0x3e3e3e3e3e3e3e2a
DATA	decodeTablesSSSE3<>+40(SB)/8, $0x1c141514143c3e3e
// 48: delta std
DATA	decodeTablesSSSE3<>+48(SB)/8, $0xb9b9bfbf04130000
DATA	decodeTablesSSSE3<>+56(SB)/8, $0x0000000000000000
// 64: delta url
DATA	decodeTablesSSSE3<>+64(SB)/8, $0xb9b9bfbf04110000
DATA	decodeTablesSSSE3<>+72(SB)/8, $0x0000000000000000
// 80: pack
DATA	decodeTablesSSSE3<>+80(SB)/8, $0x090a040506000102
DATA	decodeTablesSSSE3<>+88(SB)/8, $0xffffffff0c0d0e08
// 96: madd1
DATA	decodeTablesSSSE3<>+96(SB)/8, $0x0140014001400140
DATA	decodeTablesSSSE3<>+104(SB)/8, $0x0140014001400140
// 112: madd2
DATA	decodeTablesSSSE3<>+112(SB)/8, $0x0001100000011000
DATA	decodeTablesSSSE3<>+120(SB)/8, $0x0001100000011000
// 128: mask15
DATA	decodeTablesSSSE3<>+128(SB)/8, $0x0f0f0f0f0f0f0f0f
DATA	decodeTablesSSSE3<>+136(SB)/8, $0x0f0f0f0f0f0f0f0f
// 144: special std
DATA	decodeTablesSSSE3<>+144(SB)/8, $0x2f2f2f2f2f2f2f2f
DATA	decodeTablesSSSE3<>+152(SB)/8, $0x2f2f2f2f2f2f2f2f
// 160: special url
DATA	decodeTablesSSSE3<>+160(SB)/8, $0x5f5f5f5f5f5f5f5f
DATA	decodeTablesSSSE3<>+168(SB)/8, $0x5f5f5f5f5f5f5f5f
// 176: correction std
DATA	decodeTablesSSSE3<>+176(SB)/8, $0xfdfdfdfdfdfdfdfd
DATA	decodeTablesSSSE3<>+184(SB)/8, $0xfdfdfdfdfdfdfdfd
// 192: correction url
DATA	decodeTablesSSSE3<>+192(SB)/8, $0x2121212121212121
DATA	decodeTablesSSSE3<>+200(SB)/8, $0x2121212121212121
GLOBL	decodeTablesSSSE3<>(SB), RODATA|NOPTR, $208

// 0: expand
DATA	encodeTablesSSSE3<>+0(SB)/8, $0x0405030401020001
DATA	encodeTablesSSSE3<>+8(SB)/8, $0x0a0b090a07080607
// 16: mask1
DATA	encodeTablesSSSE3<>+16(SB)/8, $0x0fc0fc000fc0fc00
DATA	encodeTablesSSSE3<>+24(SB)/8, $0x0fc0fc000fc0fc00
// 32: mul1
DATA	encodeTablesSSSE3<>+32(SB)/8, $0x0400004004000040
DATA	encodeTablesSSSE3<>+40(SB)/8, $0x0400004004000040
// 48: mask2
DATA	encodeTablesSSSE3<>+48(SB)/8, $0x003f03f0003f03f0
DATA	encodeTablesSSSE3<>+56(SB)/8, $0x003f03f0003f03f0
// 64: mul2
DATA	encodeTablesSSSE3<>+64(SB)/8, $0x0100001001000010
DATA	encodeTablesSSSE3<>+72(SB)/8, $0x0100001001000010
// 80: 51
DATA	encodeTablesSSSE3<>+80(SB)/8, $0x3333333333333333
DATA	encodeTablesSSSE3<>+88(SB)/8, $0x3333333333333333
// 96: 25
DATA	encodeTablesSSSE3<>+96(SB)/8, $0x1919191919191919
DATA	encodeTablesSSSE3<>+104(SB)/8, $0x1919191919191919
// 112: offsets std
DATA	encodeTablesSSSE3<>+112(SB)/8, $0xfcfcfcfcfcfc4741
DATA	encodeTablesSSSE3<>+120(SB)/8, $0x0000f0edfcfcfcfc
// 128: offsets url
DATA	encodeTablesSSSE3<>+128(SB)/8, $0xfcfcfcfcfcfc4741
DATA	encodeTablesSSSE3<>+136(SB)/8, $0x000020effcfcfcfc
GLOBL	encodeTablesSSSE3<>(SB), RODATA|NOPTR, $144

// X8 hi, X9 lo, X10 = 15. out has a nonzero class bit for every valid
// character and zero otherwise.
#define CLASSIFY(x, out, t1, t2) \
	MOVO	x, t1 \
	PAND	X10, t1 \
	MOVO	X9, out \
	PSHUFB	t1, out \
	MOVO	x, t1 \
	PSRLW	$4, t1 \
	PAND	X10, t1 \
	MOVO	X8, t2 \
	PSHUFB	t1, t2 \
	PAND	t2, out

// X11 delta, X12 special, X13 correction, X14/X15 multiply-add weights, X7
// pack. Replace x's characters with sextets, then pack each quantum into
// three bytes: the first 12 bytes of x, followed by four scratch bytes.
#define TRANSLATE(x, t1, t2) \
	MOVO	x, t1 \
	PSRLW	$4, t1 \
	PAND	X10, t1 \
	MOVO	X11, t2 \
	PSHUFB	t1, t2 \
	MOVO	x, t1 \
	PCMPEQB	X12, t1 \
	PAND	X13, t1 \
	PADDB	t2, x \
	PADDB	t1, x \
	PMADDUBSW	X14, x \
	PMADDWL	X15, x \
	PSHUFB	X7, x

// Leave in r a bit per invalid lane of the four vectors X0..X3.
#define CLASSIFY4(r) \
	CLASSIFY(X0, X4, X6, X7) \
	CLASSIFY(X1, X5, X6, X7) \
	PMINUB	X5, X4 \
	CLASSIFY(X2, X5, X6, X7) \
	PMINUB	X5, X4 \
	CLASSIFY(X3, X5, X6, X7) \
	PMINUB	X5, X4 \
	PXOR	X5, X5 \
	PCMPEQB	X4, X5 \
	PMOVMSKB	X5, r

// Translate and pack X0..X3 for the four stores at 0, 12, 24 and 36(DI);
// the last writes four scratch bytes at 48..51 of dst. Register renaming
// keeps the reused temporaries independent.
#define STORE4 \
	MOVOU	80(R9), X7 \
	TRANSLATE(X0, X4, X5) \
	TRANSLATE(X1, X4, X5) \
	TRANSLATE(X2, X4, X5) \
	TRANSLATE(X3, X4, X5)

// func decodeSSSE3(dst, src []byte, url bool) (read, written int)
TEXT ·decodeSSSE3(SB), NOSPLIT, $0-72
	MOVQ	dst_base+0(FP), DI
	MOVQ	dst_len+8(FP), DX
	MOVQ	src_base+24(FP), SI
	MOVQ	src_len+32(FP), CX
	MOVBLZX	url+48(FP), AX
	MOVQ	SI, R10
	MOVQ	DI, R11
	LEAQ	decodeTablesSSSE3<>(SB), R9
	MOVOU	0(R9), X8
	MOVOU	96(R9), X14
	MOVOU	112(R9), X15
	MOVOU	128(R9), X10
	TESTQ	AX, AX
	JNZ	urltables
	MOVOU	16(R9), X9
	MOVOU	48(R9), X11
	MOVOU	144(R9), X12
	MOVOU	176(R9), X13
	JMP	tables
urltables:
	MOVOU	32(R9), X9
	MOVOU	64(R9), X11
	MOVOU	160(R9), X12
	MOVOU	192(R9), X13
tables:
	CMPQ	CX, $256
	JLT	small

lead:
	TESTQ	CX, CX
	JZ	mime
	MOVBLZX	(SI), AX
	CMPB	AL, $10
	JEQ	leadskip
	CMPB	AL, $13
	JNE	mime
leadskip:
	INCQ	SI
	DECQ	CX
	JMP	lead

	// MIME lines: 76 digits, then LF or CR/LF. The fifth vector reads four
	// separator/next-line bytes, which are excluded from validation; its
	// nine decoded bytes use exact stores.
mime:
	CMPQ	CX, $80
	JLT	plain
	CMPQ	DX, $57
	JLT	plain
	MOVBLZX	76(SI), AX
	CMPB	AL, $10
	JEQ	mimeblock
	CMPB	AL, $13
	JNE	plain
mimeblock:
	MOVOU	64(SI), X0
	CLASSIFY(X0, X4, X6, X7)
	PXOR	X5, X5
	PCMPEQB	X4, X5
	PMOVMSKB	X5, BX
	ANDL	$0x0fff, BX
	MOVOU	(SI), X0
	MOVOU	16(SI), X1
	MOVOU	32(SI), X2
	MOVOU	48(SI), X3
	CLASSIFY4(AX)
	ORL	BX, AX
	JNZ	plain
	STORE4
	MOVOU	X0, (DI)
	MOVOU	X1, 12(DI)
	MOVOU	X2, 24(DI)
	MOVOU	X3, 36(DI)
	MOVOU	64(SI), X0
	TRANSLATE(X0, X4, X5)
	MOVQ	X0, R8
	MOVQ	R8, 48(DI)
	PSRLDQ	$8, X0
	MOVQ	X0, R8
	MOVB	R8, 56(DI)
	MOVBLZX	76(SI), AX
	ADDQ	$77, SI
	SUBQ	$77, CX
	ADDQ	$57, DI
	SUBQ	$57, DX
	CMPB	AL, $13
	JNE	mime
	// At least three bytes remain after a 77-byte line.
	MOVBLZX	(SI), AX
	CMPB	AL, $10
	JNE	mime
	INCQ	SI
	DECQ	CX
	JMP	mime

	// Four vectors share one validity decision. A rejected block leaves
	// output untouched and continues in the single-vector loop.
plain:
	CMPQ	CX, $64
	JLT	small
	CMPQ	DX, $52
	JLT	small
	MOVBLZX	(SI), AX
	CMPB	AL, $10
	JEQ	plainskip
	CMPB	AL, $13
	JEQ	plainskip
	MOVOU	(SI), X0
	MOVOU	16(SI), X1
	MOVOU	32(SI), X2
	MOVOU	48(SI), X3
	CLASSIFY4(AX)
	TESTL	AX, AX
	JNZ	small
	STORE4
	MOVOU	X0, (DI)
	MOVOU	X1, 12(DI)
	MOVOU	X2, 24(DI)
	MOVOU	X3, 36(DI)
	ADDQ	$64, SI
	SUBQ	$64, CX
	ADDQ	$48, DI
	SUBQ	$48, DX
	JMP	plain
plainskip:
	INCQ	SI
	DECQ	CX
	JMP	plain

	// Single vectors, CR/LF between quanta and 12/8/4-digit fringes.
small:
	MOVOU	80(R9), X7
smallloop:
	CMPQ	CX, $16
	JLT	smalltail
	CMPQ	DX, $16
	JLT	done
	MOVOU	(SI), X0
	CLASSIFY(X0, X4, X5, X6)
	PXOR	X5, X5
	PCMPEQB	X4, X5
	PMOVMSKB	X5, BX
	TRANSLATE(X0, X5, X6)
	TESTL	BX, BX
	JNZ	fringe
	MOVOU	X0, (DI)
	ADDQ	$16, SI
	SUBQ	$16, CX
	ADDQ	$12, DI
	SUBQ	$12, DX
	JMP	smallloop
smallskip:
	INCQ	SI
	DECQ	CX
	JMP	smallloop

	// Fewer than 16 bytes remain; skip separators before returning so the
	// scalar suffix starts at a digit, as after a rejected vector.
smalltail:
	TESTQ	CX, CX
	JZ	done
	MOVBLZX	(SI), AX
	CMPB	AL, $10
	JEQ	smallskip
	CMPB	AL, $13
	JEQ	smallskip
	JMP	done

	// Check separators only after a vector fails validation.
fringe:
	MOVBLZX	(SI), AX
	CMPB	AL, $10
	JEQ	smallskip
	CMPB	AL, $13
	JEQ	smallskip
	TESTL	$0x0fff, BX
	JZ	fringe12
	TESTL	$0x00ff, BX
	JZ	fringe8
	TESTL	$0x000f, BX
	JNZ	done
	MOVQ	X0, R8
	MOVW	R8, (DI)
	SHRQ	$16, R8
	MOVB	R8, 2(DI)
	ADDQ	$4, SI
	SUBQ	$4, CX
	ADDQ	$3, DI
	SUBQ	$3, DX
	JMP	smallloop
fringe8:
	MOVQ	X0, R8
	MOVL	R8, (DI)
	SHRQ	$32, R8
	MOVW	R8, 4(DI)
	ADDQ	$8, SI
	SUBQ	$8, CX
	ADDQ	$6, DI
	SUBQ	$6, DX
	JMP	smallloop
fringe12:
	MOVQ	X0, R8
	MOVQ	R8, (DI)
	PSRLDQ	$8, X0
	MOVQ	X0, R8
	MOVB	R8, 8(DI)
	ADDQ	$12, SI
	SUBQ	$12, CX
	ADDQ	$9, DI
	SUBQ	$9, DX
	JMP	smallloop

done:
	SUBQ	R10, SI
	SUBQ	R11, DI
	MOVQ	SI, read+56(FP)
	MOVQ	DI, written+64(FP)
	RET

// X8 expand, X9..X12 sextet masks and multipliers, X13 = 51, X14 = 25, X15
// offsets. Encode the 12 bytes at off(SI) (loading 16) into 16 characters.
// Muła's multiply-shift split forms the sextets; saturating v-51, plus one
// for v > 25, selects one of 14 offsets that map sextets to characters.
#define ENCODE12(soff, doff, x, t, u) \
	MOVOU	soff(SI), x \
	PSHUFB	X8, x \
	MOVO	x, t \
	PAND	X9, t \
	PMULHUW	X10, t \
	PAND	X11, x \
	PMULLW	X12, x \
	POR	t, x \
	MOVO	x, t \
	PSUBUSB	X13, t \
	MOVO	x, u \
	PCMPGTB	X14, u \
	PSUBB	u, t \
	MOVO	X15, u \
	PSHUFB	t, u \
	PADDB	u, x \
	MOVOU	x, doff(DI)

// func encodeSSSE3(dst, src []byte, url bool) int
TEXT ·encodeSSSE3(SB), NOSPLIT, $0-64
	MOVQ	dst_base+0(FP), DI
	MOVQ	dst_len+8(FP), DX
	MOVQ	src_base+24(FP), SI
	MOVQ	src_len+32(FP), CX
	MOVBLZX	url+48(FP), AX
	MOVQ	SI, R10
	LEAQ	encodeTablesSSSE3<>(SB), R9
	MOVOU	0(R9), X8
	MOVOU	16(R9), X9
	MOVOU	32(R9), X10
	MOVOU	48(R9), X11
	MOVOU	64(R9), X12
	MOVOU	80(R9), X13
	MOVOU	96(R9), X14
	MOVOU	112(R9), X15
	TESTQ	AX, AX
	JZ	encode48
	MOVOU	128(R9), X15
	// Four 16-byte loads at 12-byte strides read 52 bytes and consume 48.
encode48:
	CMPQ	CX, $52
	JLT	encode12
	CMPQ	DX, $64
	JLT	encode12
	ENCODE12(0, 0, X0, X1, X2)
	ENCODE12(12, 16, X3, X4, X5)
	ENCODE12(24, 32, X0, X1, X2)
	ENCODE12(36, 48, X3, X4, X5)
	ADDQ	$48, SI
	SUBQ	$48, CX
	ADDQ	$64, DI
	SUBQ	$64, DX
	JMP	encode48

	// Load 16 bytes and consume 12, leaving at most 15 bytes to scalar code.
encode12:
	CMPQ	CX, $16
	JLT	encdone
	CMPQ	DX, $16
	JLT	encdone
	ENCODE12(0, 0, X0, X1, X2)
	ADDQ	$12, SI
	SUBQ	$12, CX
	ADDQ	$16, DI
	SUBQ	$16, DX
	JMP	encode12
encdone:
	SUBQ	R10, SI
	MOVQ	SI, ret+56(FP)
	RET

// 0: standard decode values (128), 0x80 for invalid characters
DATA	b64TablesAVX512<>+0(SB)/8, $0x8080808080808080
DATA	b64TablesAVX512<>+8(SB)/8, $0x8080808080808080
DATA	b64TablesAVX512<>+16(SB)/8, $0x8080808080808080
DATA	b64TablesAVX512<>+24(SB)/8, $0x8080808080808080
DATA	b64TablesAVX512<>+32(SB)/8, $0x8080808080808080
DATA	b64TablesAVX512<>+40(SB)/8, $0x3f8080803e808080
DATA	b64TablesAVX512<>+48(SB)/8, $0x3b3a393837363534
DATA	b64TablesAVX512<>+56(SB)/8, $0x8080808080803d3c
DATA	b64TablesAVX512<>+64(SB)/8, $0x0605040302010080
DATA	b64TablesAVX512<>+72(SB)/8, $0x0e0d0c0b0a090807
DATA	b64TablesAVX512<>+80(SB)/8, $0x161514131211100f
DATA	b64TablesAVX512<>+88(SB)/8, $0x8080808080191817
DATA	b64TablesAVX512<>+96(SB)/8, $0x201f1e1d1c1b1a80
DATA	b64TablesAVX512<>+104(SB)/8, $0x2827262524232221
DATA	b64TablesAVX512<>+112(SB)/8, $0x302f2e2d2c2b2a29
DATA	b64TablesAVX512<>+120(SB)/8, $0x8080808080333231
// 128: URL decode values (128)
DATA	b64TablesAVX512<>+128(SB)/8, $0x8080808080808080
DATA	b64TablesAVX512<>+136(SB)/8, $0x8080808080808080
DATA	b64TablesAVX512<>+144(SB)/8, $0x8080808080808080
DATA	b64TablesAVX512<>+152(SB)/8, $0x8080808080808080
DATA	b64TablesAVX512<>+160(SB)/8, $0x8080808080808080
DATA	b64TablesAVX512<>+168(SB)/8, $0x80803e8080808080
DATA	b64TablesAVX512<>+176(SB)/8, $0x3b3a393837363534
DATA	b64TablesAVX512<>+184(SB)/8, $0x8080808080803d3c
DATA	b64TablesAVX512<>+192(SB)/8, $0x0605040302010080
DATA	b64TablesAVX512<>+200(SB)/8, $0x0e0d0c0b0a090807
DATA	b64TablesAVX512<>+208(SB)/8, $0x161514131211100f
DATA	b64TablesAVX512<>+216(SB)/8, $0x3f80808080191817
DATA	b64TablesAVX512<>+224(SB)/8, $0x201f1e1d1c1b1a80
DATA	b64TablesAVX512<>+232(SB)/8, $0x2827262524232221
DATA	b64TablesAVX512<>+240(SB)/8, $0x302f2e2d2c2b2a29
DATA	b64TablesAVX512<>+248(SB)/8, $0x8080808080333231
// 256: pack: byte j of 48 from the reversed 24-bit quanta
DATA	b64TablesAVX512<>+256(SB)/8, $0x090a040506000102
DATA	b64TablesAVX512<>+264(SB)/8, $0x161011120c0d0e08
DATA	b64TablesAVX512<>+272(SB)/8, $0x1c1d1e18191a1415
DATA	b64TablesAVX512<>+280(SB)/8, $0x292a242526202122
DATA	b64TablesAVX512<>+288(SB)/8, $0x363031322c2d2e28
DATA	b64TablesAVX512<>+296(SB)/8, $0x3c3d3e38393a3435
DATA	b64TablesAVX512<>+304(SB)/8, $0x0000000000000000
DATA	b64TablesAVX512<>+312(SB)/8, $0x0000000000000000
// 320: standard alphabet
DATA	b64TablesAVX512<>+320(SB)/8, $0x4847464544434241
DATA	b64TablesAVX512<>+328(SB)/8, $0x504f4e4d4c4b4a49
DATA	b64TablesAVX512<>+336(SB)/8, $0x5857565554535251
DATA	b64TablesAVX512<>+344(SB)/8, $0x6665646362615a59
DATA	b64TablesAVX512<>+352(SB)/8, $0x6e6d6c6b6a696867
DATA	b64TablesAVX512<>+360(SB)/8, $0x767574737271706f
DATA	b64TablesAVX512<>+368(SB)/8, $0x333231307a797877
DATA	b64TablesAVX512<>+376(SB)/8, $0x2f2b393837363534
// 384: URL alphabet
DATA	b64TablesAVX512<>+384(SB)/8, $0x4847464544434241
DATA	b64TablesAVX512<>+392(SB)/8, $0x504f4e4d4c4b4a49
DATA	b64TablesAVX512<>+400(SB)/8, $0x5857565554535251
DATA	b64TablesAVX512<>+408(SB)/8, $0x6665646362615a59
DATA	b64TablesAVX512<>+416(SB)/8, $0x6e6d6c6b6a696867
DATA	b64TablesAVX512<>+424(SB)/8, $0x767574737271706f
DATA	b64TablesAVX512<>+432(SB)/8, $0x333231307a797877
DATA	b64TablesAVX512<>+440(SB)/8, $0x5f2d393837363534
// 448: encode input shuffle: bytes 1, 0, 2, 1 of each triple
DATA	b64TablesAVX512<>+448(SB)/8, $0x0405030401020001
DATA	b64TablesAVX512<>+456(SB)/8, $0x0a0b090a07080607
DATA	b64TablesAVX512<>+464(SB)/8, $0x10110f100d0e0c0d
DATA	b64TablesAVX512<>+472(SB)/8, $0x1617151613141213
DATA	b64TablesAVX512<>+480(SB)/8, $0x1c1d1b1c191a1819
DATA	b64TablesAVX512<>+488(SB)/8, $0x222321221f201e1f
DATA	b64TablesAVX512<>+496(SB)/8, $0x2829272825262425
DATA	b64TablesAVX512<>+504(SB)/8, $0x2e2f2d2e2b2c2a2b
GLOBL	b64TablesAVX512<>(SB), RODATA|NOPTR, $512

// Look up the low seven bits of x's characters; valid characters map below
// 64 and everything else to 0x80, so OR with the input flags bad lanes in k.
#define LOOKUP512(x, v, t, k) \
	VMOVDQU64	x, v \
	VPERMI2B	Z11, Z10, v \
	VPORQ	x, v, t \
	VPMOVB2M	t, k

// Join v's sextets into 24-bit dwords, then gather their bytes in order.
#define PACK512(v) \
	VPMADDUBSW	Z12, v, v \
	VPMADDWD	Z13, v, v \
	VPERMB	v, Z14, v

// func decodeAVX512(dst, src []byte, url bool) (read, written int)
// Decodes 64-character blocks into 48 bytes with AVX-512 VBMI, following
// Muła and Lemire's VPERMI2B lookup and multiply-add packing. CR/LF are
// consumed when the characters before them form complete quanta; a block
// with any other invalid character, or a quantum split by a separator,
// returns the remaining input to the SSSE3 kernel untouched. Every store
// follows validation of all the characters it decodes, loads and masked
// stores stay inside both slices, and output never overtakes input.
//
// After a line of W <= 128 characters (a multiple of four) ends in a one-
// or two-byte separator, line mode decodes each following line of that
// shape in one iteration whose addresses depend only on W: scalar loads
// check the separator, and the (W mod 64)-character tail uses masked loads
// and stores. The general path's separator handling otherwise makes every
// next address depend on a vector result. Any other line returns to the
// general path at its start.
//
// Registers: SI/CX source and remaining length, DI/DX destination and
// remaining length, R13 characters since the line started, R14 line width W
// (0 outside line mode), R15 separator length | first byte<<8 | second<<16,
// K6/K7 the line tail's input/output lanes, R12 all ones.
TEXT ·decodeAVX512(SB), NOSPLIT, $0-72
	MOVQ	dst_base+0(FP), DI
	MOVQ	dst_len+8(FP), DX
	MOVQ	src_base+24(FP), SI
	MOVQ	src_len+32(FP), CX
	MOVBLZX	url+48(FP), AX
	MOVQ	SI, R10
	MOVQ	DI, R11
	LEAQ	b64TablesAVX512<>(SB), R9
	SHLQ	$7, AX
	VMOVDQU64	(R9)(AX*1), Z10
	VMOVDQU64	64(R9)(AX*1), Z11
	VMOVDQU64	256(R9), Z14
	MOVL	$0x01400140, AX
	VPBROADCASTD	AX, Z12
	MOVL	$0x00011000, AX
	VPBROADCASTD	AX, Z13
	MOVL	$10, AX
	VPBROADCASTB	AX, Z15
	MOVL	$13, AX
	VPBROADCASTB	AX, Z16
	MOVQ	$0xffffffffffff, AX
	KMOVQ	AX, K1
	MOVQ	$-1, R12
	XORQ	R13, R13
	XORQ	R14, R14
dec512loop:
	TESTQ	R14, R14
	JNZ	dec512line
	CMPQ	CX, $64
	JLT	dec512done
	CMPQ	DX, $48
	JLT	dec512done
	VMOVDQU8	(SI), Z0
	LOOKUP512(Z0, Z1, Z2, K2)
	KMOVQ	K2, BX
	PACK512(Z1)
	TESTQ	BX, BX
	JNZ	dec512irregular
	VMOVDQU8	Z1, K1, (DI)
	ADDQ	$64, SI
	SUBQ	$64, CX
	ADDQ	$48, DI
	SUBQ	$48, DX
	ADDQ	$64, R13
	JMP	dec512loop
dec512irregular:
	VPCMPEQB	Z15, Z0, K3
	VPCMPEQB	Z16, Z0, K4
	KORQ	K3, K4, K3
	KMOVQ	K3, AX
	TZCNTQ	BX, R8
	BTQ	R8, AX
	JCC	dec512done
	TESTQ	R8, R8
	JZ	dec512skip
	TESTQ	$3, R8
	JNZ	dec512done
	// R8 valid characters precede the separator: store their R8/4*3 bytes.
	MOVQ	R8, BX
	SHRQ	$2, BX
	LEAQ	(BX)(BX*2), BX
	BZHIQ	BX, R12, AX
	KMOVQ	AX, K5
	VMOVDQU8	Z1, K5, (DI)
	ADDQ	R8, SI
	SUBQ	R8, CX
	ADDQ	BX, DI
	SUBQ	BX, DX
	ADDQ	R8, R13
	JMP	dec512loop
dec512skip:
	// Skip the run of separators at lane 0. A one- or two-byte run after
	// a line of 4..128 characters enters line mode with that shape.
	NOTQ	AX
	TZCNTQ	AX, R8
	CMPQ	R8, $2
	JGT	dec512skipped
	TESTQ	R13, R13
	JZ	dec512skipped
	CMPQ	R13, $128
	JGT	dec512skipped
	MOVQ	R13, R14
	MOVBLZX	(SI), AX
	SHLQ	$8, AX
	ORQ	R8, AX
	MOVQ	AX, R15
	CMPQ	R8, $1
	JEQ	dec512learned
	MOVBLZX	1(SI), AX
	SHLQ	$16, AX
	ORQ	AX, R15
dec512learned:
	MOVQ	R14, AX
	ANDQ	$63, AX
	BZHIQ	AX, R12, BX
	KMOVQ	BX, K6
	SHRQ	$2, AX
	LEAQ	(AX)(AX*2), AX
	BZHIQ	AX, R12, BX
	KMOVQ	BX, K7
dec512skipped:
	ADDQ	R8, SI
	SUBQ	R8, CX
	XORQ	R13, R13
	JMP	dec512loop

dec512line:
	// The line and its separator must fit in src, its output in dst.
	MOVQ	R15, AX
	ANDQ	$3, AX
	ADDQ	R14, AX
	CMPQ	CX, AX
	JLT	dec512leave
	MOVQ	R14, BX
	SHRQ	$2, BX
	LEAQ	(BX)(BX*2), BX
	CMPQ	DX, BX
	JLT	dec512leave
	MOVBLZX	(SI)(R14*1), AX
	MOVQ	R15, R8
	SHRQ	$8, R8
	CMPB	AL, R8B
	JNE	dec512leave
	TESTQ	$2, R15
	JZ	dec512lineblocks
	MOVBLZX	1(SI)(R14*1), AX
	SHRQ	$8, R8
	CMPB	AL, R8B
	JNE	dec512leave
dec512lineblocks:
	// Validate the tail and up to two whole blocks before any store.
	// Widths that are multiples of 64 (PEM's 64, or 128) have no tail.
	MOVQ	R14, AX
	ANDQ	$-64, AX
	XORQ	R8, R8
	TESTQ	$63, R14
	JZ	dec512lineblock0
	VMOVDQU8.Z	(SI)(AX*1), K6, Z4
	LOOKUP512(Z4, Z5, Z6, K2)
	KANDQ	K6, K2, K2
	KMOVQ	K2, R8
dec512lineblock0:
	CMPQ	AX, $64
	JLT	dec512linecheck
	VMOVDQU8	(SI), Z0
	LOOKUP512(Z0, Z1, Z6, K3)
	KMOVQ	K3, R13
	ORQ	R13, R8
	CMPQ	AX, $128
	JLT	dec512linecheck
	VMOVDQU8	64(SI), Z2
	LOOKUP512(Z2, Z3, Z6, K3)
	KMOVQ	K3, R13
	ORQ	R13, R8
dec512linecheck:
	TESTQ	R8, R8
	JNZ	dec512leave
	TESTQ	$63, R14
	JZ	dec512linestore0
	MOVQ	AX, R8
	SHRQ	$2, R8
	LEAQ	(R8)(R8*2), R8
	PACK512(Z5)
	VMOVDQU8	Z5, K7, (DI)(R8*1)
dec512linestore0:
	CMPQ	AX, $64
	JLT	dec512lineadvance
	PACK512(Z1)
	VMOVDQU8	Z1, K1, (DI)
	CMPQ	AX, $128
	JLT	dec512lineadvance
	PACK512(Z3)
	VMOVDQU8	Z3, K1, 48(DI)
dec512lineadvance:
	MOVQ	R15, AX
	ANDQ	$3, AX
	ADDQ	R14, AX
	ADDQ	AX, SI
	SUBQ	AX, CX
	ADDQ	BX, DI
	SUBQ	BX, DX
	JMP	dec512line
dec512leave:
	// Decode this line, or stop, in the general path.
	XORQ	R14, R14
	XORQ	R13, R13
	JMP	dec512loop

dec512done:
	VZEROUPPER
	SUBQ	R10, SI
	SUBQ	R11, DI
	MOVQ	SI, read+56(FP)
	MOVQ	DI, written+64(FP)
	RET

// func encodeAVX512(dst, src []byte, url bool) int
// Encodes 48-byte blocks into 64 characters with AVX-512 VBMI: VPERMB
// arranges each triple as bytes 1, 0, 2, 1, VPMULTISHIFTQB extracts the four
// sextets and a second VPERMB, which uses only the low six index bits, maps
// them to the alphabet. The masked load reads exactly 48 bytes.
TEXT ·encodeAVX512(SB), NOSPLIT, $0-64
	MOVQ	dst_base+0(FP), DI
	MOVQ	dst_len+8(FP), DX
	MOVQ	src_base+24(FP), SI
	MOVQ	src_len+32(FP), CX
	MOVBLZX	url+48(FP), AX
	MOVQ	SI, R10
	LEAQ	b64TablesAVX512<>(SB), R9
	SHLQ	$6, AX
	VMOVDQU64	320(R9)(AX*1), Z12
	VMOVDQU64	448(R9), Z10
	MOVQ	$0x3036242a1016040a, AX
	VPBROADCASTQ	AX, Z11
	MOVQ	$0xffffffffffff, AX
	KMOVQ	AX, K1
enc512loop:
	CMPQ	CX, $48
	JLT	enc512done
	CMPQ	DX, $64
	JLT	enc512done
	VMOVDQU8.Z	(SI), K1, Z0
	VPERMB	Z0, Z10, Z0
	VPMULTISHIFTQB	Z0, Z11, Z0
	VPERMB	Z12, Z0, Z0
	VMOVDQU8	Z0, (DI)
	ADDQ	$48, SI
	SUBQ	$48, CX
	ADDQ	$64, DI
	SUBQ	$64, DX
	JMP	enc512loop
enc512done:
	VZEROUPPER
	SUBQ	R10, SI
	MOVQ	SI, ret+56(FP)
	RET

// The AVX2 kernels widen the SSSE3 ones to two 128-bit lanes and use the
// same tables, broadcast to both lanes. VEX encodings throughout, ending in
// VZEROUPPER before the SSSE3 kernel continues.

// Y8 hi, Y9 lo, Y10 = 15. out has a nonzero class bit for every valid
// character and zero otherwise.
#define CLASSIFY256(x, out, t1, t2) \
	VPAND	Y10, x, t1 \
	VPSHUFB	t1, Y9, out \
	VPSRLW	$4, x, t1 \
	VPAND	Y10, t1, t1 \
	VPSHUFB	t1, Y8, t2 \
	VPAND	t2, out, out

// Y11 delta, Y12 special, Y13 correction, Y14/Y15 multiply-add weights, Y7
// pack. Each lane of x becomes 12 decoded bytes and four scratch bytes.
#define TRANSLATE256(x, t1, t2) \
	VPSRLW	$4, x, t1 \
	VPAND	Y10, t1, t1 \
	VPSHUFB	t1, Y11, t2 \
	VPCMPEQB	Y12, x, t1 \
	VPAND	Y13, t1, t1 \
	VPADDB	t2, x, x \
	VPADDB	t1, x, x \
	VPMADDUBSW	Y14, x, x \
	VPMADDWD	Y15, x, x \
	VPSHUFB	Y7, x, x

// Store both lanes of x as 24 bytes at off(DI), writing four scratch bytes
// after them.
#define STORE24(x, xl, off) \
	VMOVDQU	xl, off(DI) \
	VEXTRACTI128	$1, x, (off+12)(DI)

// Leave in r a bit per invalid lane of Y0 and Y1 (64 characters).
#define CLASSIFY64(r) \
	CLASSIFY256(Y0, Y2, Y4, Y5) \
	CLASSIFY256(Y1, Y3, Y4, Y5) \
	VPMINUB	Y3, Y2, Y2 \
	VPXOR	Y4, Y4, Y4 \
	VPCMPEQB	Y4, Y2, Y2 \
	VPMOVMSKB	Y2, r

// func decodeAVX2(dst, src []byte, url bool) (read, written int)
// Leading CR/LF, MIME lines (76 characters, then LF or CR/LF) and plain
// 64-character blocks, each validated before any store; anything else
// returns the remaining input to the SSSE3 kernel.
TEXT ·decodeAVX2(SB), NOSPLIT, $0-72
	MOVQ	dst_base+0(FP), DI
	MOVQ	dst_len+8(FP), DX
	MOVQ	src_base+24(FP), SI
	MOVQ	src_len+32(FP), CX
	MOVBLZX	url+48(FP), AX
	MOVQ	SI, R10
	MOVQ	DI, R11
	LEAQ	decodeTablesSSSE3<>(SB), R9
	VBROADCASTI128	0(R9), Y8
	VBROADCASTI128	80(R9), Y7
	VBROADCASTI128	96(R9), Y14
	VBROADCASTI128	112(R9), Y15
	VBROADCASTI128	128(R9), Y10
	TESTQ	AX, AX
	JNZ	d256url
	VBROADCASTI128	16(R9), Y9
	VBROADCASTI128	48(R9), Y11
	VBROADCASTI128	144(R9), Y12
	VBROADCASTI128	176(R9), Y13
	JMP	d256lead
d256url:
	VBROADCASTI128	32(R9), Y9
	VBROADCASTI128	64(R9), Y11
	VBROADCASTI128	160(R9), Y12
	VBROADCASTI128	192(R9), Y13
d256lead:
	TESTQ	CX, CX
	JZ	d256mime
	MOVBLZX	(SI), AX
	CMPB	AL, $10
	JEQ	d256leadskip
	CMPB	AL, $13
	JNE	d256mime
d256leadskip:
	INCQ	SI
	DECQ	CX
	JMP	d256lead

d256mime:
	CMPQ	CX, $80
	JLT	d256plain
	CMPQ	DX, $57
	JLT	d256plain
	MOVBLZX	76(SI), AX
	CMPB	AL, $10
	JEQ	d256mimeblock
	CMPB	AL, $13
	JNE	d256plain
d256mimeblock:
	// The fringe vector reads four separator/next-line bytes, excluded
	// from validation; its nine decoded bytes use exact stores.
	// The VEX load zeroes Y6's upper lane; ANDL keeps lanes 0..11.
	VMOVDQU	64(SI), X6
	CLASSIFY256(Y6, Y2, Y4, Y5)
	VPXOR	Y4, Y4, Y4
	VPCMPEQB	Y4, Y2, Y2
	VPMOVMSKB	Y2, BX
	ANDL	$0x0fff, BX
	VMOVDQU	(SI), Y0
	VMOVDQU	32(SI), Y1
	CLASSIFY64(AX)
	ORL	BX, AX
	JNZ	d256plain
	TRANSLATE256(Y0, Y4, Y5)
	TRANSLATE256(Y1, Y4, Y5)
	TRANSLATE256(Y6, Y4, Y5)
	STORE24(Y0, X0, 0)
	STORE24(Y1, X1, 24)
	VMOVQ	X6, R8
	MOVQ	R8, 48(DI)
	VPSRLDQ	$8, X6, X6
	VMOVQ	X6, R8
	MOVB	R8, 56(DI)
	MOVBLZX	76(SI), AX
	ADDQ	$77, SI
	SUBQ	$77, CX
	ADDQ	$57, DI
	SUBQ	$57, DX
	CMPB	AL, $13
	JNE	d256mime
	// At least three bytes remain after a 77-byte line.
	MOVBLZX	(SI), AX
	CMPB	AL, $10
	JNE	d256mime
	INCQ	SI
	DECQ	CX
	JMP	d256mime

d256plain:
	CMPQ	CX, $64
	JLT	d256done
	CMPQ	DX, $52
	JLT	d256done
	MOVBLZX	(SI), AX
	CMPB	AL, $10
	JEQ	d256plainskip
	CMPB	AL, $13
	JEQ	d256plainskip
	VMOVDQU	(SI), Y0
	VMOVDQU	32(SI), Y1
	CLASSIFY64(AX)
	TESTL	AX, AX
	JNZ	d256done
	TRANSLATE256(Y0, Y4, Y5)
	TRANSLATE256(Y1, Y4, Y5)
	STORE24(Y0, X0, 0)
	STORE24(Y1, X1, 24)
	ADDQ	$64, SI
	SUBQ	$64, CX
	ADDQ	$48, DI
	SUBQ	$48, DX
	JMP	d256plain
d256plainskip:
	INCQ	SI
	DECQ	CX
	JMP	d256plain

d256done:
	VZEROUPPER
	SUBQ	R10, SI
	SUBQ	R11, DI
	MOVQ	SI, read+56(FP)
	MOVQ	DI, written+64(FP)
	RET

// Y8 expand, Y9..Y12 sextet masks and multipliers, Y13 = 51, Y14 = 25, Y15
// offsets. Encode 24 bytes at soff(SI), 12 per lane (reading 28), into 32
// characters at doff(DI).
#define ENCODE24(soff, doff, x, xl, t, u) \
	VMOVDQU	soff(SI), xl \
	VINSERTI128	$1, (soff+12)(SI), x, x \
	VPSHUFB	Y8, x, x \
	VPAND	Y9, x, t \
	VPMULHUW	Y10, t, t \
	VPAND	Y11, x, x \
	VPMULLW	Y12, x, x \
	VPOR	t, x, x \
	VPSUBUSB	Y13, x, t \
	VPCMPGTB	Y14, x, u \
	VPSUBB	u, t, t \
	VPSHUFB	t, Y15, u \
	VPADDB	u, x, x \
	VMOVDQU	x, doff(DI)

// func encodeAVX2(dst, src []byte, url bool) int
// Encodes 48 bytes into 64 characters per iteration while 52 bytes remain.
TEXT ·encodeAVX2(SB), NOSPLIT, $0-64
	MOVQ	dst_base+0(FP), DI
	MOVQ	dst_len+8(FP), DX
	MOVQ	src_base+24(FP), SI
	MOVQ	src_len+32(FP), CX
	MOVBLZX	url+48(FP), AX
	MOVQ	SI, R10
	LEAQ	encodeTablesSSSE3<>(SB), R9
	VBROADCASTI128	0(R9), Y8
	VBROADCASTI128	16(R9), Y9
	VBROADCASTI128	32(R9), Y10
	VBROADCASTI128	48(R9), Y11
	VBROADCASTI128	64(R9), Y12
	VBROADCASTI128	80(R9), Y13
	VBROADCASTI128	96(R9), Y14
	SHLQ	$4, AX
	VBROADCASTI128	112(R9)(AX*1), Y15
e256loop:
	CMPQ	CX, $52
	JLT	e256done
	CMPQ	DX, $64
	JLT	e256done
	ENCODE24(0, 0, Y0, X0, Y1, Y2)
	ENCODE24(24, 32, Y3, X3, Y4, Y5)
	ADDQ	$48, SI
	SUBQ	$48, CX
	ADDQ	$64, DI
	SUBQ	$64, DX
	JMP	e256loop
e256done:
	VZEROUPPER
	SUBQ	R10, SI
	MOVQ	SI, ret+56(FP)
	RET
