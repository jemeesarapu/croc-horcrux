#include <stdint.h>

#include "uart.h"
#include "print.h"
#include "config.h"
#include "benchmark.h"

int main(void)
{
    uart_init();

    printf("CYCLE COUNTER TEST\n");

    bench_enable();

    uint32_t start;
    uint32_t end;

    uint32_t overhead;
    uint32_t cycles10;
    uint32_t cycles100;
    uint32_t cycles1000;

    /* Measure counter reading overhead */
    overhead = bench_overhead();

    /* Measure 10 NOP instructions */
    start = bench_cycles();

    __asm__ volatile (
        ".rept 10\n"
        "nop\n"
        ".endr\n"
        :
        :
        : "memory"
    );

    end = bench_cycles();

    cycles10 = bench_elapsed(start, end);

    /* Measure 100 NOP instructions */
    start = bench_cycles();

    __asm__ volatile (
        ".rept 100\n"
        "nop\n"
        ".endr\n"
        :
        :
        : "memory"
    );

    end = bench_cycles();

    cycles100 = bench_elapsed(start, end);

    /*
     * Measure 1000 NOPs using a loop.
     * Avoid storing 1000 instructions in SRAM.
     */
    start = bench_cycles();

    for (uint32_t i = 0; i < 10; i++) {

        __asm__ volatile (
            ".rept 100\n"
            "nop\n"
            ".endr\n"
            :
            :
            : "memory"
        );
    }

    end = bench_cycles();

    cycles1000 = bench_elapsed(start, end);

    /* Print raw measurements */
    printf("\n--- RAW CYCLES ---\n");

    printf("Overhead:  0x%x\n", overhead);
    printf("10 NOPs:   0x%x\n", cycles10);
    printf("100 NOPs:  0x%x\n", cycles100);
    printf("1000 NOPs: 0x%x\n", cycles1000);

    /* Print overhead-adjusted measurements */
    printf("\n--- ADJUSTED CYCLES ---\n");

    printf("10 NOPs:   0x%x\n",
           cycles10 - overhead);

    printf("100 NOPs:  0x%x\n",
           cycles100 - overhead);

    printf("1000 NOPs: 0x%x\n",
           cycles1000 - overhead);

    /* Basic sanity check */
    uint32_t no_pass = 0;

    if (overhead == 0)
        no_pass++;

    if (cycles10 <= overhead)
        no_pass++;

    if (cycles100 <= cycles10)
        no_pass++;

    if (cycles1000 <= cycles100)
        no_pass++;

    if (no_pass == 0) {
        printf("COUNTER SUCCESS\n");
    } else {
        printf("No_pass: 0x%x\n", no_pass);
        printf("COUNTER ERROR\n");
    }

    uart_write_flush();

    return no_pass != 0;
}
