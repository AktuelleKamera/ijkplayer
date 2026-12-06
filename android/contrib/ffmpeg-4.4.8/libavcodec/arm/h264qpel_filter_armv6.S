/* H.264 8-bit luma interpolation for ARMv6. LGPL-2.1-or-later. */
        .syntax unified
        .arch armv6
        .arm
        .text
        .align 2

/* p points to the first of six samples. r0 receives the unrounded sum.
 * Coefficients in source order are 1, -5, 20, 20, -5, 1. */
        .macro filter load, p, step
        \load           r0, [\p], \step
        \load           r1, [\p], \step
        \load           r2, [\p], \step
        \load           r3, [\p], \step
        add             r2, r2, r3
        add             r2, r2, r2, lsl #2
        \load           r3, [\p], \step
        add             r1, r1, r3
        add             r1, r1, r1, lsl #2
        \load           r3, [\p]
        add             r0, r0, r3
        add             r0, r0, r2, lsl #2
        sub             r0, r0, r1
        .endm

#if defined(__ARM_FEATURE_UNALIGNED) && defined(__ARMEL__)
/* Four adjacent horizontal sums. Each of the six taps is loaded once for
 * both lane pairs. Even/odd results are zipped into the original tmp layout.
 * Intermediate positive halfwords cannot carry; final subtraction is signed. */
        .macro hv_h4 x
        ldr             r0,  [r5, #(\x+0)]
        ldr             r1,  [r5, #(\x+1)]
        ldr             r2,  [r5, #(\x+2)]
        ldr             r3,  [r5, #(\x+3)]
        ldr             r10, [r5, #(\x+4)]
        ldr             r11, [r5, #(\x+5)]
        .irp rotate,0,8
        uxtb16          ip, r2, ror #\rotate
        uxtab16         ip, ip, r3, ror #\rotate
        uxtb16          lr, r1, ror #\rotate
        uxtab16         lr, lr, r10, ror #\rotate
        add             ip, ip, ip, lsl #2
        add             lr, lr, lr, lsl #2
        .if \rotate == 0
        uxtb16          r9, r0
        uxtab16         r9, r9, r11
        add             r9, r9, ip, lsl #2
        ssub16          r9, r9, lr
        .else
        uxtb16          r0, r0, ror #8
        uxtab16         r0, r0, r11, ror #8
        add             r0, r0, ip, lsl #2
        ssub16          r0, r0, lr
        .endif
        .endr
        pkhbt           r1, r9, r0, lsl #16
        pkhtb           r0, r0, r9, asr #16
        str             r1, [r4, #(2*\x)]
        str             r0, [r4, #(2*\x+4)]
        .endm

/* One output row of two adjacent columns. Only the newest tap is loaded;
 * the other five rows remain in registers. Pairwise sums of two horizontal
 * intermediates are in [-5100,21420], so sadd16 is exact. smuad evaluates
 * 20*mid - 5*near in signed 32-bit precision before the single rounding. */
        .macro hv_v2 a, b, c, d, e, f, avg
        ldr             \f, [r6], r7
        sadd16          ip, \c, \d
        sadd16          lr, \b, \e
        pkhbt           r11, ip, lr, lsl #16
        pkhtb           lr, lr, ip, asr #16
        sadd16          \a, \a, \f
        smuad           r11, r11, r10
        smuad           lr, lr, r10
        sxtah           r11, r11, \a
        sxtah           lr, lr, \a, ror #16
        add             r11, r11, #512
        add             lr, lr, #512
        usat            r11, #8, r11, asr #10
        usat            lr, #8, lr, asr #10
        orr             r11, r11, lr, lsl #8
        .if \avg
        ldrh            ip, [r8]
        mvn             r11, r11
        mvn             ip, ip
        uhadd8          r11, r11, ip
        mvn             r11, r11
        .endif
        strh            r11, [r8], r9
        .endm

        /* Filter two lanes from the six preloaded words, retaining the
         * words for the other pair of lanes. Pack clipped bytes at 0 and 2. */
        .macro filter_loaded edge, mid, neg, rotate
        uxtb16          \edge, r0, ror #\rotate
        uxtab16         \edge, \edge, r11, ror #\rotate
        uxtb16          \mid, r2, ror #\rotate
        uxtab16         \mid, \mid, r3, ror #\rotate
        add             \mid, \mid, \mid, lsl #2
        add             \edge, \edge, \mid, lsl #2
        uxtb16          \neg, r1, ror #\rotate
        uxtab16         \neg, \neg, r10, ror #\rotate
        add             \neg, \neg, \neg, lsl #2
        ssub16          \edge, \edge, \neg
        sxth            \mid, \edge
        asr             \edge, \edge, #16
        add             \mid, \mid, #16
        add             \edge, \edge, #16
        usat            \mid, #8, \mid, asr #5
        usat            \edge, #8, \edge, asr #5
        orr             \edge, \mid, \edge, lsl #16
        .endm

        .macro store_vertical_four average, offset
        add             lr, r5, #\offset
        ldr             r0, [lr], r7
        ldr             r1, [lr], r7
        ldr             r2, [lr], r7
        ldr             r3, [lr], r7
        ldr             r10, [lr], r7
        ldr             r11, [lr]
        filter_loaded   r9, lr, r12, 0
        filter_loaded   r0, lr, r12, 8
        orr             r9, r9, r0, lsl #8
        .if \average
        ldr             r0, [r4, #\offset]
        mvn             r0, r0
        mvn             r9, r9
        uhadd8          r9, r9, r0
        mvn             r9, r9
        .endif
        str             r9, [r4, #\offset]
        .endm
#endif

        .macro h_or_v name, vertical, average
        .global \name
        .type \name, %function
\name:
        push            {r4-r11, lr}
        mov             r4, r0
        mov             r6, r2
        mov             r7, r3
        .if \vertical
        sub             r5, r1, r7, lsl #1
        .else
        sub             r5, r1, #2
        .endif
        mov             r8, #8
1:
#if defined(__ARM_FEATURE_UNALIGNED) && defined(__ARMEL__)
        store_vertical_four \average, 0
        store_vertical_four \average, 4
#else
        mov             r9, #0
2:
        add             r10, r5, r9
        .if \vertical
        filter          ldrb, r10, r7
        .else
        filter          ldrb, r10, #1
        .endif
        add             r0, r0, #16
        usat            r0, #8, r0, asr #5
        .if \average
        ldrb            r1, [r4, r9]
        add             r0, r0, r1
        add             r0, r0, #1
        lsr             r0, r0, #1
        .endif
        strb            r0, [r4, r9]
        add             r9, r9, #1
        cmp             r9, #8
        bne             2b
#endif
        add             r4, r4, r6
        add             r5, r5, r7
        subs            r8, r8, #1
        bne             1b
        pop             {r4-r11, pc}
        .size \name, .-\name
        .endm

/* U(i) = [src[i], src[i+2]] in two halfwords, starting at x-2. Bias U(i)
 * by one for even i: either parity of the six taps has coefficient sum 16
 * (1+20-5 or -5+20+1), so this folds in the exact rounding term. */
#if defined(__ARM_FEATURE_UNALIGNED) && defined(__ARMEL__)
/* Per lane: ((a+f) + 20*(c+d) - 5*(b+e) + 16) >> 5, clipped to byte.
 * Positive partial sums fit in int16_t. ssub16 prevents borrow between
 * lanes; clipping the rounded numerator to 0..8191 avoids scalar unpack. */
        .macro h_pair a,b,c,d,e,f,mid,near
        add             \mid, \c, \d
        add             \near, \b, \e
        add             \a, \a, \f
        add             \mid, \mid, \mid, lsl #2
        add             \near, \near, \near, lsl #2
        add             \a, \a, \mid, lsl #2
        ssub16          \a, \a, \near
        usat16          \a, #13, \a
        and             \a, lr, \a, lsr #5
        .endm

        .macro h_write even, odd, avg, offset
        orr             \even, \even, \odd, lsl #8
        .if \avg
        ldr             \odd, [r0, #\offset]
        mvn             \even, \even
        mvn             \odd, \odd
        uhadd8          \even, \even, \odd
        mvn             \even, \even
        .endif
        str             \even, [r0, #\offset]
        .endm
#endif

        .macro horizontal name, avg
#if defined(__ARM_FEATURE_UNALIGNED) && defined(__ARMEL__)
        .global \name
        .type \name, %function
\name:
        push            {r2-r11, lr}           @ strides at sp+0/+4
        sub             r1, r1, #2
        mov             ip, #1
        orr             ip, ip, ip, lsl #16
        mov             lr, #255
        orr             lr, lr, lr, lsl #16
        mov             r11, #8
1:
        ldr             r3, [r1]
        ldr             r5, [r1, #2]
        ldr             r7, [r1, #4]
        ldr             r8, [r1, #6]
        uxtab16         r2, ip, r3
        uxtab16         r4, ip, r5
        uxtab16         r6, ip, r7
        uxtb16          r3, r3, ror #8
        uxtb16          r5, r5, ror #8
        uxtb16          r7, r7, ror #8
        h_pair          r2,r3,r4,r5,r6,r7,r9,r10
        uxtab16         r10, ip, r8
        uxtb16          r8, r8, ror #8
        h_pair          r3,r4,r5,r6,r7,r10,r5,r4
        ldr             r5, [r1, #8]
        ldr             r9, [r1, #9]          @ last byte read: src[12]
        h_write         r2, r3, \avg, 0

        uxtab16         r4, ip, r5
        uxtb16          r5, r5, ror #8
        uxtab16         r9, ip, r9, ror #8
        h_pair          r6,r7,r10,r8,r4,r5,r2,r3
        h_pair          r7,r10,r8,r4,r5,r9,r8,r10
        h_write         r6, r7, \avg, 4
        ldmia           sp, {r2,r3}
        subs            r11, r11, #1
        add             r0, r0, r2
        add             r1, r1, r3
        bne             1b
        add             sp, sp, #8
        pop             {r4-r11, pc}
        .size \name, .-\name
#else
        h_or_v          \name, 0, \avg
#endif
        .endm

/* Vertical 8x8, integer ARMv6. Never fetch past the eighth source column. */
        .macro vertical name, avg
#if defined(__ARM_FEATURE_UNALIGNED) && defined(__ARMEL__)
        .global \name
        .type \name, %function
\name:
        push {r0-r11, lr}
        mov r10, r3                       @ source stride
        mov r11, r2                       @ destination stride
        sub r1, r1, r10, lsl #1
        str r1, [sp, #4]
        add r2, r0, #8
        str r2, [sp, #8]
        mov ip, #1
        orr ip, ip, ip, lsl #16
        mov lr, #255
        orr lr, lr, lr, lsl #16
1:
        ldmia sp, {r0,r1}
        ldrh r2, [r1], r10
        orr r2, r2, r2, lsl #8
        uxtab16 r2, ip, r2
        ldrh r3, [r1], r10
        orr r3, r3, r3, lsl #8
        uxtb16 r3, r3
        ldrh r4, [r1], r10
        orr r4, r4, r4, lsl #8
        uxtab16 r4, ip, r4
        ldrh r5, [r1], r10
        orr r5, r5, r5, lsl #8
        uxtb16 r5, r5
        ldrh r6, [r1], r10
        orr r6, r6, r6, lsl #8
        uxtab16 r6, ip, r6
        ldrh r7, [r1], r10
        orr r7, r7, r7, lsl #8
        uxtb16 r7, r7
        h_pair r2,r3,r4,r5,r6,r7,r8,r9
        orr r2, r2, r2, lsr #8
        .if \avg
        ldrh r8, [r0]
        mvn r2, r2
        mvn r8, r8
        uhadd8 r2, r2, r8
        mvn r2, r2
        .endif
        strh r2, [r0], r11
        ldrh r2, [r1], r10
        orr r2, r2, r2, lsl #8
        uxtab16 r2, ip, r2
        h_pair r3,r4,r5,r6,r7,r2,r8,r9
        orr r3, r3, r3, lsr #8
        .if \avg
        ldrh r8, [r0]
        mvn r3, r3
        mvn r8, r8
        uhadd8 r3, r3, r8
        mvn r3, r3
        .endif
        strh r3, [r0], r11
        ldrh r3, [r1], r10
        orr r3, r3, r3, lsl #8
        uxtb16 r3, r3
        h_pair r4,r5,r6,r7,r2,r3,r8,r9
        orr r4, r4, r4, lsr #8
        .if \avg
        ldrh r8, [r0]
        mvn r4, r4
        mvn r8, r8
        uhadd8 r4, r4, r8
        mvn r4, r4
        .endif
        strh r4, [r0], r11
        ldrh r4, [r1], r10
        orr r4, r4, r4, lsl #8
        uxtab16 r4, ip, r4
        h_pair r5,r6,r7,r2,r3,r4,r8,r9
        orr r5, r5, r5, lsr #8
        .if \avg
        ldrh r8, [r0]
        mvn r5, r5
        mvn r8, r8
        uhadd8 r5, r5, r8
        mvn r5, r5
        .endif
        strh r5, [r0], r11
        ldrh r5, [r1], r10
        orr r5, r5, r5, lsl #8
        uxtb16 r5, r5
        h_pair r6,r7,r2,r3,r4,r5,r8,r9
        orr r6, r6, r6, lsr #8
        .if \avg
        ldrh r8, [r0]
        mvn r6, r6
        mvn r8, r8
        uhadd8 r6, r6, r8
        mvn r6, r6
        .endif
        strh r6, [r0], r11
        ldrh r6, [r1], r10
        orr r6, r6, r6, lsl #8
        uxtab16 r6, ip, r6
        h_pair r7,r2,r3,r4,r5,r6,r8,r9
        orr r7, r7, r7, lsr #8
        .if \avg
        ldrh r8, [r0]
        mvn r7, r7
        mvn r8, r8
        uhadd8 r7, r7, r8
        mvn r7, r7
        .endif
        strh r7, [r0], r11
        ldrh r7, [r1], r10
        orr r7, r7, r7, lsl #8
        uxtb16 r7, r7
        h_pair r2,r3,r4,r5,r6,r7,r8,r9
        orr r2, r2, r2, lsr #8
        .if \avg
        ldrh r8, [r0]
        mvn r2, r2
        mvn r8, r8
        uhadd8 r2, r2, r8
        mvn r2, r2
        .endif
        strh r2, [r0], r11
        ldrh r2, [r1], r10
        orr r2, r2, r2, lsl #8
        uxtab16 r2, ip, r2
        h_pair r3,r4,r5,r6,r7,r2,r8,r9
        orr r3, r3, r3, lsr #8
        .if \avg
        ldrh r8, [r0]
        mvn r3, r3
        mvn r8, r8
        uhadd8 r3, r3, r8
        mvn r3, r3
        .endif
        strh r3, [r0], r11
        ldmia sp, {r0-r2}
        add r0, r0, #2
        add r1, r1, #2
        stmia sp, {r0,r1}
        cmp r0, r2
        bne 1b
        add sp, sp, #16
        pop {r4-r11, pc}
        .size \name, .-\name
#else
        h_or_v \name, 1, \avg
#endif
        .endm

        horizontal ff_put_h264_qpel8_h_lowpass_armv6, 0
        vertical ff_put_h264_qpel8_v_lowpass_armv6, 0
        horizontal ff_avg_h264_qpel8_h_lowpass_armv6, 1
        vertical ff_avg_h264_qpel8_v_lowpass_armv6, 1

/* tmpStride is in int16_t samples. Keep the full intermediate precision
 * until after the vertical pass, then clip before optional averaging. */
        .macro hv name, average
        .global \name
        .type \name, %function
\name:
#if defined(__ARM_FEATURE_UNALIGNED) && defined(__ARMEL__)
        push            {r0, r1, r3-r11, lr}
        ldr             r6, [sp, #48]        @ tmp stride in halfwords
        ldr             r7, [sp, #52]        @ source stride in bytes
        mov             r4, r1
        lsl             r6, r6, #1
        sub             r5, r2, r7, lsl #1
        sub             r5, r5, #2
        mov             r8, #13
1:
        hv_h4           0
        hv_h4           4
        add             r5, r5, r7
        add             r4, r4, r6
        subs            r8, r8, #1
        bne             1b

        mov             r7, r6
        ldr             r8, [sp]             @ current destination pair
        ldr             r6, [sp, #4]         @ current tmp pair
        ldr             r9, [sp, #8]         @ destination stride
        add             r11, r6, #16
        str             r11, [sp, #8]        @ end of first tmp row's eight samples
        mov             r10, #20
        sub             r10, r10, #0x50000   @ halfword coefficients: {-5, 20}
2:
        add             ip, r8, #2
        add             lr, r6, #4
        str             ip, [sp]
        str             lr, [sp, #4]
        ldr             r0, [r6], r7
        ldr             r1, [r6], r7
        ldr             r2, [r6], r7
        ldr             r3, [r6], r7
        ldr             r4, [r6], r7
        hv_v2           r0, r1, r2, r3, r4, r5, \average
        hv_v2           r1, r2, r3, r4, r5, r0, \average
        hv_v2           r2, r3, r4, r5, r0, r1, \average
        hv_v2           r3, r4, r5, r0, r1, r2, \average
        hv_v2           r4, r5, r0, r1, r2, r3, \average
        hv_v2           r5, r0, r1, r2, r3, r4, \average
        hv_v2           r0, r1, r2, r3, r4, r5, \average
        hv_v2           r1, r2, r3, r4, r5, r0, \average
        ldr             r6, [sp, #4]
        ldr             r8, [sp]
        ldr             ip, [sp, #8]
        cmp             r6, ip
        bne             2b
        add             sp, sp, #12
        pop             {r4-r11, pc}
#else
        push            {r4-r11, r12, lr}
        ldr             r8, [sp, #40]
        ldr             r7, [sp, #44]
        mov             r4, r0
        mov             r5, r3
        mov             r6, r1
        lsl             r8, r8, #1
        sub             r9, r2, r7, lsl #1
        sub             r9, r9, #2
        mov             r11, #13
1:
        mov             lr, #0
2:
        add             r10, r9, lr
        filter          ldrb, r10, #1
        add             r10, r6, lr, lsl #1
        strh            r0, [r10]
        add             lr, lr, #1
        cmp             lr, #8
        bne             2b
        add             r6, r6, r8
        add             r9, r9, r7
        subs            r11, r11, #1
        bne             1b

        sub             r6, r6, r8, lsl #3
        sub             r6, r6, r8, lsl #2
        sub             r6, r6, r8
        mov             r11, #8
3:
        mov             lr, #0
4:
        add             r10, r6, lr, lsl #1
        filter          ldrsh, r10, r8
        add             r0, r0, #512
        usat            r0, #8, r0, asr #10
        .if \average
        ldrb            r1, [r4, lr]
        add             r0, r0, r1
        add             r0, r0, #1
        lsr             r0, r0, #1
        .endif
        strb            r0, [r4, lr]
        add             lr, lr, #1
        cmp             lr, #8
        bne             4b
        add             r4, r4, r5
        add             r6, r6, r8
        subs            r11, r11, #1
        bne             3b
        pop             {r4-r11, r12, pc}
#endif
        .size \name, .-\name
        .endm

        hv ff_put_h264_qpel8_hv_lowpass_armv6, 0
        hv ff_avg_h264_qpel8_hv_lowpass_armv6, 1

        .section .note.GNU-stack,"",%progbits
