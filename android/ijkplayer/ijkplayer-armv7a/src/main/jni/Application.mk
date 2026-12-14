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

APP_OPTIM := release
APP_PLATFORM := android-9
APP_ABI := armeabi-v7a
APP_PIE := false

ifeq ($(IJK_NDK_R30),1)
APP_PLATFORM := android-21
APP_STL := c++_static
APP_CFLAGS := -Oz -Wall -pipe \
    -ffast-math \
    -fstrict-aliasing -Werror=strict-aliasing \
    -Wno-psabi -Wa,--noexecstack \
    -DANDROID -DNDEBUG
APP_LDFLAGS += -Wl,-z,max-page-size=16384
ifeq ($(IJK_NDK_R30_API8),1)
ifeq ($(IJK_NDK_R30_API9),1)
$(error Choose only one of IJK_NDK_R30_API8 or IJK_NDK_R30_API9)
endif
ifndef ANDROID_NDK_LEGACY_SYSROOT
$(error IJK_NDK_R30_API8 requires ANDROID_NDK_LEGACY_SYSROOT pointing at the r10e NDK root)
endif
# ndk-build's R30 metadata requires API 21; retarget actual compilation and
# linking to the legacy API 8 sysroot below.
APP_PLATFORM := android-21
IJK_API8_SYSROOT := $(ANDROID_NDK_LEGACY_SYSROOT)/platforms/android-8/arch-arm
APP_CFLAGS += --target=armv7a-linux-androideabi8 --sysroot=$(IJK_API8_SYSROOT) -I$(IJK_API8_SYSROOT)/usr/include -march=armv7-a -mfloat-abi=softfp
APP_CPPFLAGS += --target=armv7a-linux-androideabi8 --sysroot=$(IJK_API8_SYSROOT) -I$(IJK_API8_SYSROOT)/usr/include -march=armv7-a -mfloat-abi=softfp
APP_LDFLAGS += --target=armv7a-linux-androideabi8 --sysroot=$(IJK_API8_SYSROOT)
else
ifndef ANDROID_NDK_LEGACY_SYSROOT
$(error R30 armeabi-v7a API 9 requires ANDROID_NDK_LEGACY_SYSROOT pointing at the r10e NDK root)
endif
# API 9 is the standard ARMv7 target; use API 8 only for BiliClassic legacy builds.
APP_PLATFORM := android-21
IJK_API9_SYSROOT := $(ANDROID_NDK_LEGACY_SYSROOT)/platforms/android-9/arch-arm
APP_CFLAGS += --target=armv7a-linux-androideabi9 --sysroot=$(IJK_API9_SYSROOT) -I$(IJK_API9_SYSROOT)/usr/include -march=armv7-a -mfloat-abi=softfp
APP_CPPFLAGS += --target=armv7a-linux-androideabi9 --sysroot=$(IJK_API9_SYSROOT) -I$(IJK_API9_SYSROOT)/usr/include -march=armv7-a -mfloat-abi=softfp
APP_LDFLAGS += --target=armv7a-linux-androideabi9 --sysroot=$(IJK_API9_SYSROOT)
endif
else
NDK_TOOLCHAIN_VERSION := 4.9
APP_STL := stlport_static
APP_CFLAGS := -O3 -Wall -pipe \
    -ffast-math \
    -fstrict-aliasing -Werror=strict-aliasing \
    -Wno-psabi -Wa,--noexecstack \
    -DANDROID -DNDEBUG
endif
