/*
 * Native WolfSSL backend for FFmpeg's TLS URLProtocol.
 * Copyright (c) 2026 BiliClassic contributors
 *
 * This file is part of FFmpeg and is licensed under the GNU Lesser General
 * Public License, version 2.1 or later.
 */

#include "avformat.h"
#include "internal.h"
#include "network.h"
#include "os_support.h"
#include "url.h"
/* wolfSSL verifies clients' peer certificates by default. Load the trust
 * roots and check the peer identity even when tls_verify is omitted. */
#define TLS_VERIFY_DEFAULT 1
#include "tls.h"
#include "libavutil/avstring.h"
#include "libavutil/opt.h"
#include "libavutil/parseutils.h"

#include <wolfssl/ssl.h>
#include <wolfssl/error-ssl.h>
#include <wolfssl/wolfio.h>

extern const unsigned char ijk_wolfssl_default_ca_pem[];
extern const unsigned int ijk_wolfssl_default_ca_pem_size;

typedef struct WolfTLSContext {
    const AVClass *class;
    TLSShared tls_shared;
    WOLFSSL_CTX *ctx;
    WOLFSSL *ssl;
    int initialized;
} WolfTLSContext;

/* Keep all socket I/O inside FFmpeg's URL layer. This preserves interruption,
 * timeout, and proxy-tunnel handling instead of letting WolfSSL read the raw
 * descriptor behind ffurl_open_underlying(). */
static int wolfssl_ff_recv(WOLFSSL *ssl, char *buf, int size, void *opaque)
{
    URLContext *h = opaque;
    (void)ssl;
    int ret = ffurl_read(((WolfTLSContext *)h->priv_data)->tls_shared.tcp,
                         (unsigned char *)buf, size);
    if (ret > 0)
        return ret;
    if (ret == 0)
        return WOLFSSL_CBIO_ERR_CONN_CLOSE;
    if (ret == AVERROR(EAGAIN))
        return WOLFSSL_CBIO_ERR_WANT_READ;
    if (ret == AVERROR_EXIT)
        return WOLFSSL_CBIO_ERR_ISR;
    if (ret == AVERROR(ETIMEDOUT))
        return WOLFSSL_CBIO_ERR_TIMEOUT;
    if (ret == AVERROR_EOF || ret == AVERROR(EPIPE) || ret == AVERROR(ECONNRESET))
        return WOLFSSL_CBIO_ERR_CONN_CLOSE;
    return WOLFSSL_CBIO_ERR_GENERAL;
}

static int wolfssl_ff_send(WOLFSSL *ssl, char *buf, int size, void *opaque)
{
    URLContext *h = opaque;
    (void)ssl;
    int ret = ffurl_write(((WolfTLSContext *)h->priv_data)->tls_shared.tcp,
                          (const unsigned char *)buf, size);
    if (ret > 0)
        return ret;
    if (ret == 0)
        return WOLFSSL_CBIO_ERR_CONN_CLOSE;
    if (ret == AVERROR(EAGAIN))
        return WOLFSSL_CBIO_ERR_WANT_WRITE;
    if (ret == AVERROR_EXIT)
        return WOLFSSL_CBIO_ERR_ISR;
    if (ret == AVERROR(ETIMEDOUT))
        return WOLFSSL_CBIO_ERR_TIMEOUT;
    if (ret == AVERROR_EOF || ret == AVERROR(EPIPE) || ret == AVERROR(ECONNRESET))
        return WOLFSSL_CBIO_ERR_CONN_CLOSE;
    return WOLFSSL_CBIO_ERR_GENERAL;
}

static int wolfssl_users;

static int wolfssl_init(void)
{
    int ret = WOLFSSL_SUCCESS;
    ff_lock_avformat();
    if (!wolfssl_users) {
        ret = wolfSSL_Init();
    }
    if (ret == WOLFSSL_SUCCESS) {
        wolfssl_users++;
    }
    ff_unlock_avformat();
    return ret == WOLFSSL_SUCCESS ? 0 : AVERROR_EXTERNAL;
}

static void wolfssl_deinit(void)
{
    ff_lock_avformat();
    if (wolfssl_users > 0 && --wolfssl_users == 0)
        wolfSSL_Cleanup();
    ff_unlock_avformat();
}

static int wolfssl_error(URLContext *h, int ret)
{
    WolfTLSContext *c = h->priv_data;
    int err = wolfSSL_get_error(c->ssl, ret);
    if (h->flags & AVIO_FLAG_NONBLOCK) {
        if (err == WOLFSSL_ERROR_WANT_READ || err == WOLFSSL_ERROR_WANT_WRITE ||
            err == WOLFSSL_ERROR_WANT_CONNECT || err == WOLFSSL_ERROR_WANT_ACCEPT)
            return AVERROR(EAGAIN);
    }
    av_log(h, AV_LOG_ERROR, "WolfSSL operation failed (error %d)\n", err);
    return AVERROR(EIO);
}

static int wolfssl_close(URLContext *h)
{
    WolfTLSContext *c = h->priv_data;
    if (c->ssl) {
        wolfSSL_shutdown(c->ssl);
        wolfSSL_free(c->ssl);
        c->ssl = NULL;
    }
    if (c->ctx) {
        wolfSSL_CTX_free(c->ctx);
        c->ctx = NULL;
    }
    ffurl_closep(&c->tls_shared.tcp);
    if (c->initialized) {
        c->initialized = 0;
        wolfssl_deinit();
    }
    return 0;
}

static int wolfssl_open(URLContext *h, const char *uri, int flags,
                        AVDictionary **options)
{
    WolfTLSContext *p = h->priv_data;
    TLSShared *c = &p->tls_shared;
    const char *identity;
    int ret;
    (void)flags;

    ret = wolfssl_init();
    if (ret < 0)
        return ret;
    p->initialized = 1;

    ret = ff_tls_open_underlying(c, h, uri, options);
    if (ret < 0)
        goto fail;

    p->ctx = wolfSSL_CTX_new(c->listen ? wolfTLS_server_method() : wolfTLS_client_method());
    if (!p->ctx) {
        av_log(h, AV_LOG_ERROR, "wolfSSL_CTX_new failed\n");
        ret = AVERROR(ENOMEM);
        goto fail;
    }

    if (c->verify) {
        int loaded;
        if (c->ca_file)
            loaded = wolfSSL_CTX_load_verify_locations(p->ctx, c->ca_file, NULL);
        else
            loaded = wolfSSL_CTX_load_verify_buffer(p->ctx,
                    ijk_wolfssl_default_ca_pem,
                    (long)ijk_wolfssl_default_ca_pem_size,
                    WOLFSSL_FILETYPE_PEM);
        if (loaded != WOLFSSL_SUCCESS) {
            av_log(h, AV_LOG_ERROR, "WolfSSL: unable to load %s CA trust roots%s%s\n",
                   c->ca_file ? "configured" : "bundled",
                   c->ca_file ? ": " : "", c->ca_file ? c->ca_file : "");
            ret = AVERROR(EIO);
            goto fail;
        }
        wolfSSL_CTX_set_verify(p->ctx,
                WOLFSSL_VERIFY_PEER |
                (c->listen ? WOLFSSL_VERIFY_FAIL_IF_NO_PEER_CERT : 0), NULL);
    }

    if (c->cert_file &&
        wolfSSL_CTX_use_certificate_chain_file(p->ctx, c->cert_file) != WOLFSSL_SUCCESS) {
        av_log(h, AV_LOG_ERROR, "WolfSSL: unable to load certificate %s\n", c->cert_file);
        ret = AVERROR(EIO);
        goto fail;
    }
    if (c->key_file &&
        wolfSSL_CTX_use_PrivateKey_file(p->ctx, c->key_file, WOLFSSL_FILETYPE_PEM) != WOLFSSL_SUCCESS) {
        av_log(h, AV_LOG_ERROR, "WolfSSL: unable to load private key %s\n", c->key_file);
        ret = AVERROR(EIO);
        goto fail;
    }

    p->ssl = wolfSSL_new(p->ctx);
    if (!p->ssl) {
        av_log(h, AV_LOG_ERROR, "wolfSSL_new failed\n");
        ret = AVERROR(ENOMEM);
        goto fail;
    }

    wolfSSL_SSLSetIORecv(p->ssl, wolfssl_ff_recv);
    wolfSSL_SSLSetIOSend(p->ssl, wolfssl_ff_send);
    wolfSSL_SetIOReadCtx(p->ssl, h);
    wolfSSL_SetIOWriteCtx(p->ssl, h);

    identity = c->host ? c->host : c->underlying_host;
    if (!c->listen && identity && *identity) {
        if (c->verify) {
            int ok = c->numerichost ? wolfSSL_check_ip_address(p->ssl, identity)
                                    : wolfSSL_check_domain_name(p->ssl, identity);
            if (ok != WOLFSSL_SUCCESS) {
                av_log(h, AV_LOG_ERROR, "WolfSSL: unable to set peer identity %s\n", identity);
                ret = AVERROR(EIO);
                goto fail;
            }
        }
        if (!c->numerichost &&
            wolfSSL_UseSNI(p->ssl, WOLFSSL_SNI_HOST_NAME,
                           (void *)identity, (word16)strlen(identity)) != WOLFSSL_SUCCESS) {
            av_log(h, AV_LOG_ERROR, "WolfSSL: SNI setup failed for %s\n", identity);
            ret = AVERROR(EIO);
            goto fail;
        }
    }

    ret = c->listen ? wolfSSL_accept(p->ssl) : wolfSSL_connect(p->ssl);
    if (ret != WOLFSSL_SUCCESS) {
        ret = wolfssl_error(h, ret);
        goto fail;
    }
    return 0;

fail:
    wolfssl_close(h);
    return ret;
}

static int wolfssl_read(URLContext *h, uint8_t *buf, int size)
{
    WolfTLSContext *c = h->priv_data;
    int ret;
    c->tls_shared.tcp->flags &= ~AVIO_FLAG_NONBLOCK;
    c->tls_shared.tcp->flags |= h->flags & AVIO_FLAG_NONBLOCK;
    ret = wolfSSL_read(c->ssl, buf, size);
    if (ret > 0)
        return ret;
    if (wolfSSL_get_error(c->ssl, ret) == WOLFSSL_ERROR_ZERO_RETURN)
        return AVERROR_EOF;
    return wolfssl_error(h, ret);
}

static int wolfssl_write(URLContext *h, const uint8_t *buf, int size)
{
    WolfTLSContext *c = h->priv_data;
    int ret;
    c->tls_shared.tcp->flags &= ~AVIO_FLAG_NONBLOCK;
    c->tls_shared.tcp->flags |= h->flags & AVIO_FLAG_NONBLOCK;
    ret = wolfSSL_write(c->ssl, buf, size);
    if (ret > 0)
        return ret;
    if (wolfSSL_get_error(c->ssl, ret) == WOLFSSL_ERROR_ZERO_RETURN)
        return AVERROR_EOF;
    return wolfssl_error(h, ret);
}

static int wolfssl_get_file_handle(URLContext *h)
{
    WolfTLSContext *c = h->priv_data;
    return ffurl_get_file_handle(c->tls_shared.tcp);
}

static int wolfssl_get_short_seek(URLContext *h)
{
    WolfTLSContext *c = h->priv_data;
    return ffurl_get_short_seek(c->tls_shared.tcp);
}

static const AVOption wolfssl_options[] = {
    TLS_COMMON_OPTIONS(WolfTLSContext, tls_shared),
    { NULL }
};

static const AVClass wolfssl_class = {
    .class_name = "wolfssl",
    .item_name  = av_default_item_name,
    .option     = wolfssl_options,
    .version    = LIBAVUTIL_VERSION_INT,
};

const URLProtocol ff_tls_protocol = {
    .name                  = "tls",
    .url_open2             = wolfssl_open,
    .url_read              = wolfssl_read,
    .url_write             = wolfssl_write,
    .url_close             = wolfssl_close,
    .url_get_file_handle   = wolfssl_get_file_handle,
    .url_get_short_seek    = wolfssl_get_short_seek,
    .priv_data_size        = sizeof(WolfTLSContext),
    .flags                 = URL_PROTOCOL_FLAG_NETWORK,
    .priv_data_class       = &wolfssl_class,
};
