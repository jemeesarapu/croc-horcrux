#include <stdint.h>
#include <stdbool.h>
#include "uart.h"
#include "print.h"
#include "config.h"
#include "benchmark.h"
#include "keccak_inst.h"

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

int main(void)
{
    uart_init();

    printf("KECCAK INSTRUCTION BENCHMARK\n");
    uart_write_flush();

    horcrux_reset();
    bench_enable();

    uint32_t overhead = bench_overhead();

    uint32_t total = 0;
    uint32_t min = 0xFFFFFFFFU;
    uint32_t max = 0;

    uint32_t pass_count = 0;
    uint32_t no_pass_count = 0;
    uint32_t completed = 0;

    for (uint32_t iter = 0;
         iter < BENCH_ITERATIONS;
         iter++) {

        /* Input preparation: not timed */

        for (uint32_t i = 0; i < 50; i++) {
            state[i] = 0;
        }

        /* Start timing */

        uint32_t start = bench_cycles();

        bool ok = keccak_inst(state);

        bench_consume(state[0]);

        uint32_t end = bench_cycles();

        /* End timing */

        if (!ok) {

            no_pass_count++;

            printf("No_pass: HW timeout\n");
            uart_write_flush();

            break;
        }

        uint32_t cycles =
            bench_adjust(start, end, overhead);

        total += cycles;
        completed++;

        if (cycles < min)
            min = cycles;

        if (cycles > max)
            max = cycles;

        /* Numerical verification: not timed */

        for (uint32_t i = 0; i < 50; i++) {

            if (state[i] == expected[i]) {

                pass_count++;

            } else {

                no_pass_count++;

                printf("No_pass: %x\n", i);
                printf("Expected: %x\n", expected[i]);
                printf("Received: %x\n", state[i]);
            }
        }

        if (no_pass_count != 0)
            break;
    }

    printf("Overhead: %x\n", overhead);
    printf("Iterations: %x\n", completed);

    printf("INST Total: %x\n", total);

    if (completed != 0) {

        printf("INST Avg: %x\n", total / completed);
        printf("INST Min: %x\n", min);
        printf("INST Max: %x\n", max);
    }

    printf("Passed: %x\n", pass_count);
    printf("No_pass: %x\n", no_pass_count);

    if (no_pass_count == 0 &&
        completed == BENCH_ITERATIONS) {

        printf("BENCHMARK SUCCESS\n");

    } else {

        printf("BENCHMARK ERROR\n");
    }

    uart_write_flush();

    return no_pass_count;
}
