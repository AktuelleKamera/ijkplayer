include Makefile

# Configure probes VFP for runtime-dispatched .S objects only. Keep every C
# object soft-float (including AAC/LATM, which may run during format probing).
override CFLAGS := $(filter-out -mfpu=vfp -mfloat-abi=softfp,$(CFLAGS)) -mfloat-abi=soft -msoft-float

libavcodec/aacsbr_fixed.o: CFLAGS += -DBILICLASSIC_ARMV6_AAC
libavcodec/aacdec_fixed.o libavcodec/aacsbr_fixed.o libavcodec/aacps_fixed.o \
libavcodec/aacpsdsp_fixed.o libavcodec/sbrdsp_fixed.o libavcodec/fft_fixed_32.o \
libavcodec/mdct_fixed_32.o libavutil/fixed_dsp.o: CFLAGS += -O3

libavcodec/h264qpel.o libavcodec/h264_cabac.o libavcodec/h264_slice.o \
libavcodec/h264_mb.o libavcodec/h264chroma.o: CFLAGS += -O2

libavformat/dashdec.o libavformat/mov.o: CFLAGS += -O2

libavcodec/h264idct.o libavcodec/h264pred.o libavcodec/h264_direct.o: CCFLAGS += -O2
libavcodec/h264chroma.o: CCFLAGS += -O3

ifeq ($(IJK_PACKED_IDCT),1)
libavcodec/h264idct.o libavcodec/arm/h264dsp_init_arm.o: CCFLAGS += -DBILICLASSIC_ARMV6_PACKED_IDCT=1
endif
