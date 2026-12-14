# Copyright (c) 2013 Bilibili
# copyright (c) 2013 Zhang Rui <bbcallen@gmail.com>
#
# This file is part of ijkPlayer.
#
# ijkPlayer is free software; you can redistribute it and/or
# modify it under the terms of the GNU Lesser General Public
# License as published by the Free Software Foundation; either
# version 2.1 of the License, or (at your option) any later version.
#
# ijkPlayer is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
# Lesser General Public License for more details.
#
# You should have received a copy of the GNU Lesser General Public
# License along with ijkPlayer; if not, write to the Free Software
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA 02110-1301 USA

LOCAL_PATH := $(call my-dir)

MY_APP_JNI_ROOT := $(realpath $(LOCAL_PATH))
MY_APP_PRJ_ROOT := $(realpath $(MY_APP_JNI_ROOT)/..)
MY_APP_ANDROID_ROOT ?= $(realpath $(MY_APP_PRJ_ROOT)/../../../..)

ifeq ($(TARGET_ARCH_ABI),armeabi-v7a)
ifeq ($(IJK_NDK_R30),1)
ifeq ($(IJK_NDK_R30_API8),1)
ifeq ($(IJK_NDK_R30_TRIM_FILTER_BSF),1)
MY_APP_FFMPEG_OUTPUT_PATH := $(LOCAL_PATH)/../../../../../contrib/build/ffmpeg-r30-armv7a-api8-trimfb/output
else
MY_APP_FFMPEG_OUTPUT_PATH := $(LOCAL_PATH)/../../../../../contrib/build/ffmpeg-r30-armv7a-api8/output
endif
else ifeq ($(IJK_NDK_R30_API9),1)
ifeq ($(IJK_NDK_R30_TRIM_FILTER_BSF),1)
MY_APP_FFMPEG_OUTPUT_PATH := $(LOCAL_PATH)/../../../../../contrib/build/ffmpeg-r30-armv7a-api9-trimfb/output
else
MY_APP_FFMPEG_OUTPUT_PATH := $(LOCAL_PATH)/../../../../../contrib/build/ffmpeg-r30-armv7a-api9/output
endif
else
ifeq ($(IJK_NDK_R30_TRIM_FILTER_BSF),1)
MY_APP_FFMPEG_OUTPUT_PATH := $(LOCAL_PATH)/../../../../../contrib/build/ffmpeg-r30-armv7a-api9-trimfb/output
else
MY_APP_FFMPEG_OUTPUT_PATH := $(LOCAL_PATH)/../../../../../contrib/build/ffmpeg-r30-armv7a-api9/output
endif
endif
else
MY_APP_FFMPEG_OUTPUT_PATH := $(LOCAL_PATH)/../../../../../contrib/build/ffmpeg-armv7a/output
endif
MY_APP_FFMPEG_INCLUDE_PATH := $(MY_APP_FFMPEG_OUTPUT_PATH)/include
endif
ifeq ($(TARGET_ARCH_ABI),armeabi)
MY_APP_FFMPEG_OUTPUT_PATH := $(LOCAL_PATH)/../../../../../contrib/build/ffmpeg-armv5/output
MY_APP_FFMPEG_INCLUDE_PATH := $(MY_APP_FFMPEG_OUTPUT_PATH)/include
endif
ifeq ($(TARGET_ARCH_ABI),arm64-v8a)
MY_APP_FFMPEG_OUTPUT_PATH := $(LOCAL_PATH)/../../../../../contrib/build/ffmpeg-arm64/output
MY_APP_FFMPEG_INCLUDE_PATH := $(MY_APP_FFMPEG_OUTPUT_PATH)/include
endif
ifeq ($(TARGET_ARCH_ABI),x86)
MY_APP_FFMPEG_OUTPUT_PATH := $(realpath $(MY_APP_ANDROID_ROOT)/contrib/build/ffmpeg-x86/output)
MY_APP_FFMPEG_INCLUDE_PATH := $(realpath $(MY_APP_FFMPEG_OUTPUT_PATH)/include)
endif
ifeq ($(TARGET_ARCH_ABI),x86_64)
MY_APP_FFMPEG_OUTPUT_PATH := $(realpath $(MY_APP_ANDROID_ROOT)/contrib/build/ffmpeg-x86_64/output)
MY_APP_FFMPEG_INCLUDE_PATH := $(realpath $(MY_APP_FFMPEG_OUTPUT_PATH)/include)
endif
ifeq ($(TARGET_ARCH_ABI),mips)
MY_APP_FFMPEG_OUTPUT_PATH := $(LOCAL_PATH)/../../../../../contrib/build/ffmpeg-mips/output
MY_APP_FFMPEG_INCLUDE_PATH := $(MY_APP_FFMPEG_OUTPUT_PATH)/include
endif
ifeq ($(TARGET_ARCH_ABI),mips64)
MY_APP_FFMPEG_OUTPUT_PATH := $(LOCAL_PATH)/../../../../../contrib/build/ffmpeg-mips64/output
MY_APP_FFMPEG_INCLUDE_PATH := $(MY_APP_FFMPEG_OUTPUT_PATH)/include
endif

include $(call all-subdir-makefiles)
