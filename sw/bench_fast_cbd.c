#include "horcrux_fast.h"
#include "bench_runner.h"

static uint32_t popcount(uint32_t x)
{
    uint32_t count = 0;

    while (x) {
        count += x & 1U;
        x >>= 1;
    }

    return count;
}

static uint32_t preprocess(uint32_t raw, uint32_t eta)
{
    uint32_t packed = 0;
    uint32_t mask = (1U << eta) - 1;

    for (uint32_t i = 0; i + eta <= 32; i += eta) {
        uint32_t count = popcount((raw >> i) & mask);
        packed |= count << i;
    }

    return packed;
}

/* ==========================================
 * CBD2
 * ========================================== */

static BENCH_NOINLINE uint32_t cbd2_sw(
    uint32_t a,
    uint32_t b,
    uint32_t c
)
{
    (void)c;

    uint32_t shift = 4 * b;

    int32_t x = (a >> shift) & 3U;
    int32_t y = (a >> (shift + 2)) & 3U;

    return (uint32_t)(x - y);
}

static BENCH_NOINLINE bool cbd2_hw(
    uint32_t a,
    uint32_t b,
    uint32_t c,
    uint32_t *result
)
{
    (void)c;

    horcrux_opcode_t op =
        (horcrux_opcode_t)(HORCRUX_CBD2_1 + b);

    return horcrux_fast_1(op, a, result);
}

static void cbd2_inputs(
    uint32_t *a,
    uint32_t *b,
    uint32_t *c
)
{
    *a = preprocess(random32(), 2);
    *b = random32() & 7;
    *c = 0;
}

/* ==========================================
 * CBD3
 * ========================================== */

static BENCH_NOINLINE uint32_t cbd3_sw(
    uint32_t a,
    uint32_t b,
    uint32_t c
)
{
    (void)c;

    uint32_t shift = 6 * b;

    int32_t x = (a >> shift) & 7U;
    int32_t y = (a >> (shift + 3)) & 7U;

    return (uint32_t)(x - y);
}

static BENCH_NOINLINE bool cbd3_hw(
    uint32_t a,
    uint32_t b,
    uint32_t c,
    uint32_t *result
)
{
    (void)c;

    horcrux_opcode_t op =
        (horcrux_opcode_t)(HORCRUX_CBD3_1 + b);

    return horcrux_fast_1(op, a, result);
}

static void cbd3_inputs(
    uint32_t *a,
    uint32_t *b,
    uint32_t *c
)
{
    *a = preprocess(random32(), 3);
    *b = random32() & 3;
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

    printf("CBD2 BENCHMARK\n");

    no_pass += run_benchmark(
        cbd2_sw,
        cbd2_hw,
        cbd2_inputs
    );

    horcrux_reset();

    printf("CBD3 BENCHMARK\n");

    no_pass += run_benchmark(
        cbd3_sw,
        cbd3_hw,
        cbd3_inputs
    );

    uart_write_flush();

    return no_pass != 0;
}
