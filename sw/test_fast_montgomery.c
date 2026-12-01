#include <stdint.h>
#include <stdbool.h>

#include "uart.h"
#include "print.h"
#include "config.h"
#include "horcrux_fast_dispatch.h"

#define NUM_RANDOM_TESTS 100

#define Q_KYBER     3329
#define Q_DILITHIUM 8380417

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

/* Kyber Montgomery reference */
static int32_t montg_k_ref(int32_t a)
{
    uint32_t lo = (uint32_t)a & 0xFFFF;

    /* Multiply by 62209 */
    uint32_t t32 =
          (lo << 15)
        + (lo << 14)
        + (lo << 13)
        + (lo << 12)
        + (lo << 9)
        + (lo << 8)
        + lo;

    uint16_t t = (uint16_t)t32;

    /* Multiply by 3329 */
    int32_t m =
          ((int32_t)t << 11)
        + ((int32_t)t << 10)
        + ((int32_t)t << 8)
        + (int32_t)t;

    return (int32_t)(int16_t)((a - m) >> 16);
}

/* Dilithium Montgomery reference */
static int32_t montg_d_ref(int64_t a)
{
    uint32_t lo = (uint32_t)a;

    /* Multiply by 58728449 */
    uint32_t t =
          (lo << 25)
        + (lo << 24)
        + (lo << 23)
        + (lo << 13)
        + lo;

    /* Multiply by 8380417 */
    int64_t m =
          ((int64_t)t << 23)
        - ((int64_t)t << 13)
        + (int64_t)t;

    return (int32_t)((a - m) >> 32);
}

static void check(
    horcrux_opcode_t opcode,
    uint32_t a,
    uint32_t b,
    uint32_t expected
)
{
    uint32_t actual = 0;

    bool ok = horcrux_execute_fast(
        opcode, a, b, 0, &actual
    );

    if (ok && actual == expected) {
        passed++;
    } else {
        no_pass++;

        printf("NO_PASS\n");
        printf("OP:  0x%x\n", (unsigned int)opcode);
        printf("A:   0x%x\n", a);
        printf("B:   0x%x\n", b);
        printf("EXP: 0x%x\n", expected);
        printf("ACT: 0x%x\n", actual);

        if (!ok) {
            printf("TIMEOUT\n");
            horcrux_reset();
        }
    }
}

static void test_k(int32_t a)
{
    check(
        HORCRUX_MONTG_K,
        (uint32_t)a,
        0,
        (uint32_t)montg_k_ref(a)
    );
}

static void test_d(int64_t a)
{
    uint64_t bits = (uint64_t)a;

    uint32_t low  = (uint32_t)bits;
    uint32_t high = (uint32_t)(bits >> 32);

    check(
        HORCRUX_MONTG_D,
        low,
        high,
        (uint32_t)montg_d_ref(a)
    );
}

int main(void)
{
    uart_init();
    horcrux_reset();

    printf("MONTGOMERY REDUCTION TEST\n");

    /* Kyber directed tests */
    test_k(0);
    test_k(1);
    test_k(-1);

    test_k(Q_KYBER);
    test_k(-Q_KYBER);

    test_k(Q_KYBER - 1);
    test_k(Q_KYBER + 1);

    test_k(65535);
    test_k(65536);
    test_k(-65536);

    test_k(1000000);
    test_k(-1000000);

    /* Dilithium directed tests */
    test_d(0);
    test_d(1);
    test_d(-1);

    test_d(Q_DILITHIUM);
    test_d(-Q_DILITHIUM);

    test_d(Q_DILITHIUM - 1);
    test_d(Q_DILITHIUM + 1);

    /* Exercise upper and lower operand words */
    test_d(0xFFFFFFFFLL);
    test_d(0x100000000LL);
    test_d(-0x100000000LL);

    test_d(0x123456789ABLL);
    test_d(-0x123456789ABLL);

    /* Randomized tests */
    for (unsigned int i = 0; i < NUM_RANDOM_TESTS; i++) {

        /* Bounded signed 32-bit Kyber input */
        int32_t a =
            (int32_t)(random32() & 0x0FFFFFFF)
            - 0x08000000;

        test_k(a);

        /* Bounded signed 48-bit Dilithium input */
        uint32_t low = random32();
        uint32_t high = random32() & 0xFFFF;

        int64_t b =
            (int64_t)(((uint64_t)high << 32) | low)
            - (1LL << 47);

        test_d(b);
    }

    printf("Total:  0x%x\n", passed + no_pass);
    printf("Passed: 0x%x\n", passed);

    if (no_pass == 0) {
        printf("MONTGOMERY SUCCESS\n");
    } else {
        printf("No_pass: 0x%x\n", no_pass);
        printf("MONTGOMERY ERROR\n");
    }

    uart_write_flush();

    return no_pass != 0;
}
