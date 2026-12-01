#include "bench_runner.h"

/* Independent software carryless multiplication */
static BENCH_NOINLINE uint32_t gf_sw(
    uint32_t a,
    uint32_t b,
    uint32_t c
)
{
    (void)c;

    uint32_t result = 0;

    a &= 0xFF;
    b &= 0x7F;

    for (uint32_t i = 0; i < 8; i++) {

        if (a & 1U)
            result ^= b;

        a >>= 1;
        b <<= 1;
    }

    return result;
}

/* Complete hardware carryless multiplication */
static BENCH_NOINLINE bool gf_hw(
    uint32_t a,
    uint32_t b,
    uint32_t c,
    uint32_t *result
)
{
    (void)c;

    uint32_t partial;

    *result = 0;

    for (uint32_t i = 0; i < 4; i++) {

        horcrux_opcode_t op =
            (horcrux_opcode_t)(HORCRUX_GF_MUL_1 + i);

        if (!horcrux_execute(
            op, a, b, 0, &partial
        ))
            return false;

        *result ^= partial << (2 * i);
    }

    return true;
}

static void gf_inputs(
    uint32_t *a,
    uint32_t *b,
    uint32_t *c
)
{
    *a = random32() & 0xFF;
    *b = random32() & 0x7F;
    *c = 0;
}

int main(void)
{
    uart_init();
    horcrux_reset();
    bench_enable();

    printf("GF MULTIPLICATION BENCHMARK\n");

    uint32_t no_pass = run_benchmark(
        gf_sw,
        gf_hw,
        gf_inputs
    );

    uart_write_flush();

    return no_pass != 0;
}
