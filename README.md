# ijkplayer

 Platform | Build Status
 -------- | ------------
 Android | [![Build Status](https://travis-ci.org/Bilibili/ci-ijk-ffmpeg-android.svg?branch=master)](https://travis-ci.org/Bilibili/ci-ijk-ffmpeg-android)
 iOS | [![Build Status](https://travis-ci.org/Bilibili/ci-ijk-ffmpeg-ios.svg?branch=master)](https://travis-ci.org/Bilibili/ci-ijk-ffmpeg-ios)

Video player based on [ffplay](http://ffmpeg.org)

### BiliClassic fork
- used by BiliClassic, targets Android 1.5+ (API 3+) (With JNI modifications, it is now compatible with Android 1.0)
- FFmpeg 4.4.8 (vendored in `android/contrib/ffmpeg-4.4.8`)
- SoundTouch 2.3.3 and libyuv 1986 (vendored under `ijkmedia`)
- added: IJK/lavf integration, DASH + XML-lite, HLS/concat/MOV fixes, ARMv6 H.264/AAC optimizations, runtime VFP, dynamic OpenSL ES/EGL, Android 2.x compatibility
- ABI: armeabi (API 3), armeabi-v7a (API 9; BiliClassic API 8 profile), arm64-v8a, x86, x86_64, mips, mips64, riscv64
- riscv64: Android 15+ (API 35), NDK r27d, generic C FFmpeg (no asm)
- VP9 codec/parser and VP9 bitstream filters are disabled; MOV/MP4 muxing remains
- iOS: legacy target, still pinned to FFmpeg 4.0 and not updated by this fork

### Download

- Android:
 - Gradle
```
# required
allprojects {
    repositories {
        jcenter()
    }
}

dependencies {
    # required, enough for most devices.
    compile 'tv.danmaku.ijk.media:ijkplayer-java:0.8.8'
    compile 'tv.danmaku.ijk.media:ijkplayer-armv7a:0.8.8'

    # Other ABIs: optional
    compile 'tv.danmaku.ijk.media:ijkplayer-armv5:0.8.8'
    compile 'tv.danmaku.ijk.media:ijkplayer-arm64:0.8.8'
    compile 'tv.danmaku.ijk.media:ijkplayer-x86:0.8.8'
    compile 'tv.danmaku.ijk.media:ijkplayer-x86_64:0.8.8'

    # ExoPlayer as IMediaPlayer: optional, experimental
    compile 'tv.danmaku.ijk.media:ijkplayer-exo:0.8.8'
}
```
- iOS
 - in coming...

### My Build Environment
- Common
 - Windows 7
- Android
 - [NDK r30](http://developer.android.com/tools/sdk/ndk/index.html)
 - Android Studio 2.3.2
 - Gradle 3.3
- iOS
 - Xcode 7.3 (7D175)
- [HomeBrew](http://brew.sh)
 - ruby -e "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/master/install)"
 - brew install git
- BiliClassic fork
 - Windows 7 x64
 - Git for Windows (bash)
  - NDK r30 Clang and r10e API 3 headers/stubs for the default armeabi FFmpeg build; r10e for legacy JNI and other legacy ABIs, r27d for riscv64

### Latest Changes
- [NEWS.md](NEWS.md)

### Features
- Common
 - remove rarely used ffmpeg components to reduce binary size [config/module-lite.sh](config/module-lite.sh)
 - workaround for some buggy online video.
- Android
 - platform: API 3+ (legacy builds), API 35 for riscv64
 - cpu: ARMv5, ARMv6 (VFP/noVFP), ARMv7a, ARM64v8a, x86, x86_64, MIPS, riscv64
 - api: [MediaPlayer-like](android/ijkplayer/ijkplayer-java/src/main/java/tv/danmaku/ijk/media/player/IMediaPlayer.java)
 - video-output: NativeWindow, OpenGL ES 2.0
 - audio-output: AudioTrack, OpenSL ES
 - hw-decoder: MediaCodec (API 16+, Android 4.1+)
 - alternative-backend: android.media.MediaPlayer, ExoPlayer
- iOS
 - platform: iOS 7.0~10.2.x
 - cpu: armv7, arm64, i386, x86_64, (armv7s is obselete)
 - api: [MediaPlayer.framework-like](ios/IJKMediaPlayer/IJKMediaPlayer/IJKMediaPlayback.h)
 - video-output: OpenGL ES 2.0
 - audio-output: AudioQueue, AudioUnit
 - hw-decoder: VideoToolbox (iOS 8+)
 - alternative-backend: AVFoundation.Framework.AVPlayer, MediaPlayer.Framework.MPMoviePlayerControlelr (obselete since iOS 8)

### NOT-ON-PLAN
- obsolete platforms (iOS: pre-6.0)
- native subtitle render
- avfilter support

### Before Build
```
# install homebrew, git, yasm
ruby -e "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/master/install)"
brew install git
brew install yasm

# add these lines to your ~/.bash_profile or ~/.profile
# export ANDROID_SDK=<your sdk path>
# export ANDROID_NDK=<your ndk path>

# on Cygwin (unmaintained)
# install git, make, yasm
```

The Android FFmpeg build uses `config/module-lite.sh`. The module selection
below applies to the legacy iOS build.

- If you prefer more codec/format
```
cd config
rm module.sh
ln -s module-default.sh module.sh
```

- If you prefer less codec/format for smaller binary size (include hevc function)
```
cd config
rm module.sh
ln -s module-lite-hevc.sh module.sh
```

- If you prefer less codec/format for smaller binary size (by default)
```
cd config
rm module.sh
ln -s module-lite.sh module.sh
```

- For Ubuntu/Debian users.
```
# choose [No] to use bash
sudo dpkg-reconfigure dash
```

- If you'd like to share your config, pull request is welcome.

### Build Android
From the repository root (use Bash or MSYS2):

```bash
export ANDROID_NDK=/path/to/ndk-r10e
export ANDROID_NDK_R30=/path/to/ndk-r30

# Default: armeabi / API 3, ARMv5TE with runtime ARMv6 and VFP fast paths.
bash android/contrib/compile-ffmpeg.sh
bash android/compile-ijk.sh armv5
```

`compile-ffmpeg.sh check` lists the default toolchain and output path for each
ABI. `--print-output armv5` returns the selected output directory for scripts.
`clean armv5` clears only the selected build; use `clean all` for the default ABI
set. Existing GCC builds, R30 builds, and R30 experimental variants keep
separate output directories under `android/contrib/build`.

```bash
# GCC comparison (or build the legacy Android 1.5 monolithic JNI package).
export IJK_FFMPEG_TOOLCHAIN=legacy
bash android/contrib/compile-ffmpeg.sh armv5
bash android/compile-ijk.sh armv5
# The monolithic script selects GCC itself; it has a separate static link flow.
bash android/compile-api3.sh
unset IJK_FFMPEG_TOOLCHAIN
```

Other ABIs retain their previous defaults. Use `--legacy` or `--clang` for a
one-off FFmpeg build, or set `IJK_FFMPEG_TOOLCHAIN` for both build scripts.
R30 armv7a targets API 8 using the r10e sysroot. Legacy riscv64 needs
`ANDROID_NDK_RISCV`; R30 riscv64 needs `ANDROID_NDK_RISCV_SYSROOT` pointing to
an API 35+ sysroot. The mixed Clang armeabi SO has been tested on ChaCha;
Dream hardware validation is still pending.

```text
# Android Studio:
#     Open an existing Android Studio project
#     Select android/ijkplayer/ and import
#
#     define ext block in your root build.gradle
#     ext {
#       compileSdkVersion = 23       // depending on your sdk version
#       buildToolsVersion = "23.0.0" // depending on your build tools version
#
#       targetSdkVersion = 23        // depending on your sdk version
#     }
#
# If you want to enable debugging ijkplayer(native modules) on Android Studio 2.2+: (experimental)
#     sh android/patch-debugging-with-lldb.sh armv7a
#     Install Android Studio 2.2(+)
#     Preference -> Android SDK -> SDK Tools
#     Select (LLDB, NDK, Android SDK Build-tools,Cmake) and install
#     Open an existing Android Studio project
#     Select android/ijkplayer
#     Sync Project with Gradle Files
#     Run -> Edit Configurations -> Debugger -> Symbol Directories
#     Add "ijkplayer-armv7a/.externalNativeBuild/ndkBuild/release/obj/local/armeabi-v7a" to Symbol Directories
#     Run -> Debug 'ijkplayer-example'
#     if you want to reverse patches:
#     sh patch-debugging-with-lldb.sh reverse armv7a
#
# Eclipse: (obselete)
#     File -> New -> Project -> Android Project from Existing Code
#     Select android/ and import all project
#     Import appcompat-v7
#     Import preference-v7
#
# Gradle
#     cd ijkplayer
#     gradle

```

- riscv64 (Android 15+): NDK r27d, FFmpeg 4.4.8 with `--arch=c --disable-asm --disable-inline-asm`, module `android/ijkplayer/ijkplayer-riscv64`.

### Native WolfSSL TLS (optional)

The Android FFmpeg build can use the vendored WolfSSL source as its native TLS
backend. When enabled, FFmpeg's `tls://` and `https://` protocols use WolfSSL
statically linked into `libijkffmpeg.so`; applications do not need the
BiliClassic Java/JNI WolfSSL wrapper or a separate `libssl.so`.

Set `IJK_WOLFSSL_ROOT` to a WolfSSL source checkout before building FFmpeg. For
example, with NDK r30 and the legacy sysroot bundle used for old Android ABIs:

```bash
export ANDROID_NDK=/path/to/ndk-r30
export ANDROID_NDK_LEGACY_SYSROOT=/path/to/r10e
export IJK_WOLFSSL_ROOT=/path/to/wolfssl

# ARMv5 / API 3
export IJK_NDK_R30_API3_ARMEABI=1
bash android/contrib/compile-ffmpeg.sh --clang armv5

# ARMv7a / API 8
export IJK_NDK_R30_API8=1
bash android/contrib/compile-ffmpeg.sh --clang armv7a
```

Unset `IJK_WOLFSSL_ROOT` to build without WolfSSL. The minimal profile supports
TLS 1.2/1.3, ECC/Curve25519, RSA certificate verification, AES-GCM, and
ChaCha20-Poly1305. If `tls_verify=1` is requested, the bundled Mozilla-derived
GlobalSign roots are used; a supplied `ca_file` overrides them. Verification
checks the certificate chain and requested hostname or IP. The curated roots
cover currently observed Bilibili API/CDN chains; refresh
`android/contrib/certs/bilibili-api-roots.pem` as CA issuers rotate.

The isolated API 3 armeabi and API 8/API 9 armeabi-v7a builds complete with
`CONFIG_WOLFSSL=1`, `CONFIG_TLS_PROTOCOL=1`, `CONFIG_HTTPS_PROTOCOL=1`, and
`CONFIG_OPENSSL=0`; the final FFmpeg libraries include the bundled roots and
have no OpenSSL or WolfSSL shared-library dependency. **On-device HTTPS
handshake verification is still pending**:
the available Android 1.0 emulator's system linker cannot run the standalone
test executable, and the Android 2.2 handset is not currently connected. The
test sources and detailed notes are in `android/contrib/wolfssl-ffmpeg.md`.

### Build iOS
```
git clone https://github.com/Bilibili/ijkplayer.git ijkplayer-ios
cd ijkplayer-ios
git checkout -B latest k0.8.8

./init-ios.sh

cd ios
./compile-ffmpeg.sh clean
./compile-ffmpeg.sh all

# Demo
#     open ios/IJKMediaDemo/IJKMediaDemo.xcodeproj with Xcode
# 
# Import into Your own Application
#     Select your project in Xcode.
#     File -> Add Files to ... -> Select ios/IJKMediaPlayer/IJKMediaPlayer.xcodeproj
#     Select your Application's target.
#     Build Phases -> Target Dependencies -> Select IJKMediaFramework
#     Build Phases -> Link Binary with Libraries -> Add:
#         IJKMediaFramework.framework
#
#         AudioToolbox.framework
#         AVFoundation.framework
#         CoreGraphics.framework
#         CoreMedia.framework
#         CoreVideo.framework
#         libbz2.tbd
#         libz.tbd
#         MediaPlayer.framework
#         MobileCoreServices.framework
#         OpenGLES.framework
#         QuartzCore.framework
#         UIKit.framework
#         VideoToolbox.framework
#
#         ... (Maybe something else, if you get any link error)
# 
```


### Support (支持) ###
- Please do not send e-mail to me. Public technical discussion on github is preferred.
- 请尽量在github上公开讨论[技术问题](https://github.com/bilibili/ijkplayer/issues)，不要以邮件方式私下询问，恕不一一回复。


### License

```
Copyright (c) 2017 Bilibili
Licensed under LGPLv2.1 or later
```

ijkplayer required features are based on or derives from projects below:
- LGPL
  - [FFmpeg](http://git.videolan.org/?p=ffmpeg.git)
  - [libVLC](http://git.videolan.org/?p=vlc.git)
  - [kxmovie](https://github.com/kolyvan/kxmovie)
  - [soundtouch](http://www.surina.net/soundtouch/sourcecode.html)
- zlib license
  - [SDL](http://www.libsdl.org)
- BSD-style license
  - [libyuv](https://code.google.com/p/libyuv/)
- ISC license
  - [libyuv/source/x86inc.asm](https://code.google.com/p/libyuv/source/browse/trunk/source/x86inc.asm)

android/ijkplayer-exo is based on or derives from projects below:
- Apache License 2.0
  - [ExoPlayer](https://github.com/google/ExoPlayer)

android/example is based on or derives from projects below:
- GPL
  - [android-ndk-profiler](https://github.com/richq/android-ndk-profiler) (not included by default)

ios/IJKMediaDemo is based on or derives from projects below:
- Unknown license
  - [iOS7-BarcodeScanner](https://github.com/jpwiddy/iOS7-BarcodeScanner)

ijkplayer's build scripts are based on or derives from projects below:
- [gas-preprocessor](http://git.libav.org/?p=gas-preprocessor.git)
- [VideoLAN](http://git.videolan.org)
- [yixia/FFmpeg-Android](https://github.com/yixia/FFmpeg-Android)
- [kewlbear/FFmpeg-iOS-build-script](https://github.com/kewlbear/FFmpeg-iOS-build-script) 

### Commercial Use
ijkplayer is licensed under LGPLv2.1 or later, so itself is free for commercial use under LGPLv2.1 or later

But ijkplayer is also based on other different projects under various licenses, which I have no idea whether they are compatible to each other or to your product.

[IANAL](https://en.wikipedia.org/wiki/IANAL), you should always ask your lawyer for these stuffs before use it in your product.
