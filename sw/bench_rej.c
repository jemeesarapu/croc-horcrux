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

/* Software implementation */
static BENCH_NOINLINE uint32_t rej_sw(
    uint32_t a,
    uint32_t b,
    uint32_t c
)
{
    return (a & 0xFF)
         | ((b & 0xFF) << 8)
         | ((c & 0x7F) << 16);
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

    printf("REJECTION SAMPLING BENCHMARK\n");

    uint32_t overhead = bench_overhead();
    uint32_t no_pass = 0;

    bench_stats_t sw;
    bench_stats_t hw;

    bench_stats_init(&sw);
    bench_stats_init(&hw);

    for (uint32_t i = 0; i < BENCH_ITERATIONS; i++) {

        uint32_t a = random32();
        uint32_t b = random32();
        uint32_t c = random32();

        uint32_t sw_result;
        uint32_t hw_result = 0;

        uint32_t start;
        uint32_t end;

        /* =========================
         * Software benchmark
         * ========================= */

        start = bench_cycles();

        sw_result = rej_sw(
            bench_input(a),
            bench_input(b),
            bench_input(c)
        );

        bench_consume(sw_result);

        end = bench_cycles();

        bench_stats_add(
            &sw,
            bench_adjust(start, end, overhead)
        );

        /* =========================
         * Hardware benchmark
         * ========================= */

        start = bench_cycles();

        bool ok = horcrux_execute(
            HORCRUX_REJ_UNIFORM,
            a, b, c,
            &hw_result
        );

        bench_consume(hw_result);

        end = bench_cycles();

        bench_stats_add(
            &hw,
            bench_adjust(start, end, overhead)
        );

        /* Correctness check outside timing */
        if (!ok || sw_result != hw_result) {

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
