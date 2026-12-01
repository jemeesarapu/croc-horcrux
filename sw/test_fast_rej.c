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

/* Lightweight pseudo-random number generator */
static uint32_t random32(void)
{
    rng_state ^= rng_state << 13;
    rng_state ^= rng_state >> 17;
    rng_state ^= rng_state << 5;

    return rng_state;
}

/* Software reference */
static uint32_t rej_ref(
    uint32_t a,
    uint32_t b,
    uint32_t c
)
{
    return (a & 0xFF)
         | ((b & 0xFF) << 8)
         | ((c & 0x7F) << 16);
}

/* Compare hardware and software */
static void test(
    uint32_t a,
    uint32_t b,
    uint32_t c
)
{
    uint32_t expected = rej_ref(a, b, c);
    uint32_t actual = 0;

    bool ok = horcrux_execute_fast(
        HORCRUX_REJ_UNIFORM,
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

    printf("REJECTION SAMPLING TEST\n");

    /* Directed tests */
    test(0, 0, 0);
    test(0xFF, 0xFF, 0xFF);
    test(0x11, 0x22, 0x33);
    test(0xFFFFFFFF, 0xFFFFFFFF, 0xFFFFFFFF);
    test(0, 0, 0x80);
    test(0, 0, 0x7F);
    test(0x100, 0x100, 0x100);
    test(0xAA, 0xBB, 0xCC);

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
        printf("REJ SUCCESS\n");
    } else {
        printf("No_pass: 0x%x\n", no_pass);
        printf("REJ ERROR\n");
    }

    uart_write_flush();

    return no_pass != 0;
}
