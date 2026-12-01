#ifndef BENCHMARK_H
#define BENCHMARK_H

#include <stdint.h>

#define BENCH_ITERATIONS 100

/* Read the RISC-V machine cycle counter */
static inline uint32_t bench_cycles(void)
{
    uint32_t cycles;

    __asm__ volatile (
        "csrr %0, mcycle"
        : "=r" (cycles)
        :
        : "memory"
    );

    return cycles;
}

/* Enable the machine cycle counter */
static inline void bench_enable(void)
{
    uint32_t mask = 1U;

    __asm__ volatile (
        "csrc mcountinhibit, %0"
        :
        : "r" (mask)
        : "memory"
    );
}

/* Calculate elapsed cycles */
static inline uint32_t bench_elapsed(
    uint32_t start,
    uint32_t end
)
{
    return end - start;
}

/* Measure minimum counter-reading overhead */
static inline uint32_t bench_overhead(void)
{
    uint32_t minimum = 0xFFFFFFFFU;

    for (uint32_t i = 0; i < 16; i++) {

        uint32_t start = bench_cycles();
        uint32_t end = bench_cycles();

        uint32_t elapsed = end - start;

        if (elapsed < minimum)
            minimum = elapsed;
    }

    return minimum;
}

#define BENCH_NOINLINE __attribute__((noinline))

typedef struct {
    uint32_t total;
    uint32_t min;
    uint32_t max;
    uint32_t count;
} bench_stats_t;

static inline void bench_stats_init(
    bench_stats_t *s
)
{
    s->total = 0;
    s->min = 0xFFFFFFFFU;
    s->max = 0;
    s->count = 0;
}

static inline void bench_stats_add(
    bench_stats_t *s,
    uint32_t cycles
)
{
    s->total += cycles;
    s->count++;

    if (cycles < s->min)
        s->min = cycles;

    if (cycles > s->max)
        s->max = cycles;
}

static inline uint32_t bench_adjust(
    uint32_t start,
    uint32_t end,
    uint32_t overhead
)
{
    uint32_t elapsed = end - start;

    return elapsed >= overhead
        ? elapsed - overhead
        : 0;
}

/* Prevent compiler movement of input operands */
static inline uint32_t bench_input(uint32_t value)
{
    __asm__ volatile (
        ""
        : "+r" (value)
        :
        : "memory"
    );

    return value;
}

/* Ensure result is computed before reading mcycle */
static inline void bench_consume(uint32_t value)
{
    __asm__ volatile (
        ""
        :
        : "r" (value)
        : "memory"
    );
}

#endif
