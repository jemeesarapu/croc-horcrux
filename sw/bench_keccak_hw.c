#include <stdint.h>
#include <stdbool.h>
#include "uart.h"
#include "print.h"
#include "config.h"
#include "benchmark.h"
#include "horcrux.h"

static uint32_t state[50];

static const uint32_t expected[50] = {
    0x40E1DDE7U, 0xF1258F79U,
    0x33C0478AU, 0x84D5CCF9U,
    0xA65AA9EEU, 0xD598261EU,
    0x6F80494DU, 0xBD154730U,
    0x6253D057U, 0x8B284E05U,
    0x7F8E6FD4U, 0xFF97A42DU,
    0xA44647C4U, 0x90FEE5A0U,
    0xD6192E76U, 0x8C5BDA0CU,
    0x1B19059CU, 0xAD30A6F7U,
    0xD08FFC64U, 0x30935AB7U,
    0x2317D635U, 0xEB5AA93FU,
    0x0D712103U, 0xA9A6E626U,
    0xDBCF555FU, 0x81A57C16U,
    0x0347C826U, 0x43B831CDU,
    0x11A5569FU, 0x01F22F1AU,
    0x21D9AE61U, 0x05E5635AU,
    0x8CC970F2U, 0x64BEFEF2U,
    0x7BC46611U, 0x61367095U,
    0x4FD00ECBU, 0xB87C5A55U,
    0x1CCF32C8U, 0x8C3EE88AU,
    0xAE3A2614U, 0x940C7922U,
    0xA2C509E4U, 0x1841F924U,
    0xE70465C2U, 0x16F53526U,
    0x7F30A13BU, 0x75F644E9U,
    0x5CECA249U, 0xEAF1FF7BU
};

/* Benchmark statistics */

typedef struct {
    uint32_t total;
    uint32_t min;
    uint32_t max;
    uint32_t count;
} hw_stats_t;

static hw_stats_t stats[5];

enum {
    LOAD,
    EXEC,
    READ,
    FULL,
    RESIDENT
};

static uint32_t pass_count;
static uint32_t no_pass_count;

static void clear_state(void)
{
    for (uint32_t i = 0; i < 50; i++)
        state[i] = 0;
}

static void record(
    uint32_t mode,
    uint32_t cycles)
{
    hw_stats_t *s = &stats[mode];

    s->total += cycles;

    if (s->count == 0 || cycles < s->min)
        s->min = cycles;

    if (cycles > s->max)
        s->max = cycles;

    s->count++;
}

static bool verify_state(void)
{
    bool ok = true;

    for (uint32_t i = 0; i < 50; i++) {

        if (state[i] == expected[i]) {

            pass_count++;

        } else {

            no_pass_count++;
            ok = false;

            printf("No_pass: %x\n", i);
            printf("Expected: %x\n", expected[i]);
            printf("Received: %x\n", state[i]);
        }
    }

    return ok;
}

static void print_stats(uint32_t mode)
{
    hw_stats_t *s = &stats[mode];

    printf("Count: %x\n", s->count);
    printf("Total: %x\n", s->total);

    if (s->count != 0) {

        printf("Avg: %x\n", s->total / s->count);
        printf("Min: %x\n", s->min);
        printf("Max: %x\n", s->max);
    }
}

int main(void)
{
    uart_init();

    printf("KECCAK HARDWARE BENCHMARK\n");
    uart_write_flush();

    horcrux_reset();
    bench_enable();

    uint32_t overhead = bench_overhead();

    uint32_t start;
    uint32_t end;
    bool ok;

    /*
     * TEST 1:
     * Separate LOAD, EXEC and READ measurements
     */

    for (uint32_t iter = 0;
         iter < BENCH_ITERATIONS;
         iter++) {

        clear_state();

        /* LOAD */

        start = bench_cycles();

        ok = horcrux_keccak_load(state);

        end = bench_cycles();

        if (!ok)
            goto hw_error;

        record(LOAD,
            bench_adjust(start, end, overhead));

        /* EXEC */

        start = bench_cycles();

        horcrux_start(HORCRUX_KECCAK_PERM);
        ok = horcrux_wait_done();

        end = bench_cycles();

        if (!ok)
            goto hw_error;

        record(EXEC,
            bench_adjust(start, end, overhead));

        /* READ */

        start = bench_cycles();

        ok = horcrux_keccak_read(state);

        bench_consume(state[0]);

        end = bench_cycles();

        if (!ok)
            goto hw_error;

        record(READ,
            bench_adjust(start, end, overhead));

        /* Verification outside timing */

        if (!verify_state())
            goto report;
    }

    /*
     * TEST 2:
     * Complete end-to-end permutation
     */

    for (uint32_t iter = 0;
         iter < BENCH_ITERATIONS;
         iter++) {

        clear_state();

        start = bench_cycles();

        ok = horcrux_keccak_permute(state);

        bench_consume(state[0]);

        end = bench_cycles();

        if (!ok)
            goto hw_error;

        record(FULL,
            bench_adjust(start, end, overhead));

        if (!verify_state())
            goto report;
    }

    /*
     * TEST 3:
     * Resident-state permutation
     *
     * Load and readback are outside timing.
     */

    for (uint32_t iter = 0;
         iter < BENCH_ITERATIONS;
         iter++) {

        clear_state();

        if (!horcrux_keccak_load(state))
            goto hw_error;

        /* Start timing */

        start = bench_cycles();

        horcrux_start(HORCRUX_KECCAK_PERM);
        ok = horcrux_wait_done();

        end = bench_cycles();

        /* End timing */

        if (!ok)
            goto hw_error;

        record(RESIDENT,
            bench_adjust(start, end, overhead));

        if (!horcrux_keccak_read(state))
            goto hw_error;

        if (!verify_state())
            goto report;
    }

    goto report;

hw_error:

    no_pass_count++;
    printf("No_pass: HW operation\n");
    horcrux_reset();

report:

    printf("Overhead: %x\n", overhead);
    printf("Iterations: %x\n", BENCH_ITERATIONS);

    printf("\nLOAD\n");
    print_stats(LOAD);

    printf("\nEXEC\n");
    print_stats(EXEC);

    printf("\nREAD\n");
    print_stats(READ);

    printf("\nFULL\n");
    print_stats(FULL);

    printf("\nRESIDENT\n");
    print_stats(RESIDENT);

    printf("\nPassed: %x\n", pass_count);
    printf("No_pass: %x\n", no_pass_count);

    if (no_pass_count == 0 &&
        pass_count == 150U * BENCH_ITERATIONS) {

        printf("BENCHMARK SUCCESS\n");

    } else {

        printf("BENCHMARK ERROR\n");
    }

    uart_write_flush();

    return no_pass_count;
}
