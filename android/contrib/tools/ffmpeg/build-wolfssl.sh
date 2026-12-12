#!/usr/bin/env bash
# Build WolfSSL as a static archive for IJK's FFmpeg TLS backend.
set -euo pipefail

ROOT=${1:?Set IJK_WOLFSSL_ROOT to a WolfSSL source tree}
CC=${2:?target C compiler required}
AR=${3:?target archiver required}
SYSROOT=${4:?target sysroot required}
OUT=${5:?archive output directory required}
shift 5

ROOT=$(cd "$ROOT" && pwd)
HERE=$(cd "$(dirname "$0")" && pwd)
[ -f "$ROOT/wolfssl/ssl.h" ] && [ -d "$ROOT/wolfcrypt/src" ] || {
    echo "Invalid WolfSSL source root: $ROOT" >&2; exit 1;
}
CA_FILE=$HERE/../../certs/bilibili-api-roots.pem
[ -s "$CA_FILE" ] || { echo "Missing bundled CA roots: $CA_FILE" >&2; exit 1; }
mkdir -p "$OUT/objects" "$OUT/config"
cp "$HERE/wolfssl-user-settings.h" "$OUT/config/user_settings.h"

# Compile the selected Mozilla/Bilibili roots into the archive. This keeps the
# runtime DSO self-contained and avoids a fragile absolute CA file path.
CA_SOURCE=$OUT/objects/wolfssl_default_ca.c
{
    printf '%s\n' '#include <stddef.h>' 'const unsigned char ijk_wolfssl_default_ca_pem[] ='
    awk '{ gsub(/\\/, "\\\\"); gsub(/"/, "\\\""); printf "\"%s\\n\"\n", $0 }' "$CA_FILE"
    printf '%s\n' ';' 'const unsigned int ijk_wolfssl_default_ca_pem_size = sizeof(ijk_wolfssl_default_ca_pem) - 1;'
} > "$CA_SOURCE"

# Keep the TLS 1.2/1.3, ECC/Curve25519, RSA certificate-verification, AES-GCM,
# ChaCha20-Poly1305, hash and RNG implementations. Feature guards in
# user_settings.h leave unrelated functions out of the archive.
SOURCES=(
    src/crl.c src/internal.c src/keys.c src/ocsp.c src/sniffer.c src/ssl.c
    src/tls.c src/tls13.c src/wolfio.c
    wolfcrypt/src/aes.c wolfcrypt/src/asn.c wolfcrypt/src/chacha.c
    wolfcrypt/src/chacha20_poly1305.c wolfcrypt/src/coding.c
    wolfcrypt/src/cpuid.c wolfcrypt/src/curve25519.c wolfcrypt/src/ecc.c
    wolfcrypt/src/ecc_fp.c wolfcrypt/src/error.c wolfcrypt/src/fe_low_mem.c
    wolfcrypt/src/fe_operations.c wolfcrypt/src/ge_low_mem.c
    wolfcrypt/src/ge_operations.c wolfcrypt/src/hash.c wolfcrypt/src/hmac.c
    wolfcrypt/src/integer.c wolfcrypt/src/kdf.c wolfcrypt/src/logging.c
    wolfcrypt/src/memory.c wolfcrypt/src/poly1305.c wolfcrypt/src/random.c
    wolfcrypt/src/rsa.c wolfcrypt/src/sha.c wolfcrypt/src/sha256.c
    wolfcrypt/src/sha512.c wolfcrypt/src/sp_c32.c wolfcrypt/src/sp_int.c
    wolfcrypt/src/wc_port.c wolfcrypt/src/wolfmath.c
)

CFLAGS=(--sysroot="$SYSROOT" "$@" -DWOLFSSL_USER_SETTINGS -DBUILDING_WOLFSSL
    -DIJK_WOLFSSL_API="${IJK_WOLFSSL_API:-99}"
    -I"$OUT/config" -I"$ROOT" -std=gnu99 -fPIC -ffunction-sections
    -fdata-sections -fomit-frame-pointer -fno-stack-protector
    -fno-unwind-tables -fno-asynchronous-unwind-tables -pthread)
OPT=-Os
if "$CC" --version 2>/dev/null | grep -qi clang; then OPT=-Oz; fi
CFLAGS+=("$OPT")
OBJECTS=()
ca_object=$OUT/objects/wolfssl_default_ca.o
"$CC" "${CFLAGS[@]}" -c "$CA_SOURCE" -o "$ca_object"
OBJECTS+=("$ca_object")
if [ "${IJK_WOLFSSL_API:-99}" -lt 9 ]; then
    fence_object=$OUT/objects/wolfssl-api3-fence.o
    "$CC" "${CFLAGS[@]}" -c "$HERE/wolfssl-api3-fence.c" -o "$fence_object"
    OBJECTS+=("$fence_object")
fi
for source in "${SOURCES[@]}"; do
    if [ ! -f "$ROOT/$source" ]; then
        echo "WolfSSL source missing: $ROOT/$source" >&2; exit 1;
    fi
    object=$OUT/objects/${source//\//_}.o
    "$CC" "${CFLAGS[@]}" -c "$ROOT/$source" -o "$object"
    OBJECTS+=("$object")
done
rm -f "$OUT/libwolfssl.a"
"$AR" crs "$OUT/libwolfssl.a" "${OBJECTS[@]}"
echo "Built WolfSSL $ROOT: $OUT/libwolfssl.a (${#OBJECTS[@]} objects)"
