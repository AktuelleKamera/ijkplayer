/*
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

#include "config.h"
#include "libavutil/attributes.h"
#include "libavutil/intreadwrite.h"
#include "h264chroma.h"
#if defined(BILICLASSIC_R30_ARMV6_DISPATCH) && !defined(BILICLASSIC_ARMV6_DSP_OBJECT)
#include "libavutil/cpu.h"
#include "arm/h264_runtime_armv6.h"
static int h264chroma_armv6_dispatch_enabled(void)
{
    static int enabled = -1;
    if (enabled < 0)
        enabled = (av_get_cpu_flags() & AV_CPU_FLAG_ARMV6) != 0;
    return enabled;
}
#endif

#define BIT_DEPTH 8
#include "h264chroma_template.c"
#undef BIT_DEPTH

#ifndef BILICLASSIC_ARMV6_DSP_OBJECT
#define BIT_DEPTH 16
#include "h264chroma_template.c"
#undef BIT_DEPTH
#endif

#if ARCH_ARM && HAVE_INLINE_ASM && HAVE_FAST_UNALIGNED && !HAVE_BIGENDIAN && \
    defined(__ARM_ARCH_6__) && defined(__ARM_FEATURE_UNALIGNED) && !defined(__thumb__)
#define CHROMA_ARMV6_PACKED 1

/* Two independent products fit in 16-bit lanes since the weights sum to 64. */
static av_always_inline unsigned chroma_filter_pair(unsigned a, unsigned b,
                                                     unsigned c, unsigned d,
                                                     unsigned wa, unsigned wb,
                                                     unsigned wc, unsigned wd)
{
    const unsigned mask = 0x00ff00ff;

    return ((((a & mask) * wa + (b & mask) * wb +
              (c & mask) * wc + (d & mask) * wd + 0x00200020) >> 6) & mask);
}

static av_always_inline unsigned chroma_avg4(unsigned a, unsigned b)
{
    unsigned result;

    /* Complement both inputs to turn the halving add into a rounded average. */
    __asm__("uhadd8 %0, %1, %2" : "=r"(result) : "r"(~a), "r"(~b));
    return ~result;
}

static av_always_inline unsigned chroma_read(const uint8_t *src, int width)
{
    return width == 2 ? AV_RL16(src) : AV_RL32(src);
}

static av_always_inline void chroma_mc_armv6(uint8_t *dst, const uint8_t *src,
                                           ptrdiff_t stride, int h, int x, int y,
                                           int width, int avg, int taps)
{
    const unsigned a = (8 - x) * (8 - y);
    const unsigned b = x * (8 - y);
    const unsigned c = (8 - x) * y;
    const unsigned d = x * y;
    const ptrdiff_t step = x ? 1 : stride;
    int offset;

    for (; h > 0; --h, dst += stride, src += stride) {
        for (offset = 0; offset < width; offset += 4) {
            unsigned top = chroma_read(src + offset, width);
            unsigned pixels = top;

            if (taps > 1) {
                unsigned other = chroma_read(src + offset + step, width);
                unsigned bottom = taps == 4 ? chroma_read(src + offset + stride, width) : 0;
                unsigned diagonal = taps == 4 ? chroma_read(src + offset + stride + 1, width) : 0;
                unsigned weight = taps == 4 ? b : b + c;
                unsigned even = chroma_filter_pair(top, other, bottom, diagonal, a, weight, c, d);
                unsigned odd  = chroma_filter_pair(top >> 8, other >> 8,
                                                   bottom >> 8, diagonal >> 8, a, weight, c, d);
                pixels = even | (odd << 8);
            }
            if (avg)
                pixels = chroma_avg4(pixels, chroma_read(dst + offset, width));
            if (width == 2)
                AV_WL16(dst + offset, pixels);
            else
                AV_WL32(dst + offset, pixels);
        }
    }
}

#define CHROMA_ARMV6(width, op, avg)                                         \
static void op ## _h264_chroma_mc ## width ## _armv6(                        \
    uint8_t *dst, uint8_t *src, ptrdiff_t stride, int h, int x, int y)        \
{                                                                          \
    if (x && y)                                                            \
        chroma_mc_armv6(dst, src, stride, h, x, y, width, avg, 4);            \
    else if (x || y)                                                       \
        chroma_mc_armv6(dst, src, stride, h, x, y, width, avg, 2);            \
    else                                                                   \
        chroma_mc_armv6(dst, src, stride, h, 0, 0, width, avg, 1);            \
}

CHROMA_ARMV6(2, put, 0)
CHROMA_ARMV6(4, put, 0)
CHROMA_ARMV6(8, put, 0)
CHROMA_ARMV6(2, avg, 1)
CHROMA_ARMV6(4, avg, 1)
CHROMA_ARMV6(8, avg, 1)
#endif

#define SET_CHROMA(depth)                                                   \
    c->put_h264_chroma_pixels_tab[0] = put_h264_chroma_mc8_ ## depth ## _c; \
    c->put_h264_chroma_pixels_tab[1] = put_h264_chroma_mc4_ ## depth ## _c; \
    c->put_h264_chroma_pixels_tab[2] = put_h264_chroma_mc2_ ## depth ## _c; \
    c->put_h264_chroma_pixels_tab[3] = put_h264_chroma_mc1_ ## depth ## _c; \
    c->avg_h264_chroma_pixels_tab[0] = avg_h264_chroma_mc8_ ## depth ## _c; \
    c->avg_h264_chroma_pixels_tab[1] = avg_h264_chroma_mc4_ ## depth ## _c; \
    c->avg_h264_chroma_pixels_tab[2] = avg_h264_chroma_mc2_ ## depth ## _c; \
    c->avg_h264_chroma_pixels_tab[3] = avg_h264_chroma_mc1_ ## depth ## _c; \

av_cold void ff_h264chroma_init(H264ChromaContext *c, int bit_depth)
{
#if defined(BILICLASSIC_R30_ARMV6_DISPATCH) && !defined(BILICLASSIC_ARMV6_DSP_OBJECT)
    if (bit_depth == 8 && h264chroma_armv6_dispatch_enabled()) {
        ff_h264chroma_init_runtime_armv6(c, bit_depth);
        return;
    }
#endif
#ifndef BILICLASSIC_ARMV6_DSP_OBJECT
    if (bit_depth > 8 && bit_depth <= 16) {
        SET_CHROMA(16);
    } else {
        SET_CHROMA(8);
#else
    {
        SET_CHROMA(8);
#endif
#ifdef CHROMA_ARMV6_PACKED
        c->put_h264_chroma_pixels_tab[0] = put_h264_chroma_mc8_armv6;
        c->put_h264_chroma_pixels_tab[1] = put_h264_chroma_mc4_armv6;
        c->put_h264_chroma_pixels_tab[2] = put_h264_chroma_mc2_armv6;
        c->avg_h264_chroma_pixels_tab[0] = avg_h264_chroma_mc8_armv6;
        c->avg_h264_chroma_pixels_tab[1] = avg_h264_chroma_mc4_armv6;
        c->avg_h264_chroma_pixels_tab[2] = avg_h264_chroma_mc2_armv6;
#endif
    }

#ifndef BILICLASSIC_ARMV6_DSP_OBJECT
    if (ARCH_AARCH64)
        ff_h264chroma_init_aarch64(c, bit_depth);
    if (ARCH_ARM)
        ff_h264chroma_init_arm(c, bit_depth);
    if (ARCH_PPC)
        ff_h264chroma_init_ppc(c, bit_depth);
    if (ARCH_X86)
        ff_h264chroma_init_x86(c, bit_depth);
    if (ARCH_MIPS)
        ff_h264chroma_init_mips(c, bit_depth);
#endif
}
