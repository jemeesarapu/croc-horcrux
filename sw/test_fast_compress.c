#include <stdint.h>
#include <stdbool.h>

#include "uart.h"
#include "print.h"
#include "config.h"
#include "horcrux_fast_dispatch.h"

#define Q_KYBER 3329

#define EXHAUSTIVE_TEST 1
#define NUM_RANDOM_TESTS 100

#define EXHAUSTIVE_TEST 0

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

/* ==========================================
 * Mathematical compression reference
 * ========================================== */

static uint32_t compress_ref(
    int32_t a,
    uint32_t bits
)
{
    /* Normalize negative coefficients */
    if (a < 0)
        a += Q_KYBER;

    uint32_t u = (uint32_t)a;

    uint32_t result =
        ((u << bits) + Q_KYBER / 2) / Q_KYBER;

    return result & ((1U << bits) - 1);
}

/* ==========================================
 * Verify individual compression instruction
 * ========================================== */

static void check(
    horcrux_opcode_t opcode,
    int32_t a,
    uint32_t bits
)
{
    uint32_t expected = compress_ref(a, bits);
    uint32_t actual = 0;

    bool ok = horcrux_execute_fast(
        opcode,
        (uint32_t)a,
        0,
        0,
        &actual
    );

    if (ok && actual == expected) {

        passed++;

    } else {

        no_pass++;

        /* Limit UART output if many errors occur */
        if (no_pass <= 10) {

            printf("NO_PASS\n");
            printf("OP:  0x%x\n", (unsigned int)opcode);
            printf("A:   0x%x\n", (uint32_t)a);
            printf("EXP: 0x%x\n", expected);
            printf("ACT: 0x%x\n", actual);
        }

        if (!ok)
            horcrux_reset();
    }
}

/* ==========================================
 * Verify all four compression instructions
 * ========================================== */

static void test(int32_t a)
{
    check(HORCRUX_COMPRESS1, a, 4);
    check(HORCRUX_COMPRESS2, a, 5);
    check(HORCRUX_COMPRESS3, a, 10);
    check(HORCRUX_COMPRESS4, a, 11);
}

/* ==========================================
 * Main
 * ========================================== */

int main(void)
{
    uart_init();
    horcrux_reset();

    printf("COMPRESSION TEST\n");

    /* Directed positive coefficients */
    test(0);
    test(1);
    test(2);
    test(Q_KYBER / 2);
    test(Q_KYBER / 2 + 1);
    test(Q_KYBER - 2);
    test(Q_KYBER - 1);

    /* Directed negative coefficients */
    test(-1);
    test(-2);
    test(-(Q_KYBER / 2));
    test(-(Q_KYBER - 1));
    test(-Q_KYBER);

#if EXHAUSTIVE_TEST

    printf("EXHAUSTIVE TEST START\n");

    for (int32_t a = 0; a < Q_KYBER; a++) {
        test(a);
    }

    printf("EXHAUSTIVE TEST COMPLETE\n");

#else

    /* Quick randomized positive tests */
    for (unsigned int i = 0; i < NUM_RANDOM_TESTS; i++) {

        int32_t a =
            (int32_t)(random32() % Q_KYBER);

        test(a);
    }

#endif

    /* Randomized negative coefficients */
    for (unsigned int i = 0; i < NUM_RANDOM_TESTS; i++) {

        int32_t a =
            -(int32_t)(random32() % Q_KYBER);

        test(a);
    }

    printf("Total:  0x%x\n", passed + no_pass);
    printf("Passed: 0x%x\n", passed);

    if (no_pass == 0) {
        printf("COMPRESSION SUCCESS\n");
    } else {
        printf("No_pass: 0x%x\n", no_pass);
        printf("COMPRESSION ERROR\n");
    }

    uart_write_flush();

    return no_pass != 0;
}
