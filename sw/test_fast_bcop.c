#include <stdint.h>
#include <stdbool.h>

#include "uart.h"
#include "print.h"
#include "config.h"
#include "horcrux_fast_dispatch.h"

#define NUM_RANDOM_TESTS 100

static unsigned int passed = 0;
static unsigned int no_pass = 0;

static uint32_t rng_state = 0x12345678;

static uint32_t random32(void)
{
    rng_state ^= rng_state << 13;
    rng_state ^= rng_state >> 17;
    rng_state ^= rng_state << 5;

    return rng_state;
}

/* Software reference */
static uint32_t bcop_ref(
    uint32_t a,
    uint32_t b,
    uint32_t c
)
{
    return a ^ (~b & c);
}

static void test(
    uint32_t a,
    uint32_t b,
    uint32_t c
)
{
    uint32_t expected = bcop_ref(a, b, c);
    uint32_t actual = 0;

    bool ok = horcrux_execute_fast(
        HORCRUX_BCOP32,
        a, b, c, &actual
    );

    if (ok && actual == expected) {
        passed++;
    } else {
        no_pass++;

        printf("NO_PASS\n");
        printf("A:   0x%x\n", a);
        printf("B:   0x%x\n", b);
        printf("C:   0x%x\n", c);
        printf("EXP: 0x%x\n", expected);
        printf("ACT: 0x%x\n", actual);

        if (!ok) {
            printf("TIMEOUT\n");
            horcrux_reset();
        }
    }
}

int main(void)
{
    uart_init();
    horcrux_reset();

    printf("BCOP32 TEST\n");

    /* All eight possible single-bit combinations */
    for (uint32_t i = 0; i < 8; i++) {
        uint32_t a = (i & 1) ? 0xFFFFFFFF : 0;
        uint32_t b = (i & 2) ? 0xFFFFFFFF : 0;
        uint32_t c = (i & 4) ? 0xFFFFFFFF : 0;

        test(a, b, c);
    }

    /* Directed bit-pattern tests */
    test(0xAAAAAAAA, 0x55555555, 0xFFFFFFFF);
    test(0x55555555, 0xAAAAAAAA, 0xFFFFFFFF);
    test(0x12345678, 0xABCDEF01, 0x87654321);
    test(0x80000000, 0, 0x80000000);

    /* Randomized tests */
    for (unsigned int i = 0; i < NUM_RANDOM_TESTS; i++) {
        uint32_t a = random32();
        uint32_t b = random32();
        uint32_t c = random32();

        test(a, b, c);
    }

    printf("Total:  0x%x\n", passed + no_pass);
    printf("Passed: 0x%x\n", passed);

    if (no_pass == 0) {
        printf("BCOP32 SUCCESS\n");
    } else {
        printf("No_pass: 0x%x\n", no_pass);
        printf("BCOP32 ERROR\n");
    }

    uart_write_flush();

    return no_pass != 0;
}
