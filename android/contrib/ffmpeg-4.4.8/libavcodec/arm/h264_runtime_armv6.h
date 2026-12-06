/* Optional integer DSP tier in the R30/API3 armeabi build. */
#ifndef AVCODEC_ARM_H264_RUNTIME_ARMV6_H
#define AVCODEC_ARM_H264_RUNTIME_ARMV6_H

#include "libavcodec/h264qpel.h"
#include "libavcodec/h264chroma.h"

void ff_h264qpel_init_runtime_armv6(H264QpelContext *c, int bit_depth);
void ff_h264chroma_init_runtime_armv6(H264ChromaContext *c, int bit_depth);

#endif
