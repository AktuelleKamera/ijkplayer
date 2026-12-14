/* Minimal WolfSSL profile for IJK's native FFmpeg TLS protocol. */
#ifndef IJK_WOLFSSL_USER_SETTINGS_H
#define IJK_WOLFSSL_USER_SETTINGS_H

#define WOLFSSL_SMALL_STACK
#define HAVE_HASHDRBG
#define HAVE_ECC
#define HAVE_ECC256
#define HAVE_ECC384
#define HAVE_CURVE25519
#define ECC_USER_CURVES
#define WOLFSSL_HAVE_SP_ECC
#define WOLFSSL_SP_SMALL
#define WOLFSSL_SP_MATH
#define WOLFSSL_SP_384
#define WOLFSSL_SP_4096
#define WOLFSSL_HAVE_SP_RSA
#define WOLFSSL_RSA_VERIFY_ONLY
#define WC_RSA_PSS
#define TFM_TIMING_RESISTANT
#define ECC_TIMING_RESISTANT
#define HAVE_AESGCM
#define HAVE_CHACHA
#define HAVE_POLY1305
#define HAVE_HKDF
#define HAVE_TLS_EXTENSIONS
#define HAVE_SUPPORTED_CURVES
#define HAVE_SNI
#define WOLFSSL_IP_ALT_NAME
#define HAVE_CRL
#define WOLFSSL_TLS13
#define NO_DSA
#define NO_DH
#define NO_PSK
#define NO_RC4
#define NO_MD4
#define NO_MD5
#define NO_DES3
#define NO_DES3_TLS_SUITES
#define NO_PWDBASED
#define NO_SHA3
#define NO_SHAKE256
#define NO_OLD_TLS
#define NO_WRITEV

/* ARMv5 Android lacks a compiler-runtime full fence for __sync_synchronize.
 * Use one process-wide pthread mutex to retain cross-thread ordering. */
#if defined(IJK_WOLFSSL_API) && IJK_WOLFSSL_API < 9
#define ijk_wolfssl_memory_fence __sync_synchronize
#define XFENCE() ijk_wolfssl_memory_fence()
#endif
#endif
