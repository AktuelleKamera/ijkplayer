/*
 * H.26L/H.264/AVC/JVT/14496-10/... encoder/decoder
 * Copyright (c) 2003-2010 Michael Niedermayer <michaelni@gmx.at>
 *
 * This file is part of FFmpeg.
 *
 * FFmpeg is free software; you can redistribute it and/or
 * modify it under the terms of the GNU Lesser General Public
 * License as published by the Free Software Foundation; either
 * version 2.1 of the License, or (at your option) any later version.
 *
 * FFmpeg is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
 * Lesser General Public License for more details.
 *
 * You should have received a copy of the GNU Lesser General Public
 * License along with FFmpeg; if not, write to the Free Software
 * Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA 02110-1301 USA
 */

#include "libavutil/attributes.h"
#include "h264qpel.h"
#if defined(BILICLASSIC_R30_ARMV6_DISPATCH) && !defined(BILICLASSIC_ARMV6_DSP_OBJECT)
#include "libavutil/cpu.h"
#include "arm/h264_runtime_armv6.h"
static int h264_armv6_dispatch_enabled(void)
{
    static int enabled = -1;
    if (enabled < 0)
        enabled = (av_get_cpu_flags() & AV_CPU_FLAG_ARMV6) != 0;
    return enabled;
}
#endif

#define pixeltmp int16_t
#define BIT_DEPTH 8
#include "h264qpel_template.c"
#undef BIT_DEPTH

#ifndef BILICLASSIC_ARMV6_DSP_OBJECT
#define BIT_DEPTH 9
#include "h264qpel_template.c"
#undef BIT_DEPTH

#define BIT_DEPTH 10
#include "h264qpel_template.c"
#undef BIT_DEPTH
#undef pixeltmp

#define pixeltmp int32_t
#define BIT_DEPTH 12
#include "h264qpel_template.c"
#undef BIT_DEPTH

#define BIT_DEPTH 14
#include "h264qpel_template.c"
#undef BIT_DEPTH
#endif

#if HAVE_ARMV6 && ARCH_ARM && !HAVE_NEON
#ifdef BILICLASSIC_ARMV6_DSP_OBJECT
/* Byte lanes compute a - floor((a-b)/2), i.e. (a+b+1)/2. */
#define QPEL_RAVG(a, b) "uhsub8 " #b ", " #a ", " #b "\n\t" \
                       "usub8 " #a ", " #a ", " #b "\n\t"
static av_always_inline void q30_mc00_aligned(uint8_t *dst, const uint8_t *src,
                                                ptrdiff_t stride, int avg)
{
    int rows = 16;
    if (avg) {
        __asm__ volatile("1:\n\t"
                         "ldmia %0, {r4-r7}\n\t"
                         "ldmia %1, {r8-r11}\n\t"
                         QPEL_RAVG(r4, r8) QPEL_RAVG(r5, r9)
                         QPEL_RAVG(r6, r10) QPEL_RAVG(r7, r11)
                         "stmia %1, {r4-r7}\n\t"
                         "add %0, %0, %3\n\tadd %1, %1, %3\n\tsubs %2, %2, #1\n\tbne 1b"
                         : "+&r"(src), "+&r"(dst), "+&r"(rows) : "r"(stride)
                         : "r4", "r5", "r6", "r7", "r8", "r9", "r10", "r11", "cc", "memory");
    } else {
        __asm__ volatile("1:\n\t"
                         "ldmia %0, {r4-r7}\n\t"
                         "stmia %1, {r4-r7}\n\t"
                         "add %0, %0, %3\n\tadd %1, %1, %3\n\tsubs %2, %2, #1\n\tbne 1b"
                         : "+&r"(src), "+&r"(dst), "+&r"(rows) : "r"(stride)
                         : "r4", "r5", "r6", "r7", "cc", "memory");
    }
}
#undef QPEL_RAVG
#endif

static void put_h264_qpel16_mc00_armv6(uint8_t *dst, const uint8_t *src,
                                      ptrdiff_t stride)
{
    if (((uintptr_t)dst | (uintptr_t)src | (uintptr_t)stride) & 3) {
        put_h264_qpel16_mc00_8_c(dst, src, stride);
        return;
    }
#ifdef BILICLASSIC_ARMV6_DSP_OBJECT
    q30_mc00_aligned(dst, src, stride, 0);
#else
    for (int y = 0; y < 16; y++) {
        AV_COPY32(dst,      src);
        AV_COPY32(dst + 4,  src + 4);
        AV_COPY32(dst + 8,  src + 8);
        AV_COPY32(dst + 12, src + 12);
        dst += stride;
        src += stride;
    }
#endif
}

static void avg_h264_qpel16_mc00_armv6(uint8_t *dst, const uint8_t *src,
                                      ptrdiff_t stride)
{
    if (((uintptr_t)dst | (uintptr_t)src | (uintptr_t)stride) & 3) {
        avg_h264_qpel16_mc00_8_c(dst, src, stride);
        return;
    }
#ifdef BILICLASSIC_ARMV6_DSP_OBJECT
    q30_mc00_aligned(dst, src, stride, 1);
#else
    for (int y = 0; y < 16; y++) {
        AV_WN32A(dst,      rnd_avg32(AV_RN32A(dst),      AV_RN32A(src)));
        AV_WN32A(dst + 4,  rnd_avg32(AV_RN32A(dst + 4),  AV_RN32A(src + 4)));
        AV_WN32A(dst + 8,  rnd_avg32(AV_RN32A(dst + 8),  AV_RN32A(src + 8)));
        AV_WN32A(dst + 12, rnd_avg32(AV_RN32A(dst + 12), AV_RN32A(src + 12)));
        dst += stride;
        src += stride;
    }
#endif
}
#endif


#if ARCH_ARM && HAVE_ARMV6 && !HAVE_BIGENDIAN && defined(__ARM_FEATURE_UNALIGNED)
static av_always_inline unsigned q30_hclip(const int16_t *t)
{
    unsigned a=AV_RL32(t), b=0x00100010;
    __asm__("sadd16 %0, %0, %1\n\tusat16 %0, #13, %0" : "+r"(a) : "r"(b));
    return (a >> 5) & 0x00ff00ffu;
}

/* Tile a 16x16 into 8x8s just as the existing kernels do. Vertical taps may
 * read the original reference directly; only the two stages with a 2D half
 * pixel need the signed 13x8 workspace. Do both roundings for avg prediction. */
#ifdef BILICLASSIC_ARMV6_DSP_OBJECT
static av_noinline void q30_tile(uint8_t *dst, const uint8_t *src, int stride,
#else
static av_always_inline void q30_tile(uint8_t *dst, const uint8_t *src, int stride,
#endif
                                      int xfrac, int yfrac, int avg)
{
    uint8_t v[64] __attribute__((aligned(8))), h[64] __attribute__((aligned(8)));
    int16_t t[104] __attribute__((aligned(8)));
    const uint8_t *one=v, *two=h;
    int step1=8, step2=8;
    if (!xfrac && yfrac==2) {
        if (avg) ff_avg_h264_qpel8_v_lowpass_armv6(dst,src,stride,stride);
        else ff_put_h264_qpel8_v_lowpass_armv6(dst,src,stride,stride);
        return;
    }
    if (xfrac==2 || yfrac==2) ff_put_h264_qpel8_hv_lowpass_armv6(h,t,src,8,8,stride);
    if (xfrac!=2) {
        ff_put_h264_qpel8_v_lowpass_armv6(v,src+(xfrac==3),8,stride);
        if (yfrac!=2) {
            if (xfrac) ff_put_h264_qpel8_h_lowpass_armv6(h,src+(yfrac==3)*stride,8,stride);
            else { two=src+(yfrac==3)*stride; step2=stride; }
        }
    }
    for (int y=0;y<8;++y) {
        for (int x=0;x<8;x+=4) {
            unsigned a;
            if (xfrac==2) {
                const int16_t *q=t+8*(y+2+(yfrac==3))+x;
                unsigned l=q30_hclip(q), r=q30_hclip(q+2);
                a=(l&255)|((l>>8)&0xff00)|(r<<16)|((r<<8)&0xff000000u);
            } else a=AV_RL32(one+y*step1+x);
            unsigned out=rnd_avg32(a,AV_RL32(two+y*step2+x));
            if (avg) out=rnd_avg32(out,AV_RL32(dst+y*stride+x));
            AV_WL32(dst+y*stride+x,out);
        }
    }
}
static void q30_put_8_21(uint8_t *d,const uint8_t *s,ptrdiff_t stride) {
    q30_tile(d+0*stride+0,s+0*stride+0,stride,2,1,0);
}
static void q30_avg_8_21(uint8_t *d,const uint8_t *s,ptrdiff_t stride) {
    q30_tile(d+0*stride+0,s+0*stride+0,stride,2,1,1);
}
static void q30_put_8_23(uint8_t *d,const uint8_t *s,ptrdiff_t stride) {
    q30_tile(d+0*stride+0,s+0*stride+0,stride,2,3,0);
}
static void q30_avg_8_23(uint8_t *d,const uint8_t *s,ptrdiff_t stride) {
    q30_tile(d+0*stride+0,s+0*stride+0,stride,2,3,1);
}
static void q30_put_16_21(uint8_t *d,const uint8_t *s,ptrdiff_t stride) {
    q30_tile(d+0*stride+0,s+0*stride+0,stride,2,1,0);
    q30_tile(d+0*stride+8,s+0*stride+8,stride,2,1,0);
    q30_tile(d+8*stride+0,s+8*stride+0,stride,2,1,0);
    q30_tile(d+8*stride+8,s+8*stride+8,stride,2,1,0);
}
static void q30_avg_16_21(uint8_t *d,const uint8_t *s,ptrdiff_t stride) {
    q30_tile(d+0*stride+0,s+0*stride+0,stride,2,1,1);
    q30_tile(d+0*stride+8,s+0*stride+8,stride,2,1,1);
    q30_tile(d+8*stride+0,s+8*stride+0,stride,2,1,1);
    q30_tile(d+8*stride+8,s+8*stride+8,stride,2,1,1);
}
static void q30_put_16_23(uint8_t *d,const uint8_t *s,ptrdiff_t stride) {
    q30_tile(d+0*stride+0,s+0*stride+0,stride,2,3,0);
    q30_tile(d+0*stride+8,s+0*stride+8,stride,2,3,0);
    q30_tile(d+8*stride+0,s+8*stride+0,stride,2,3,0);
    q30_tile(d+8*stride+8,s+8*stride+8,stride,2,3,0);
}
static void q30_avg_16_23(uint8_t *d,const uint8_t *s,ptrdiff_t stride) {
    q30_tile(d+0*stride+0,s+0*stride+0,stride,2,3,1);
    q30_tile(d+0*stride+8,s+0*stride+8,stride,2,3,1);
    q30_tile(d+8*stride+0,s+8*stride+0,stride,2,3,1);
    q30_tile(d+8*stride+8,s+8*stride+8,stride,2,3,1);
}
#endif

av_cold void ff_h264qpel_init(H264QpelContext *c, int bit_depth)
{
#undef FUNCC
#define FUNCC(f, depth) f ## _ ## depth ## _c

#define dspfunc2(PFX, IDX, NUM, depth)                                  \
    c->PFX ## _pixels_tab[IDX][ 0] = FUNCC(PFX ## NUM ## _mc00, depth); \
    c->PFX ## _pixels_tab[IDX][ 1] = FUNCC(PFX ## NUM ## _mc10, depth); \
    c->PFX ## _pixels_tab[IDX][ 2] = FUNCC(PFX ## NUM ## _mc20, depth); \
    c->PFX ## _pixels_tab[IDX][ 3] = FUNCC(PFX ## NUM ## _mc30, depth); \
    c->PFX ## _pixels_tab[IDX][ 4] = FUNCC(PFX ## NUM ## _mc01, depth); \
    c->PFX ## _pixels_tab[IDX][ 5] = FUNCC(PFX ## NUM ## _mc11, depth); \
    c->PFX ## _pixels_tab[IDX][ 6] = FUNCC(PFX ## NUM ## _mc21, depth); \
    c->PFX ## _pixels_tab[IDX][ 7] = FUNCC(PFX ## NUM ## _mc31, depth); \
    c->PFX ## _pixels_tab[IDX][ 8] = FUNCC(PFX ## NUM ## _mc02, depth); \
    c->PFX ## _pixels_tab[IDX][ 9] = FUNCC(PFX ## NUM ## _mc12, depth); \
    c->PFX ## _pixels_tab[IDX][10] = FUNCC(PFX ## NUM ## _mc22, depth); \
    c->PFX ## _pixels_tab[IDX][11] = FUNCC(PFX ## NUM ## _mc32, depth); \
    c->PFX ## _pixels_tab[IDX][12] = FUNCC(PFX ## NUM ## _mc03, depth); \
    c->PFX ## _pixels_tab[IDX][13] = FUNCC(PFX ## NUM ## _mc13, depth); \
    c->PFX ## _pixels_tab[IDX][14] = FUNCC(PFX ## NUM ## _mc23, depth); \
    c->PFX ## _pixels_tab[IDX][15] = FUNCC(PFX ## NUM ## _mc33, depth)

#define SET_QPEL(depth)                         \
    dspfunc2(put_h264_qpel, 0, 16, depth);      \
    dspfunc2(put_h264_qpel, 1,  8, depth);      \
    dspfunc2(put_h264_qpel, 2,  4, depth);      \
    dspfunc2(put_h264_qpel, 3,  2, depth);      \
    dspfunc2(avg_h264_qpel, 0, 16, depth);      \
    dspfunc2(avg_h264_qpel, 1,  8, depth);      \
    dspfunc2(avg_h264_qpel, 2,  4, depth)

#if defined(BILICLASSIC_ARMV6_DSP_OBJECT)
    SET_QPEL(8);
#else
#if defined(BILICLASSIC_R30_ARMV6_DISPATCH)
    if (bit_depth == 8 && h264_armv6_dispatch_enabled()) {
        ff_h264qpel_init_runtime_armv6(c, bit_depth);
        return;
    }
#endif
    switch (bit_depth) {
    default:
        SET_QPEL(8);
        break;
    case 9:
        SET_QPEL(9);
        break;
    case 10:
        SET_QPEL(10);
        break;
    case 12:
        SET_QPEL(12);
        break;
    case 14:
        SET_QPEL(14);
        break;
    }

    if (ARCH_AARCH64)
        ff_h264qpel_init_aarch64(c, bit_depth);
    if (ARCH_ARM)
        ff_h264qpel_init_arm(c, bit_depth);
#endif
#if HAVE_ARMV6 && ARCH_ARM && !HAVE_NEON
    if (bit_depth == 8) {
        c->put_h264_qpel_pixels_tab[0][0] = put_h264_qpel16_mc00_armv6;
        c->avg_h264_qpel_pixels_tab[0][0] = avg_h264_qpel16_mc00_armv6;
    }
#endif
#if ARCH_ARM && HAVE_ARMV6 && !HAVE_BIGENDIAN && defined(__ARM_FEATURE_UNALIGNED)
    if (bit_depth==8) {
        c->put_h264_qpel_pixels_tab[1][6]=q30_put_8_21;
        c->avg_h264_qpel_pixels_tab[1][6]=q30_avg_8_21;
        c->put_h264_qpel_pixels_tab[1][14]=q30_put_8_23;
        c->avg_h264_qpel_pixels_tab[1][14]=q30_avg_8_23;
        c->put_h264_qpel_pixels_tab[0][6]=q30_put_16_21;
        c->avg_h264_qpel_pixels_tab[0][6]=q30_avg_16_21;
        c->put_h264_qpel_pixels_tab[0][14]=q30_put_16_23;
        c->avg_h264_qpel_pixels_tab[0][14]=q30_avg_16_23;
    }
#endif
#ifndef BILICLASSIC_ARMV6_DSP_OBJECT
    if (ARCH_PPC)
        ff_h264qpel_init_ppc(c, bit_depth);
    if (ARCH_X86)
        ff_h264qpel_init_x86(c, bit_depth);
    if (ARCH_MIPS)
        ff_h264qpel_init_mips(c, bit_depth);
#endif
}
