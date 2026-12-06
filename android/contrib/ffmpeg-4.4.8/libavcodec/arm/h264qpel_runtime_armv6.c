#include "config.h"
#include "h264_runtime_armv6.h"

#if !defined(__ARM_ARCH_6__) || !defined(__ARM_FEATURE_UNALIGNED) || defined(__ARM_FP)
#error The optional QPEL object requires ARMv6 integer code with unaligned accesses
#endif

#undef HAVE_ARMV6
#define HAVE_ARMV6 1
#define BILICLASSIC_ARMV6_DSP_OBJECT 1
#define ff_h264qpel_init ff_h264qpel_init_runtime_armv6
#include "libavcodec/h264qpel.c"
