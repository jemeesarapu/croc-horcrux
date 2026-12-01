#include "bench_runner.h"
#include "horcrux_fast.h"

int main(void)
{
    uart_init();
    horcrux_reset();
    bench_enable();

    uint32_t overhead = bench_overhead();
    uint32_t no_pass = 0;

    bench_stats_t original;
    bench_stats_t fast3;
    bench_stats_t fast2;
    bench_stats_t fast1;
    bench_stats_t fast0;

    bench_stats_init(&original);
    bench_stats_init(&fast3);
    bench_stats_init(&fast2);
    bench_stats_init(&fast1);
    bench_stats_init(&fast0);

    for (uint32_t i = 0; i < BENCH_ITERATIONS; i++) {

        uint32_t a = random32();
        uint32_t b = random32();
        uint32_t c = random32();

        uint32_t expected =
            (a & 0xFFU) |
            ((b & 0xFFU) << 8) |
            ((c & 0x7FU) << 16);

        uint32_t result = 0;
        uint32_t start;
        uint32_t end;
        bool ok;

        /* Original driver */

        start = bench_cycles();

        ok = horcrux_execute(
            HORCRUX_REJ_UNIFORM,
            a, b, c,
            &result
        );

        bench_consume(result);
        end = bench_cycles();

        bench_stats_add(
            &original,
            bench_adjust(start, end, overhead)
        );

        if (!ok || result != expected) {
            no_pass++;
            horcrux_reset();
        }

        /* Three operand writes */

        start = bench_cycles();

        ok = horcrux_fast_3(
            HORCRUX_REJ_UNIFORM,
            a, b, c,
            &result
        );

        bench_consume(result);
        end = bench_cycles();

        bench_stats_add(
            &fast3,
            bench_adjust(start, end, overhead)
        );

        if (!ok || result != expected) {
            no_pass++;
            horcrux_reset();
        }

        /* Two operand writes */

        HORCRUX_RS3 = c;

        start = bench_cycles();

        ok = horcrux_fast_2(
            HORCRUX_REJ_UNIFORM,
            a, b,
            &result
        );

        bench_consume(result);
        end = bench_cycles();

        bench_stats_add(
            &fast2,
            bench_adjust(start, end, overhead)
        );

        if (!ok || result != expected) {
            no_pass++;
            horcrux_reset();
        }

        /* One operand write */

        HORCRUX_RS2 = b;
        HORCRUX_RS3 = c;

        start = bench_cycles();

        ok = horcrux_fast_1(
            HORCRUX_REJ_UNIFORM,
            a,
            &result
        );

        bench_consume(result);
        end = bench_cycles();

        bench_stats_add(
            &fast1,
            bench_adjust(start, end, overhead)
        );

        if (!ok || result != expected) {
            no_pass++;
            horcrux_reset();
        }

        /* Zero operand writes */

        HORCRUX_RS1 = a;
        HORCRUX_RS2 = b;
        HORCRUX_RS3 = c;

        start = bench_cycles();

        ok = horcrux_fast_0(
            HORCRUX_REJ_UNIFORM,
            &result
        );

        bench_consume(result);
        end = bench_cycles();

        bench_stats_add(
            &fast0,
            bench_adjust(start, end, overhead)
        );

        if (!ok || result != expected) {
            no_pass++;
            horcrux_reset();
        }
    }

    printf("FAST DRIVER BENCHMARK\n");
    printf("Iterations: 0x%x\n", BENCH_ITERATIONS);
    printf("Overhead: 0x%x\n", overhead);

    printf("ORIGINAL\n");
    print_stats(&original);

    printf("FAST 3\n");
    print_stats(&fast3);

    printf("FAST 2\n");
    print_stats(&fast2);

    printf("FAST 1\n");
    print_stats(&fast1);

    printf("FAST 0\n");
    print_stats(&fast0);

    if (no_pass == 0) {
        printf("BENCHMARK SUCCESS\n");
    } else {
        printf("No_pass: 0x%x\n", no_pass);
        printf("BENCHMARK ERROR\n");
    }

    uart_write_flush();

    return no_pass != 0;
}
