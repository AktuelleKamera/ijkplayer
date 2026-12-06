LOCAL_PATH := $(call my-dir)
include $(CLEAR_VARS)

LOCAL_MODULE := libyuv_static
LOCAL_CPP_EXTENSION := .cc
LOCAL_CPPFLAGS := -std=gnu++11 -Os -ffunction-sections -fdata-sections -fvisibility=hidden
LOCAL_C_INCLUDES := $(LOCAL_PATH)/include
LOCAL_EXPORT_C_INCLUDES := $(LOCAL_PATH)/include

# IJK uses the ARGB conversion unit and its row helpers. The scalar helper
# units below also cover dependencies from other conversions in that unit.
LOCAL_SRC_FILES := source/convert_argb.cc source/convert_from_argb.cc \
    source/cpu_id.cc source/planar_functions.cc source/video_common.cc \
    source/rotate_argb.cc source/rotate_any.cc source/rotate_common.cc \
    source/row_any.cc source/row_common.cc source/scale_any.cc \
    source/scale_argb.cc source/scale_common.cc

ifeq ($(TARGET_ARCH_ABI),armeabi-v7a)
    LOCAL_CPPFLAGS += -DLIBYUV_NEON=1
    LOCAL_SRC_FILES += source/rotate_neon.cc.neon source/row_neon.cc.neon source/scale_neon.cc.neon
else ifeq ($(TARGET_ARCH_ABI),arm64-v8a)
    LOCAL_CPPFLAGS += -DLIBYUV_DISABLE_SVE -DLIBYUV_DISABLE_SME -DLIBYUV_DISABLE_NEON_DOTPROD -DLIBYUV_DISABLE_NEON_I8MM
    LOCAL_SRC_FILES += source/rotate_neon64.cc source/row_neon64.cc source/scale_neon64.cc
else
    LOCAL_CPPFLAGS += -DLIBYUV_DISABLE_ASM -DLIBYUV_DISABLE_NEON
endif

include $(BUILD_STATIC_LIBRARY)
