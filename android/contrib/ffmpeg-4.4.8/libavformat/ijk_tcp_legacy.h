/* Included by libavformat/tcp.c; IJK resolver and DNS cache compatibility. */
#if HAVE_PTHREADS
#include <pthread.h>
#include "libavutil/buffer.h"

typedef struct IJKResolve {
    pthread_mutex_t mutex;
    pthread_cond_t cond;
    char *host, *service;
    struct addrinfo hints, *result;
    int one_by_one, done;
} IJKResolve;

static void ijk_resolve_free(void *opaque, uint8_t *data)
{
    IJKResolve *r = (IJKResolve *)data;
    if (r->result)
        freeaddrinfo(r->result);
    av_free(r->host);
    av_free(r->service);
    pthread_cond_destroy(&r->cond);
    pthread_mutex_destroy(&r->mutex);
    av_free(r);
}

static void *ijk_resolve_worker(void *opaque)
{
    AVBufferRef *ref = opaque;
    IJKResolve *r = (IJKResolve *)ref->data;
    const int families[] = { AF_INET, AF_INET6 };
    int count = r->one_by_one && r->hints.ai_family == AF_UNSPEC ? 2 : 1;
    int i;
    for (i = 0; i < count; ++i) {
        struct addrinfo hints = r->hints, *part = NULL;
        if (count == 2)
            hints.ai_family = families[i];
        if (!getaddrinfo(r->host, r->service, &hints, &part) && part) {
            struct addrinfo **tail;
            pthread_mutex_lock(&r->mutex);
            tail = &r->result;
            while (*tail)
                tail = &(*tail)->ai_next;
            *tail = part;
            pthread_mutex_unlock(&r->mutex);
        }
    }
    pthread_mutex_lock(&r->mutex);
    r->done = 1;
    pthread_cond_signal(&r->cond);
    pthread_mutex_unlock(&r->mutex);
    av_buffer_unref(&ref);
    return NULL;
}
#endif

int ijk_tcp_getaddrinfo_nonblock(const char *host, const char *service,
                                const struct addrinfo *hints, struct addrinfo **result,
                                int64_t timeout, const AVIOInterruptCB *interrupt, int one_by_one);

int ijk_tcp_getaddrinfo_nonblock(const char *host, const char *service,
                                const struct addrinfo *hints, struct addrinfo **result,
                                int64_t timeout, const AVIOInterruptCB *interrupt, int one_by_one)
{
    if (host && !*host)
        host = NULL;
    *result = NULL;
#if HAVE_PTHREADS
    if (timeout > 0 || one_by_one) {
        AVBufferRef *owner, *worker;
        IJKResolve *r = av_mallocz(sizeof(*r));
        pthread_t thread;
        int64_t start = av_gettime_relative();
        int ret;
        if (!r)
            return AVERROR(ENOMEM);
        if (pthread_mutex_init(&r->mutex, NULL)) {
            av_free(r);
            return AVERROR(ENOMEM);
        }
        if (pthread_cond_init(&r->cond, NULL)) {
            pthread_mutex_destroy(&r->mutex);
            av_free(r);
            return AVERROR(ENOMEM);
        }
        owner = av_buffer_create((uint8_t *)r, sizeof(*r), ijk_resolve_free, NULL, 0);
        if (!owner) {
            ijk_resolve_free(NULL, (uint8_t *)r);
            return AVERROR(ENOMEM);
        }
        r->host = av_strdup(host);
        r->service = av_strdup(service);
        if (hints) {
            r->hints.ai_family = hints->ai_family;
            r->hints.ai_socktype = hints->ai_socktype;
            r->hints.ai_protocol = hints->ai_protocol;
            r->hints.ai_flags = hints->ai_flags;
        }
        r->one_by_one = one_by_one;
        worker = (host && !r->host) || (service && !r->service) ? NULL : av_buffer_ref(owner);
        ret = worker ? pthread_create(&thread, NULL, ijk_resolve_worker, worker) : ENOMEM;
        if (ret) {
            av_buffer_unref(&worker);
            av_buffer_unref(&owner);
            return AVERROR(ret);
        }
        pthread_detach(thread);
        pthread_mutex_lock(&r->mutex);
        while (!r->done) {
            int64_t wait_us = 100000, wake;
            struct timespec ts;
            pthread_mutex_unlock(&r->mutex);
            ret = 0;
            if (interrupt && ff_check_interrupt(interrupt))
                ret = AVERROR_EXIT;
            else if (timeout > 0) {
                int64_t left = timeout - (av_gettime_relative() - start);
                if (left <= 0)
                    ret = AVERROR(ETIMEDOUT);
                else
                    wait_us = FFMIN(wait_us, left);
            }
            pthread_mutex_lock(&r->mutex);
            if (ret || r->done)
                break;
            wake = av_gettime() + wait_us;
            ts.tv_sec = wake / 1000000;
            ts.tv_nsec = (wake % 1000000) * 1000;
            ret = pthread_cond_timedwait(&r->cond, &r->mutex, &ts);
            if (ret && ret != ETIMEDOUT) {
                ret = AVERROR(ret);
                break;
            }
            ret = 0;
        }
        if ((!ret && r->done) || (ret == AVERROR(ETIMEDOUT) && r->result)) {
            *result = r->result;
            r->result = NULL;
            ret = *result ? 0 : AVERROR(EIO);
        }
        pthread_mutex_unlock(&r->mutex);
        av_buffer_unref(&owner);
        return ret;
    }
#endif
    return getaddrinfo(host, service, hints, result) ? AVERROR(EIO) : 0;
}

typedef struct IJKCachedAddress {
    int valid;
    int64_t expires;
    char uri[1024];
    struct sockaddr_storage addr;
    socklen_t size;
} IJKCachedAddress;

#if HAVE_PTHREADS
static pthread_mutex_t ijk_dns_mutex = PTHREAD_MUTEX_INITIALIZER;
static IJKCachedAddress ijk_dns_cache[16];
#endif

static int ijk_dns_lookup(const char *uri, IJKCachedAddress *result, int clear)
{
    int found = 0;
#if HAVE_PTHREADS
    int i;
    int64_t now = av_gettime_relative();
    pthread_mutex_lock(&ijk_dns_mutex);
    for (i = 0; i < FF_ARRAY_ELEMS(ijk_dns_cache); ++i) {
        IJKCachedAddress *entry = &ijk_dns_cache[i];
        if (entry->valid && !strcmp(entry->uri, uri)) {
            if (clear || entry->expires <= now)
                entry->valid = 0;
            else {
                *result = *entry;
                found = 1;
            }
            break;
        }
    }
    pthread_mutex_unlock(&ijk_dns_mutex);
#endif
    return found;
}

static void ijk_dns_store(const char *uri, int fd, int64_t ttl)
{
#if HAVE_PTHREADS
    IJKCachedAddress result = { 0 };
    int i, slot = 0;
    int64_t now = av_gettime_relative();
    if (ttl <= 0 || strlen(uri) >= sizeof(result.uri))
        return;
    result.size = sizeof(result.addr);
    if (getpeername(fd, (struct sockaddr *)&result.addr, &result.size) < 0 ||
        result.size > sizeof(result.addr))
        return;
    memcpy(result.uri, uri, strlen(uri) + 1);
    result.valid = 1;
    result.expires = ttl > INT64_MAX - now ? INT64_MAX : now + ttl;
    pthread_mutex_lock(&ijk_dns_mutex);
    for (i = 0; i < FF_ARRAY_ELEMS(ijk_dns_cache); ++i) {
        IJKCachedAddress *entry = &ijk_dns_cache[i];
        if (entry->valid && !strcmp(entry->uri, uri)) {
            slot = i;
            break;
        }
        if (!entry->valid || entry->expires <= now ||
            (ijk_dns_cache[slot].valid && entry->expires < ijk_dns_cache[slot].expires))
            slot = i;
    }
    ijk_dns_cache[slot] = result;
    pthread_mutex_unlock(&ijk_dns_mutex);
#endif
}
