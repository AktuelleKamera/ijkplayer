APP_OPTIM := release
APP_ABI := armeabi-v7a
APP_PLATFORM := android-9
APP_STL := c++_static
APP_CFLAGS := -Os -DANDROID -DNDEBUG -ffunction-sections -fdata-sections -Wno-deprecated-declarations
APP_LDFLAGS := -Wl,-z,max-page-size=16384 -Wl,--gc-sections -Wl,--hash-style=both
ifeq ($(RB_ES3),1)
APP_CFLAGS += -DREBILI_ES3
endif
ifeq ($(RB_VULKAN),1)
APP_CFLAGS += -DREBILI_PROBE_VULKAN
endif
ifneq ($(RB_SYSROOT),)
RB_FLAGS := --target=$(RB_TRIPLE)9 --sysroot=$(RB_SYSROOT)
APP_CFLAGS += $(RB_FLAGS)
APP_CPPFLAGS += $(RB_FLAGS)
RB_HEADERS := $(ANDROID_NDK_R30)/toolchains/llvm/prebuilt/linux-x86_64/sysroot/usr/include
RB_HEADER_ABI := $(if $(filter x86,$(APP_ABI)),i686-linux-android,arm-linux-androideabi)
APP_CFLAGS += -isystem $(RB_HEADERS) -isystem $(RB_HEADERS)/$(RB_HEADER_ABI)
APP_CPPFLAGS += -isystem $(RB_HEADERS)/c++/v1
APP_LDFLAGS += $(RB_FLAGS)
endif
