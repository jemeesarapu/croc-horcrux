#include "bench_runner.h"

#define Q_KYBER      3329
#define Q_DILITHIUM  8380417

/* ==========================================
 * Barrett Kyber
 * ========================================== */

static BENCH_NOINLINE uint32_t barrett_k_sw(
    uint32_t a,
    uint32_t b,
    uint32_t c
)
{
    (void)b;
    (void)c;

    return a % Q_KYBER;
}

static BENCH_NOINLINE bool barrett_k_hw(
    uint32_t a,
    uint32_t b,
    uint32_t c,
    uint32_t *result
)
{
    return horcrux_execute(
        HORCRUX_BARRETT_K,
        a, b, c,
        result
    );
}

static void barrett_k_inputs(
    uint32_t *a,
    uint32_t *b,
    uint32_t *c
)
{
    *a = random32() & 0x7FFF;
    *b = 0;
    *c = 0;
}

/* ==========================================
 * Barrett Dilithium
 * ========================================== */

static BENCH_NOINLINE uint32_t barrett_d_sw(
    uint32_t a,
    uint32_t b,
    uint32_t c
)
{
    (void)b;
    (void)c;

    int32_t x = (int32_t)a;

    int32_t t = (x + (1 << 22)) >> 23;

    int32_t r = x - t * Q_DILITHIUM;

    if (r >= Q_DILITHIUM)
        r -= Q_DILITHIUM;

    return (uint32_t)r;
}

static BENCH_NOINLINE bool barrett_d_hw(
    uint32_t a,
    uint32_t b,
    uint32_t c,
    uint32_t *result
)
{
    return horcrux_execute(
        HORCRUX_BARRETT_D,
        a, b, c,
        result
    );
}

static void barrett_d_inputs(
    uint32_t *a,
    uint32_t *b,
    uint32_t *c
)
{
    int32_t x =
        (int32_t)(random32() & 0x3FFFFFFF)
        - 0x20000000;

    *a = (uint32_t)x;
    *b = 0;
    *c = 0;
}

/* ==========================================
 * Main
 * ========================================== */

int main(void)
{
    uart_init();
    horcrux_reset();
    bench_enable();

    uint32_t no_pass = 0;

    printf("BARRETT KYBER BENCHMARK\n");

    no_pass += run_benchmark(
        barrett_k_sw,
        barrett_k_hw,
        barrett_k_inputs
    );

    horcrux_reset();

    printf("BARRETT DILITHIUM BENCHMARK\n");

    no_pass += run_benchmark(
        barrett_d_sw,
        barrett_d_hw,
        barrett_d_inputs
    );

    uart_write_flush();

    return no_pass != 0;
}
