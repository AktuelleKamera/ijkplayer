# Native WolfSSL TLS backend for IJK/FFmpeg

This optional integration is built into `libijkffmpeg.so`; applications using
IJK do not need BiliClassic Java TLS classes or a separate WolfSSL shared
library. The FFmpeg `tls://` URLProtocol uses WolfSSL directly, and FFmpeg's
`https://` protocol routes through it. TCP/proxy reads and writes remain in
FFmpeg's `ffurl_*` layer so cancellation and proxy handling are preserved.

## Build

Set `IJK_WOLFSSL_ROOT` to a WolfSSL checkout (currently tested with the local
5.9.4 source), then use the regular FFmpeg build driver. Example for the legacy
ARMv5/API 3 ABI with R30 Clang and the compatibility sysroot:

```bash
IJK_WOLFSSL_ROOT=/path/to/wolfssl \
ANDROID_NDK_R30_API3_ARMEABI=1 \
ANDROID_NDK_LEGACY_SYSROOT=/path/to/r10e \
ANDROID_NDK=/path/to/r30 \
bash android/contrib/compile-ffmpeg.sh --clang armv5
```

For an r10e/GCC backend use `--legacy armv5`. The build creates a per-ABI
WolfSSL static archive under `build/ffmpeg-<abi>/wolfssl/`, enables the
mutually-exclusive `CONFIG_WOLFSSL` backend, and links it into
`libijkffmpeg.so`. With `IJK_WOLFSSL_ROOT` unset, the existing build path is
unchanged. Verify generated config contains `CONFIG_WOLFSSL=1`,
`CONFIG_TLS_PROTOCOL=1`, `CONFIG_HTTPS_PROTOCOL=1`, and `CONFIG_OPENSSL=0`.

WolfSSL is configured as a minimal client-focused TLS 1.2/1.3 profile with
ECC/Curve25519, RSA signature verification, AES-GCM and ChaCha20-Poly1305.
`tls_verify=1` uses the Mozilla-derived GlobalSign roots bundled at
`android/contrib/certs/bilibili-api-roots.pem`; a supplied `ca_file` overrides
that default. The current selected roots cover the observed Bilibili API and
video-CDN chains. Peer certificate hostname/IP verification and SNI are
enabled when verification is requested. No platform trust store is assumed.
Refresh the curated bundle as CA issuers rotate.

## Validation status

Isolated API 3 ARMv5 and API 8 ARMv7a builds completed with WolfSSL statically
linked, HTTPS/TLS enabled, OpenSSL disabled, and no `libssl`, `libcrypto`, or
`libwolfssl.so` `DT_NEEDED` dependency. Both final DSOs contain the bundled
CA PEM. Static code uses a pthread-backed
compatibility implementation for ARMv5 GCC atomic helper operations that are
not provided by the old API 3 runtime.

An HTTPS smoke probe was prepared. Runtime execution is still unverified: the
available emulator reports the obsolete generic Android SDK 1.0 environment
and its system linker refuses the standalone dynamically linked probe before
main. Do not treat the isolated link/configuration checks as an on-device TLS
handshake test.
