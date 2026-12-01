#include "bench_runner.h"

#define MEASURE(stats, operation)                    \
    do {                                            \
        uint32_t start = bench_cycles();             \
        operation;                                  \
        uint32_t end = bench_cycles();               \
        bench_stats_add(                            \
            &(stats),                               \
            bench_adjust(start, end, overhead));    \
    } while (0)

int main(void)
{
    uart_init();
    horcrux_reset();
    bench_enable();

    uint32_t overhead = bench_overhead();
    uint32_t no_pass = 0;

    bench_stats_t write;
    bench_stats_t read;
    bench_stats_t operands;
    bench_stats_t execute;
    bench_stats_t direct;
    bench_stats_t driver;

    bench_stats_init(&write);
    bench_stats_init(&read);
    bench_stats_init(&operands);
    bench_stats_init(&execute);
    bench_stats_init(&direct);
    bench_stats_init(&driver);

    for (uint32_t i = 0; i < BENCH_ITERATIONS; i++) {

        uint32_t a = random32();
        uint32_t b = random32();
        uint32_t c = random32();

        uint32_t result = 0;

        uint32_t expected =
            (a & 0xFFU) |
            ((b & 0xFFU) << 8) |
            ((c & 0x7FU) << 16);

        uint32_t ctrl =
            ((uint32_t)HORCRUX_REJ_UNIFORM
                << HORCRUX_CTRL_OP_SHIFT)
            | HORCRUX_CTRL_START;

        /* Single MMIO write */

        MEASURE(write, {
            HORCRUX_RS1 = a;
        });

        /* Single MMIO read */

        MEASURE(read, {
            result = HORCRUX_STATUS;
            bench_consume(result);
        });

        /* Three operand writes */

        MEASURE(operands, {
            HORCRUX_RS1 = a;
            HORCRUX_RS2 = b;
            HORCRUX_RS3 = c;
        });

        /* Start + synchronization */

        uint32_t timeout = HORCRUX_TIMEOUT;

        MEASURE(execute, {
            HORCRUX_CTRL = ctrl;

            while (!(HORCRUX_STATUS &
                     HORCRUX_STATUS_DONE)) {
                if (--timeout == 0)
                    break;
            }
        });

        if (timeout == 0 ||
            HORCRUX_RESULT != expected) {
            no_pass++;
            horcrux_reset();
        }

        /* Complete direct MMIO execution */

        timeout = HORCRUX_TIMEOUT;

        MEASURE(direct, {
            HORCRUX_RS1 = a;
            HORCRUX_RS2 = b;
            HORCRUX_RS3 = c;

            HORCRUX_CTRL = ctrl;

            while (!(HORCRUX_STATUS &
                     HORCRUX_STATUS_DONE)) {
                if (--timeout == 0)
                    break;
            }

            result = HORCRUX_RESULT;
            bench_consume(result);
        });

        if (timeout == 0 || result != expected) {
            no_pass++;
            horcrux_reset();
        }

        /* Original driver execution */

        bool ok;

        MEASURE(driver, {
            ok = horcrux_execute(
                HORCRUX_REJ_UNIFORM,
                a, b, c,
                &result
            );

            bench_consume(result);
        });

        if (!ok || result != expected) {
            no_pass++;
            horcrux_reset();
        }
    }

    printf("MMIO BENCHMARK\n");

    printf("Iterations: 0x%x\n", BENCH_ITERATIONS);
    printf("Overhead: 0x%x\n", overhead);

    printf("SINGLE WRITE\n");
    print_stats(&write);

    printf("SINGLE READ\n");
    print_stats(&read);

    printf("THREE WRITES\n");
    print_stats(&operands);

    printf("START AND POLL\n");
    print_stats(&execute);

    printf("DIRECT EXECUTION\n");
    print_stats(&direct);

    printf("DRIVER EXECUTION\n");
    print_stats(&driver);

    if (no_pass == 0) {
        printf("BENCHMARK SUCCESS\n");
    } else {
        printf("No_pass: 0x%x\n", no_pass);
        printf("BENCHMARK ERROR\n");
    }

    uart_write_flush();

    return no_pass != 0;
}
