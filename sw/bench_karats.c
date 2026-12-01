#include "bench_runner.h"

#include <stddef.h>

typedef struct {
    uint32_t word[4];
} product128_t;

/* ==========================================
 * 32-bit carryless multiplication
 * ========================================== */

static BENCH_NOINLINE void clmul32(
    uint32_t a,
    uint32_t b,
    uint32_t *low,
    uint32_t *high
)
{
    uint32_t result_low = 0;
    uint32_t result_high = 0;

    uint32_t a_low = a;
    uint32_t a_high = 0;

    for (uint32_t i = 0; i < 32; i++) {

        if (b & 1U) {
            result_low ^= a_low;
            result_high ^= a_high;
        }

        a_high =
            (a_high << 1) | (a_low >> 31);

        a_low <<= 1;
        b >>= 1;
    }

    *low = result_low;
    *high = result_high;
}

/* ==========================================
 * Software Karatsuba
 * ========================================== */

static BENCH_NOINLINE void karats_sw(
    uint32_t a_low,
    uint32_t a_high,
    uint32_t b_low,
    uint32_t b_high,
    product128_t *result
)
{
    uint32_t z0_low, z0_high;
    uint32_t z1_low, z1_high;
    uint32_t z2_low, z2_high;

    clmul32(
        a_low, b_low,
        &z0_low, &z0_high
    );

    clmul32(
        a_high, b_high,
        &z2_low, &z2_high
    );

    clmul32(
        a_low ^ a_high,
        b_low ^ b_high,
        &z1_low, &z1_high
    );

    z1_low ^= z0_low ^ z2_low;
    z1_high ^= z0_high ^ z2_high;

    result->word[0] = z0_low;
    result->word[1] = z0_high ^ z1_low;
    result->word[2] = z2_low ^ z1_high;
    result->word[3] = z2_high;
}

/* ==========================================
 * Hardware Karatsuba
 * ========================================== */

static BENCH_NOINLINE bool karats_hw(
    uint32_t a_low,
    uint32_t a_high,
    uint32_t b_low,
    uint32_t b_high,
    product128_t *result
)
{
    if (!horcrux_execute(
        HORCRUX_KARATS_1,
        a_low, b_low, 0,
        &result->word[0]
    ))
        return false;

    if (!horcrux_execute(
        HORCRUX_KARATS_2,
        a_high, b_high, 0,
        &result->word[3]
    ))
        return false;

    if (!horcrux_execute(
        HORCRUX_KARATS_3,
        a_low, b_low, 0,
        &result->word[1]
    ))
        return false;

    if (!horcrux_execute(
        HORCRUX_KARATS_4,
        0, 0, 0,
        &result->word[2]
    ))
        return false;

    return true;
}

/* ==========================================
 * Main
 * ========================================== */

int main(void)
{
    uart_init();
    horcrux_reset();
    bench_enable();

    printf("KARATSUBA BENCHMARK\n");

    uint32_t overhead = bench_overhead();
    uint32_t no_pass = 0;

    bench_stats_t sw;
    bench_stats_t hw;

    bench_stats_init(&sw);
    bench_stats_init(&hw);

    for (uint32_t i = 0; i < BENCH_ITERATIONS; i++) {

        uint32_t a_low  = random32();
        uint32_t a_high = random32();
        uint32_t b_low  = random32();
        uint32_t b_high = random32();

        product128_t sw_result;
        product128_t hw_result = {{0}};

        uint32_t start;
        uint32_t end;

        /* Software benchmark */

        start = bench_cycles();

        karats_sw(
            bench_input(a_low),
            bench_input(a_high),
            bench_input(b_low),
            bench_input(b_high),
            &sw_result
        );

        bench_consume(sw_result.word[0]);
        bench_consume(sw_result.word[1]);
        bench_consume(sw_result.word[2]);
        bench_consume(sw_result.word[3]);

        end = bench_cycles();

        bench_stats_add(
            &sw,
            bench_adjust(start, end, overhead)
        );

        /* Hardware benchmark */

        start = bench_cycles();

        bool ok = karats_hw(
            a_low, a_high,
            b_low, b_high,
            &hw_result
        );

        bench_consume(hw_result.word[0]);
        bench_consume(hw_result.word[1]);
        bench_consume(hw_result.word[2]);
        bench_consume(hw_result.word[3]);

        end = bench_cycles();

        bench_stats_add(
            &hw,
            bench_adjust(start, end, overhead)
        );

        /* Correctness check */

        if (!ok ||
            sw_result.word[0] != hw_result.word[0] ||
            sw_result.word[1] != hw_result.word[1] ||
            sw_result.word[2] != hw_result.word[2] ||
            sw_result.word[3] != hw_result.word[3]) {

            no_pass++;

            if (!ok)
                horcrux_reset();
        }
    }

    printf("Iterations: 0x%x\n", BENCH_ITERATIONS);
    printf("Overhead:   0x%x\n", overhead);

    printf("SOFTWARE CYCLES\n");
    print_stats(&sw);

    printf("HARDWARE CYCLES\n");
    print_stats(&hw);

    if (no_pass == 0) {
        printf("BENCHMARK SUCCESS\n");
    } else {
        printf("No_pass: 0x%x\n", no_pass);
        printf("BENCHMARK ERROR\n");
    }

    uart_write_flush();

    return no_pass != 0;
}
