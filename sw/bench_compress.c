#include "bench_runner.h"

#define Q_KYBER 3329U

static uint32_t compression_bits;
static horcrux_opcode_t compression_op;

/* ==========================================
 * Software compression
 * ========================================== */

static BENCH_NOINLINE uint32_t compress_sw(
    uint32_t a,
    uint32_t b,
    uint32_t c
)
{
    (void)c;

    int32_t x = (int32_t)a;
    uint32_t bits = b;

    if (x < 0)
        x += Q_KYBER;

    uint32_t numerator =
        ((uint32_t)x << bits) + Q_KYBER / 2;

    uint32_t result = numerator / Q_KYBER;

    return result & ((1U << bits) - 1);
}

/* ==========================================
 * Hardware compression
 * ========================================== */

static BENCH_NOINLINE bool compress_hw(
    uint32_t a,
    uint32_t b,
    uint32_t c,
    uint32_t *result
)
{
    (void)b;
    (void)c;

    return horcrux_execute(
        compression_op,
        a, 0, 0,
        result
    );
}

/* ==========================================
 * Input generation
 * ========================================== */

static void compress_inputs(
    uint32_t *a,
    uint32_t *b,
    uint32_t *c
)
{
    int32_t x =
        (int32_t)(random32() % Q_KYBER);

    if (random32() & 1U)
        x = -x;

    *a = (uint32_t)x;
    *b = compression_bits;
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

    const uint32_t widths[4] = {
        4, 5, 10, 11
    };

    for (uint32_t i = 0; i < 4; i++) {

        compression_bits = widths[i];

        compression_op =
            (horcrux_opcode_t)(HORCRUX_COMPRESS1 + i);

        horcrux_reset();

        printf("COMPRESSION WIDTH: 0x%x\n",
               compression_bits);

        no_pass += run_benchmark(
            compress_sw,
            compress_hw,
            compress_inputs
        );
    }

    uart_write_flush();

    return no_pass != 0;
}
