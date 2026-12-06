/* generated h264 idct core fixed */
	.arch armv6
	.eabi_attribute 27, 3
	.fpu vfp
	.eabi_attribute 20, 1
	.eabi_attribute 21, 1
	.eabi_attribute 23, 3
	.eabi_attribute 24, 1
	.eabi_attribute 25, 1
	.eabi_attribute 26, 2
	.eabi_attribute 30, 2
	.eabi_attribute 34, 1
	.eabi_attribute 18, 4
	.file	"idct2.c"
	.text
	.align	2
	.global	ff_h264_idct_add_armv6
	.type	ff_h264_idct_add_armv6, %function
ff_h264_idct_add_armv6:
	@ args = 0, pretend = 0, frame = 40
	@ frame_needed = 0, uses_anonymous_args = 0
	stmfd	sp!, {r4, r5, r6, r7, r8, r9, r10, fp, lr}
	sub	sp, sp, #44
	ldrsh	r7, [r1, #18]
	ldrsh	ip, [r1, #28]
	mov	r3, r0
	str	r7, [sp, #16]
	ldrsh	r0, [r1, #26]
	ldrsh	r7, [r1, #10]
	ldrh	r4, [r1]
	str	ip, [sp, #36]
	ldrsh	ip, [r1, #8]
	ldrsh	r8, [r1, #24]
	str	r0, [sp, #32]
	str	r7, [sp, #28]
	ldrsh	r0, [r1, #16]
	ldrsh	r7, [r1, #4]
	add	r4, r4, #32
	ldrsh	r10, [r1, #22]
	sxth	r4, r4
	ldrsh	r6, [r1, #6]
	ldrsh	lr, [r1, #2]
	str	r7, [sp, #20]
	rsb	r7, r0, r4
	add	r0, r4, r0
	rsb	r4, r8, ip, asr #1
	ldrsh	r9, [r1, #14]
	ldrsh	r5, [r1, #30]
	uxth	r7, r7
	add	ip, ip, r8, asr #1
	uxth	r4, r4
	str	lr, [sp, #12]
	add	lr, r4, r7
	rsb	r4, r4, r7
	add	r7, r6, r10
	uxth	ip, ip
	uxth	r0, r0
	strh	lr, [r1, #8]	@ movhi
	rsb	r6, r10, r6
	rsb	lr, ip, r0
	uxth	r10, r7
	add	r7, r9, r5, asr #1
	rsb	r5, r5, r9, asr #1
	strh	r4, [r1, #16]	@ movhi
	str	lr, [sp, #24]
	ldr	r4, [sp, #16]
	ldr	lr, [sp, #12]
	uxth	r9, r5
	add	r0, ip, r0
	str	r9, [sp, #8]
	ldr	ip, [sp, #32]
	add	r9, lr, r4
	rsb	lr, r4, lr
	ldr	r4, [sp, #28]
	ldrsh	r8, [r1, #20]
	uxth	r6, r6
	ldrsh	fp, [r1, #12]
	str	r10, [sp]
	str	r6, [sp, #4]
	add	r5, r4, ip, asr #1
	rsb	r4, ip, r4, asr #1
	ldr	ip, [sp, #20]
	uxth	r4, r4
	add	r10, ip, r8
	rsb	r8, r8, ip
	ldr	ip, [sp, #36]
	uxth	lr, lr
	strh	r0, [r1]	@ movhi
	add	r6, fp, ip, asr #1
	rsb	fp, ip, fp, asr #1
	uxth	ip, r6
	ldrh	r6, [sp, #24]
	uxth	r9, r9
	uxth	r5, r5
	strh	r6, [r1, #24]	@ movhi
	sxth	r6, r0
	add	r0, r4, lr
	rsb	lr, r4, lr
	strh	lr, [r1, #18]	@ movhi
	rsb	lr, r5, r9
	add	r5, r5, r9
	ldr	r4, [sp]
	uxth	r8, r8
	uxth	fp, fp
	strh	lr, [r1, #26]	@ movhi
	strh	r5, [r1, #2]	@ movhi
	uxth	r10, r10
	sxth	lr, r5
	uxth	r7, r7
	add	r5, fp, r8
	strh	r0, [r1, #10]	@ movhi
	strh	r5, [r1, #12]	@ movhi
	add	r0, r7, r4
	rsb	r7, r7, r4
	add	r4, ip, r10
	rsb	ip, ip, r10
	ldmib	sp, {r5, r10}
	sxth	r9, r0
	rsb	fp, fp, r8
	strh	fp, [r1, #20]	@ movhi
	sxth	r8, r4
	add	fp, r10, r5
	rsb	r10, r10, r5
	strh	fp, [r1, #14]	@ movhi
	strh	r4, [r1, #4]	@ movhi
	strh	r10, [r1, #22]	@ movhi
	strh	r7, [r1, #30]	@ movhi
	strh	r0, [r1, #6]	@ movhi
	strh	ip, [r1, #28]	@ movhi
	add	r0, r6, r8
	ldrb	ip, [r3]	@ zero_extendqisi2
	add	r4, lr, r9, asr #1
	add	r5, r0, r4
	rsb	lr, r9, lr, asr #1
	add	ip, ip, r5, asr #6
	usat	ip, #8, ip
	strb	ip, [r3]
	rsb	r6, r8, r6
	ldrb	ip, [r3, r2]	@ zero_extendqisi2
	add	r5, r6, lr
	rsb	r6, lr, r6
	add	ip, ip, r5, asr #6
	usat	ip, #8, ip
	strb	ip, [r3, r2]
	ldrb	r8, [r3, r2, asl #1]	@ zero_extendqisi2
	add	ip, r2, r2, asl #1
	rsb	r4, r4, r0
	add	r6, r8, r6, asr #6
	usat	r6, #8, r6
	strb	r6, [r3, r2, asl #1]
	ldrb	r0, [r3, ip]	@ zero_extendqisi2
	add	r8, r2, #1
	add	r6, r8, r2
	add	r0, r0, r4, asr #6
	usat	r0, #8, r0
	strb	r0, [r3, ip]
	ldrsh	r0, [r1, #14]
	ldrsh	ip, [r1, #8]
	ldrsh	r9, [r1, #12]
	ldrsh	lr, [r1, #10]
	ldrb	r4, [r3, #1]	@ zero_extendqisi2
	add	r5, ip, r9
	add	r7, lr, r0, asr #1
	add	r10, r5, r7
	rsb	lr, r0, lr, asr #1
	add	r4, r4, r10, asr #6
	usat	r4, #8, r4
	strb	r4, [r3, #1]
	rsb	r0, r9, ip
	ldrb	ip, [r3, r8]	@ zero_extendqisi2
	add	r4, r0, lr
	rsb	r0, lr, r0
	add	ip, ip, r4, asr #6
	usat	ip, #8, ip
	strb	ip, [r3, r8]
	ldrb	ip, [r3, r6]	@ zero_extendqisi2
	add	lr, r6, r2
	rsb	r5, r7, r5
	add	r0, ip, r0, asr #6
	usat	r0, #8, r0
	strb	r0, [r3, r6]
	ldrb	r0, [r3, lr]	@ zero_extendqisi2
	add	r8, r2, #2
	add	r6, r8, r2
	add	r0, r0, r5, asr #6
	usat	r0, #8, r0
	strb	r0, [r3, lr]
	ldrsh	lr, [r1, #22]
	ldrsh	r0, [r1, #18]
	ldrsh	ip, [r1, #16]
	ldrsh	r9, [r1, #20]
	ldrb	r4, [r3, #2]	@ zero_extendqisi2
	add	r7, r0, lr, asr #1
	add	r5, ip, r9
	add	r10, r5, r7
	rsb	lr, lr, r0, asr #1
	add	r4, r4, r10, asr #6
	usat	r4, #8, r4
	strb	r4, [r3, #2]
	rsb	r0, r9, ip
	ldrb	ip, [r3, r8]	@ zero_extendqisi2
	add	r4, r0, lr
	rsb	r0, lr, r0
	add	ip, ip, r4, asr #6
	usat	ip, #8, ip
	strb	ip, [r3, r8]
	ldrb	ip, [r3, r6]	@ zero_extendqisi2
	add	lr, r6, r2
	rsb	r7, r7, r5
	add	r0, ip, r0, asr #6
	usat	r0, #8, r0
	strb	r0, [r3, r6]
	ldrb	r0, [r3, lr]	@ zero_extendqisi2
	add	r8, r2, #3
	add	r5, r8, r2
	add	r0, r0, r7, asr #6
	usat	r0, #8, r0
	strb	r0, [r3, lr]
	ldrsh	lr, [r1, #30]
	ldrsh	r6, [r1, #24]
	ldrsh	r0, [r1, #28]
	ldrsh	r4, [r1, #26]
	ldrb	r7, [r3, #3]	@ zero_extendqisi2
	add	ip, r6, r0
	rsb	r0, r0, r6
	add	r6, r4, lr, asr #1
	add	r9, ip, r6
	rsb	r4, lr, r4, asr #1
	add	lr, r7, r9, asr #6
	usat	lr, #8, lr
	strb	lr, [r3, #3]
	ldrb	lr, [r3, r8]	@ zero_extendqisi2
	add	r7, r0, r4
	rsb	r0, r4, r0
	add	lr, lr, r7, asr #6
	usat	lr, #8, lr
	strb	lr, [r3, r8]
	ldrb	lr, [r3, r5]	@ zero_extendqisi2
	add	r2, r5, r2
	rsb	r6, r6, ip
	add	r0, lr, r0, asr #6
	usat	r0, #8, r0
	strb	r0, [r3, r5]
	ldrb	ip, [r3, r2]	@ zero_extendqisi2
	mov	r0, r1
	mov	r1, #0
	add	ip, ip, r6, asr #6
	usat	ip, #8, ip
	strb	ip, [r3, r2]
	mov	r2, #32
	add	sp, sp, #44
	@ sp needed
	ldmfd	sp!, {r4, r5, r6, r7, r8, r9, r10, fp, lr}
	b	memset(PLT)
	.size	ff_h264_idct_add_armv6, .-ff_h264_idct_add_armv6
	.align	2
	.global	ff_h264_idct_dc_add_armv6
	.type	ff_h264_idct_dc_add_armv6, %function
ff_h264_idct_dc_add_armv6:
	@ args = 0, pretend = 0, frame = 0
	@ frame_needed = 0, uses_anonymous_args = 0
	ldrsh	r3, [r1]
	mov	ip, #0
	stmfd	sp!, {r4, r5, lr}
	add	r3, r3, #32
	strh	ip, [r1]	@ movhi
	ldrb	r4, [r0]	@ zero_extendqisi2
	ldrb	lr, [r0, #1]	@ zero_extendqisi2
	ldrb	ip, [r0, #2]	@ zero_extendqisi2
	ldrb	r1, [r0, #3]	@ zero_extendqisi2
	mov	r3, r3, asr #6
	add	r4, r4, r3
	add	lr, lr, r3
	add	ip, ip, r3
	add	r1, r1, r3
	usat	r4, #8, r4
	usat	lr, #8, lr
	usat	ip, #8, ip
	usat	r1, #8, r1
	strb	ip, [r0, #2]
	strb	r1, [r0, #3]
	strb	r4, [r0]
	strb	lr, [r0, #1]
	ldrb	lr, [r0, r2]	@ zero_extendqisi2
	add	r1, r0, r2
	add	ip, r1, r2
	add	lr, lr, r3
	usat	lr, #8, lr
	strb	lr, [r0, r2]
	ldrb	r5, [r1, #1]	@ zero_extendqisi2
	ldrb	r4, [r1, #2]	@ zero_extendqisi2
	ldrb	lr, [r1, #3]	@ zero_extendqisi2
	add	r5, r5, r3
	add	r4, r4, r3
	add	lr, lr, r3
	usat	r5, #8, r5
	usat	r4, #8, r4
	usat	lr, #8, lr
	strb	lr, [r1, #3]
	strb	r5, [r1, #1]
	strb	r4, [r1, #2]
	ldrb	r4, [r0, r2, asl #1]	@ zero_extendqisi2
	add	lr, ip, r2
	add	r4, r4, r3
	usat	r4, #8, r4
	strb	r4, [r0, r2, asl #1]
	ldrb	r5, [ip, #1]	@ zero_extendqisi2
	ldrb	r4, [ip, #2]	@ zero_extendqisi2
	ldrb	r0, [ip, #3]	@ zero_extendqisi2
	add	r5, r5, r3
	add	r4, r4, r3
	add	r0, r0, r3
	usat	r0, #8, r0
	usat	r5, #8, r5
	usat	r4, #8, r4
	strb	r5, [ip, #1]
	strb	r4, [ip, #2]
	strb	r0, [ip, #3]
	ldrb	r0, [r1, r2, asl #1]	@ zero_extendqisi2
	add	r0, r0, r3
	usat	r0, #8, r0
	strb	r0, [r1, r2, asl #1]
	ldrb	r0, [lr, #1]	@ zero_extendqisi2
	ldrb	r1, [lr, #2]	@ zero_extendqisi2
	ldrb	r2, [lr, #3]	@ zero_extendqisi2
	add	r0, r0, r3
	add	r1, r1, r3
	add	r3, r2, r3
	usat	r0, #8, r0
	usat	r1, #8, r1
	usat	r3, #8, r3
	strb	r0, [lr, #1]
	strb	r1, [lr, #2]
	strb	r3, [lr, #3]
	ldmfd	sp!, {r4, r5, pc}
	.size	ff_h264_idct_dc_add_armv6, .-ff_h264_idct_dc_add_armv6
	.align	2
	.global	ff_h264_idct8_add_armv6
	.type	ff_h264_idct8_add_armv6, %function
ff_h264_idct8_add_armv6:
	@ args = 0, pretend = 0, frame = 64
	@ frame_needed = 0, uses_anonymous_args = 0
	stmfd	sp!, {r4, r5, r6, r7, r8, r9, r10, fp, lr}
	sub	sp, sp, #68
	add	r3, r1, #30
	mov	ip, r3
	str	r3, [sp, #4]
	ldrh	r3, [r1]
	str	r2, [sp, #60]
	add	r2, r1, #62
	str	r2, [sp, #16]
	mov	r10, r1
	add	r2, r1, #46
	add	lr, r1, #94
	add	r4, r1, #110
	add	r5, r1, #14
	add	fp, r1, #78
	str	r2, [sp, #12]
	add	r3, r3, #32
	mov	r2, #8
	str	r1, [sp, #56]
	str	lr, [sp, #40]
	str	r4, [sp]
	str	r5, [sp, #8]
	str	r0, [sp, #52]
	str	ip, [sp, #32]
	str	lr, [sp, #44]
	str	fp, [sp, #24]
	str	r4, [sp, #20]
	str	r5, [sp, #28]
	str	r1, [sp, #48]
	str	r2, [sp, #36]
	strh	r3, [r1]	@ movhi
.L6:
	ldr	r3, [sp, #24]
	ldr	r1, [sp, #16]
	ldrsh	r8, [r10]
	ldrsh	r4, [r3, #2]!
	add	r10, r10, #2
	str	r3, [sp, #24]
	ldr	r3, [sp, #12]
	ldrsh	r5, [r3, #2]!
	str	r3, [sp, #12]
	ldr	r3, [sp]
	rsb	ip, r5, r4
	add	r2, r4, r5
	ldrsh	r7, [r3, #2]!
	str	r3, [sp]
	ldr	r3, [sp, #28]
	rsb	ip, r7, ip
	sub	ip, ip, r7, asr #1
	ldrsh	r6, [r3, #2]!
	str	r3, [sp, #28]
	ldr	r3, [sp, #4]
	add	r0, r7, r6
	add	r2, r6, r2
	ldrsh	r9, [r3, #2]!
	rsb	r0, r5, r0
	sub	r0, r0, r5, asr #1
	str	r3, [sp, #4]
	ldr	r3, [sp, #40]
	add	r2, r2, r6, asr #1
	ldrsh	lr, [r3, #2]!
	str	r3, [sp, #40]
	ldrsh	r3, [r1, #2]!
	str	r1, [sp, #16]
	rsb	r1, r6, r7
	add	r1, r4, r1
	add	r1, r1, r4, asr #1
	add	r5, r8, r3
	add	r4, r9, lr, asr #1
	rsb	r3, r3, r8
	rsb	lr, lr, r9, asr #1
	add	r8, r5, r4
	add	r9, r3, lr
	sub	r6, r2, ip, asr #2
	rsb	lr, lr, r3
	ldr	r3, [sp, #36]
	uxth	r8, r8
	uxth	r6, r6
	subs	r3, r3, #1
	str	r3, [sp, #36]
	add	r3, r8, r6
	strh	r3, [r10, #-2]	@ movhi
	ldr	r3, [sp, #20]
	rsb	r7, r1, r0, asr #2
	rsb	r6, r6, r8
	strh	r6, [r3, #2]!	@ movhi
	str	r3, [sp, #20]
	ldr	r3, [sp, #8]
	uxth	r7, r7
	uxth	r9, r9
	rsb	r4, r4, r5
	add	r5, r9, r7
	strh	r5, [r3, #2]!	@ movhi
	str	r3, [sp, #8]
	ldr	r3, [sp, #44]
	add	r0, r0, r1, asr #2
	add	ip, ip, r2, asr #2
	rsb	r7, r7, r9
	strh	r7, [r3, #2]!	@ movhi
	str	r3, [sp, #44]
	ldr	r3, [sp, #32]
	uxth	ip, ip
	uxth	r4, r4
	uxth	r0, r0
	uxth	lr, lr
	add	r8, lr, r0
	add	r1, r4, ip
	rsb	lr, r0, lr
	rsb	r4, ip, r4
	strh	r8, [r3, #2]!	@ movhi
	strh	lr, [fp, #2]!	@ movhi
	str	r3, [sp, #32]
	strh	r1, [r10, #46]	@ movhi
	strh	r4, [r10, #62]	@ movhi
	bne	.L6
	ldr	r3, [sp, #52]
	ldr	r0, [sp, #48]
	mov	r2, r3
	str	r3, [sp]
	ldr	r3, [sp, #60]
	add	r2, r2, r3
	str	r2, [sp, #32]
	add	r2, r2, r3
	str	r2, [sp, #28]
	add	r2, r2, r3
	str	r2, [sp, #24]
	add	r2, r2, r3
	str	r2, [sp, #20]
	add	r2, r2, r3
	add	r5, r2, r3
	add	r3, r5, r3
	mov	r10, r5
	str	r3, [sp, #12]
	mov	r3, #8
	str	r2, [sp, #16]
	str	r3, [sp, #8]
.L7:
	ldrsh	r7, [r0, #10]
	ldrsh	r8, [r0, #6]
	ldrsh	r3, [r0, #14]
	ldrsh	r9, [r0, #2]
	ldrsh	fp, [r0, #4]
	ldrsh	r5, [r0, #12]
	rsb	r4, r8, r7
	add	ip, r7, r8
	rsb	r4, r3, r4
	sub	r4, r4, r3, asr #1
	add	ip, r9, ip
	ldrsh	r1, [r0]
	ldrsh	r2, [r0, #8]
	add	ip, ip, r9, asr #1
	add	lr, fp, r5, asr #1
	sub	r6, ip, r4, asr #2
	rsb	r5, r5, fp, asr #1
	ldr	fp, [sp]
	str	r6, [sp, #4]
	add	r6, r1, r2
	rsb	r2, r2, r1
	ldr	r1, [sp, #4]
	ldrb	fp, [fp]	@ zero_extendqisi2
	str	r6, [sp, #36]
	add	r6, r6, lr
	add	r1, r6, r1
	add	ip, r4, ip, asr #2
	add	fp, fp, r1, asr #6
	add	r1, r3, r9
	rsb	r3, r9, r3
	rsb	r1, r8, r1
	add	r3, r7, r3
	sub	r8, r1, r8, asr #1
	add	r7, r3, r7, asr #1
	ldr	r1, [sp, #32]
	ldr	r3, [sp]
	usat	fp, #8, fp
	rsb	r9, r7, r8, asr #2
	strb	fp, [r3], #1
	add	fp, r2, r5
	str	r3, [sp]
	ldrb	r3, [r1]	@ zero_extendqisi2
	add	r4, fp, r9
	rsb	r2, r5, r2
	add	r3, r3, r4, asr #6
	ldr	r4, [sp, #28]
	usat	r3, #8, r3
	strb	r3, [r1], #1
	add	r7, r8, r7, asr #2
	ldrb	r3, [r4]	@ zero_extendqisi2
	str	r1, [sp, #32]
	add	r1, r2, r7
	ldr	r5, [sp, #36]
	add	r3, r3, r1, asr #6
	mov	r1, r4
	ldr	r4, [sp, #24]
	usat	r3, #8, r3
	strb	r3, [r1], #1
	rsb	lr, lr, r5
	ldrb	r3, [r4]	@ zero_extendqisi2
	str	r1, [sp, #28]
	add	r1, lr, ip
	rsb	ip, ip, lr
	add	r3, r3, r1, asr #6
	mov	r1, r4
	usat	r3, #8, r3
	strb	r3, [r1], #1
	ldr	r3, [sp, #20]
	str	r1, [sp, #24]
	rsb	r7, r7, r2
	ldrb	lr, [r3]	@ zero_extendqisi2
	rsb	fp, r9, fp
	add	r0, r0, #16
	add	ip, lr, ip, asr #6
	usat	ip, #8, ip
	strb	ip, [r3], #1
	str	r3, [sp, #20]
	ldr	r3, [sp, #16]
	ldr	r1, [sp, #4]
	ldrb	r2, [r3]	@ zero_extendqisi2
	rsb	r6, r1, r6
	ldr	r1, [sp, #8]
	add	r7, r2, r7, asr #6
	usat	r7, #8, r7
	strb	r7, [r3], #1
	ldrb	r9, [r10]	@ zero_extendqisi2
	ldr	r2, [sp, #12]
	str	r3, [sp, #16]
	add	fp, r9, fp, asr #6
	usat	fp, #8, fp
	strb	fp, [r10], #1
	ldrb	r3, [r2]	@ zero_extendqisi2
	subs	r1, r1, #1
	str	r1, [sp, #8]
	add	r6, r3, r6, asr #6
	mov	r3, r2
	usat	r6, #8, r6
	strb	r6, [r3], #1
	str	r3, [sp, #12]
	bne	.L7
	ldr	r0, [sp, #56]
	mov	r2, #128
	add	sp, sp, #68
	@ sp needed
	ldmfd	sp!, {r4, r5, r6, r7, r8, r9, r10, fp, lr}
	b	memset(PLT)
	.size	ff_h264_idct8_add_armv6, .-ff_h264_idct8_add_armv6
	.align	2
	.global	ff_h264_idct8_dc_add_armv6
	.type	ff_h264_idct8_dc_add_armv6, %function
ff_h264_idct8_dc_add_armv6:
	@ args = 0, pretend = 0, frame = 0
	@ frame_needed = 0, uses_anonymous_args = 0
	ldrsh	r3, [r1]
	stmfd	sp!, {r4, r5, r6, r7, r8, r9, lr}
	add	r8, r0, #1
	add	r3, r3, #32
	mov	r9, #8
	mov	r3, r3, asr #6
	mov	ip, #0
	strh	ip, [r1]	@ movhi
.L13:
	ldrb	r1, [r8, #-1]	@ zero_extendqisi2
	subs	r9, r9, #1
	add	r1, r1, r3
	usat	r1, #8, r1
	strb	r1, [r8, #-1]
	ldrb	r7, [r0, #1]	@ zero_extendqisi2
	ldrb	r6, [r0, #2]	@ zero_extendqisi2
	ldrb	r5, [r0, #3]	@ zero_extendqisi2
	ldrb	r4, [r0, #4]	@ zero_extendqisi2
	ldrb	lr, [r0, #5]	@ zero_extendqisi2
	ldrb	ip, [r0, #6]	@ zero_extendqisi2
	ldrb	r1, [r0, #7]	@ zero_extendqisi2
	add	r7, r7, r3
	add	r6, r6, r3
	add	r5, r5, r3
	add	r4, r4, r3
	add	lr, lr, r3
	add	ip, ip, r3
	add	r1, r1, r3
	usat	r7, #8, r7
	usat	r6, #8, r6
	usat	r5, #8, r5
	usat	r4, #8, r4
	usat	lr, #8, lr
	usat	ip, #8, ip
	usat	r1, #8, r1
	strb	r7, [r0, #1]
	strb	r6, [r0, #2]
	strb	r5, [r0, #3]
	strb	r4, [r0, #4]
	strb	lr, [r0, #5]
	strb	ip, [r0, #6]
	strb	r1, [r0, #7]
	add	r8, r8, r2
	add	r0, r0, r2
	bne	.L13
	ldmfd	sp!, {r4, r5, r6, r7, r8, r9, pc}
	.size	ff_h264_idct8_dc_add_armv6, .-ff_h264_idct8_dc_add_armv6
	.ident	"GCC: (GNU) 4.9 20140827 (prerelease)"
	.section	.note.GNU-stack,"",%progbits
