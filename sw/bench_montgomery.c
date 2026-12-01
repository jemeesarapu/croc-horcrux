#include "bench_runner.h"

/* ==========================================
 * Montgomery Kyber
 * ========================================== */

static BENCH_NOINLINE uint32_t montg_k_sw(
    uint32_t a,
    uint32_t b,
    uint32_t c
)
{
    (void)b;
    (void)c;

    int32_t x = (int32_t)a;

    uint32_t lo = a & 0xFFFF;

    /* Multiply by 62209 */
    uint32_t t32 =
          (lo << 15)
        + (lo << 14)
        + (lo << 13)
        + (lo << 12)
        + (lo << 9)
        + (lo << 8)
        + lo;

    uint16_t t = (uint16_t)t32;

    /* Multiply by 3329 */
    int32_t m =
          ((int32_t)t << 11)
        + ((int32_t)t << 10)
        + ((int32_t)t << 8)
        + (int32_t)t;

    int16_t result = (int16_t)((x - m) >> 16);

    return (uint32_t)(int32_t)result;
}

static BENCH_NOINLINE bool montg_k_hw(
    uint32_t a,
    uint32_t b,
    uint32_t c,
    uint32_t *result
)
{
    return horcrux_execute(
        HORCRUX_MONTG_K,
        a, b, c,
        result
    );
}

static void montg_k_inputs(
    uint32_t *a,
    uint32_t *b,
    uint32_t *c
)
{
    int32_t x =
        (int32_t)(random32() & 0x0FFFFFFF)
        - 0x08000000;

    *a = (uint32_t)x;
    *b = 0;
    *c = 0;
}

/* ==========================================
 * Montgomery Dilithium
 * ========================================== */

static BENCH_NOINLINE uint32_t montg_d_sw(
    uint32_t a,
    uint32_t b,
    uint32_t c
)
{
    (void)c;

    int64_t x = (int64_t)(
        ((uint64_t)b << 32) | a
    );

    uint32_t lo = a;

    /* Multiply by 58728449 */
    uint32_t t =
          (lo << 25)
        + (lo << 24)
        + (lo << 23)
        + (lo << 13)
        + lo;

    /* Multiply by 8380417 */
    int64_t m =
          ((int64_t)t << 23)
        - ((int64_t)t << 13)
        + (int64_t)t;

    int32_t result = (int32_t)((x - m) >> 32);

    return (uint32_t)result;
}

static BENCH_NOINLINE bool montg_d_hw(
    uint32_t a,
    uint32_t b,
    uint32_t c,
    uint32_t *result
)
{
    return horcrux_execute(
        HORCRUX_MONTG_D,
        a, b, c,
        result
    );
}

static void montg_d_inputs(
    uint32_t *a,
    uint32_t *b,
    uint32_t *c
)
{
    int32_t high =
        (int32_t)(random32() & 0xFFFF)
        - 0x8000;

    *a = random32();
    *b = (uint32_t)high;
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

    printf("MONTGOMERY KYBER BENCHMARK\n");

    no_pass += run_benchmark(
        montg_k_sw,
        montg_k_hw,
        montg_k_inputs
    );

    horcrux_reset();

    printf("MONTGOMERY DILITHIUM BENCHMARK\n");

    no_pass += run_benchmark(
        montg_d_sw,
        montg_d_hw,
        montg_d_inputs
    );

    uart_write_flush();

    return no_pass != 0;
}
