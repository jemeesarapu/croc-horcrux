#include <stdint.h>
#include <stdbool.h>

#include "uart.h"
#include "print.h"
#include "config.h"
#include "horcrux.h"
#include "benchmark.h"

static uint32_t rng_state = 0x12345678;

static uint32_t random32(void)
{
    rng_state ^= rng_state << 13;
    rng_state ^= rng_state >> 17;
    rng_state ^= rng_state << 5;

    return rng_state;
}

/* Complete 64-bit software rotation */
static BENCH_NOINLINE void rol_sw(
    uint32_t low,
    uint32_t high,
    uint32_t shift,
    uint32_t *out_low,
    uint32_t *out_high
)
{
    shift &= 63;

    if (shift >= 32) {

        uint32_t temp = low;

        low = high;
        high = temp;

        shift -= 32;
    }

    if (shift == 0) {

        *out_low = low;
        *out_high = high;

    } else {

        *out_low =
            (low << shift)
          | (high >> (32 - shift));

        *out_high =
            (high << shift)
          | (low >> (32 - shift));
    }
}

/* Complete 64-bit hardware rotation */
static BENCH_NOINLINE bool rol_hw(
    uint32_t low,
    uint32_t high,
    uint32_t shift,
    uint32_t *out_low,
    uint32_t *out_high
)
{
    bool ok_high = horcrux_execute(
        HORCRUX_KECCAK_ROL32_H,
        low, high, shift,
        out_high
    );

    bool ok_low = horcrux_execute(
        HORCRUX_KECCAK_ROL32_L,
        low, high, shift,
        out_low
    );

    return ok_high && ok_low;
}

static void print_stats(bench_stats_t *s)
{
    printf("Total: 0x%x\n", s->total);
    printf("Avg:   0x%x\n", s->total / s->count);
    printf("Min:   0x%x\n", s->min);
    printf("Max:   0x%x\n", s->max);
}

int main(void)
{
    uart_init();
    horcrux_reset();
    bench_enable();

    printf("KECCAK ROTATION BENCHMARK\n");

    uint32_t overhead = bench_overhead();
    uint32_t no_pass = 0;

    bench_stats_t sw;
    bench_stats_t hw;

    bench_stats_init(&sw);
    bench_stats_init(&hw);

    for (uint32_t i = 0; i < BENCH_ITERATIONS; i++) {

        uint32_t low = random32();
        uint32_t high = random32();
        uint32_t shift = random32() & 63;

        uint32_t sw_low;
        uint32_t sw_high;

        uint32_t hw_low = 0;
        uint32_t hw_high = 0;

        uint32_t start;
        uint32_t end;

        /* Software benchmark */
        start = bench_cycles();

        rol_sw(
            bench_input(low),
            bench_input(high),
            bench_input(shift),
            &sw_low,
            &sw_high
        );

        bench_consume(sw_low);
        bench_consume(sw_high);

        end = bench_cycles();

        bench_stats_add(
            &sw,
            bench_adjust(start, end, overhead)
        );

        /* Hardware benchmark */
        start = bench_cycles();

        bool ok = rol_hw(
            low, high, shift,
            &hw_low,
            &hw_high
        );

        bench_consume(hw_low);
        bench_consume(hw_high);

        end = bench_cycles();

        bench_stats_add(
            &hw,
            bench_adjust(start, end, overhead)
        );

        /* Correctness check */
        if (!ok ||
            sw_low != hw_low ||
            sw_high != hw_high) {

            no_pass++;

            if (!ok)
                horcrux_reset();
        }
    }

    printf("Iterations: 0x%x\n", BENCH_ITERATIONS);
    printf("Overhead:   0x%x\n", overhead);

    printf("\nSOFTWARE CYCLES\n");
    print_stats(&sw);

    printf("\nHARDWARE CYCLES\n");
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
