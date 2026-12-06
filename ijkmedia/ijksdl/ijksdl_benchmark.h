#ifndef IJKSDL__IJKSDL_BENCHMARK_H
#define IJKSDL__IJKSDL_BENCHMARK_H

#if IJK_BENCHMARK_PLAYBACK
#include <stdint.h>
#include <time.h>

typedef struct IJK_BenchStamp {
    int64_t wall_us;
    int64_t cpu_us;
} IJK_BenchStamp;

typedef struct IJK_BenchTotal {
    int64_t wall_us;
    int64_t cpu_us;
    unsigned calls;
    unsigned cpu_calls;
} IJK_BenchTotal;

enum { IJK_BENCH_PHASES = 3 };

static inline int64_t ijk_bench_clock_us(clockid_t clock)
{
    struct timespec now;
    if (clock_gettime(clock, &now) != 0)
        return -1;
    return (int64_t)now.tv_sec * 1000000 + now.tv_nsec / 1000;
}

static inline IJK_BenchStamp ijk_bench_stamp(void)
{
    IJK_BenchStamp stamp;
    stamp.wall_us = ijk_bench_clock_us(CLOCK_MONOTONIC);
    stamp.cpu_us = ijk_bench_clock_us(CLOCK_THREAD_CPUTIME_ID);
    return stamp;
}

static inline int ijk_bench_phase(int64_t epoch, int64_t wall_us)
{
    int64_t elapsed = wall_us - epoch;
    return elapsed < 5000000 ? 0 : elapsed < 30000000 ? 1 : 2;
}

static inline void ijk_bench_record(IJK_BenchTotal totals[IJK_BENCH_PHASES], int64_t epoch,
                                    IJK_BenchStamp start, IJK_BenchStamp end)
{
    if (start.wall_us < epoch || end.wall_us < start.wall_us)
        return;
    IJK_BenchTotal *total = &totals[ijk_bench_phase(epoch, start.wall_us)];
    total->wall_us += end.wall_us - start.wall_us;
    ++total->calls;
    if (start.cpu_us >= 0 && end.cpu_us >= start.cpu_us) {
        total->cpu_us += end.cpu_us - start.cpu_us;
        ++total->cpu_calls;
    }
}

typedef struct IJK_BenchRender {
    IJK_BenchStamp upload_start, upload_end;
    IJK_BenchStamp swap_start, swap_end;
    int texture_ring;
} IJK_BenchRender;

#endif
#endif
