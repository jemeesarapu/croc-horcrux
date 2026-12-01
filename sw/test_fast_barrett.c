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

/* Kyber software reference */
static uint32_t barrett_k_ref(uint32_t a)
{
    return a % Q_KYBER;
}

/* Dilithium software reference */
static int32_t barrett_d_ref(int32_t a)
{
    int32_t t = (a + (1 << 22)) >> 23;
    int32_t r = a - t * Q_DILITHIUM;

    if (r >= Q_DILITHIUM)
        r -= Q_DILITHIUM;

    return r;
}

static void check(
    horcrux_opcode_t opcode,
    uint32_t a,
    uint32_t expected
)
{
    uint32_t actual = 0;

    bool ok = horcrux_execute_fast(
        opcode, a, 0, 0, &actual
    );

    if (ok && actual == expected) {
        passed++;
    } else {
        no_pass++;

        printf("NO_PASS\n");
        printf("OP:  0x%x\n", (unsigned int)opcode);
        printf("A:   0x%x\n", a);
        printf("EXP: 0x%x\n", expected);
        printf("ACT: 0x%x\n", actual);

        if (!ok) {
            printf("TIMEOUT\n");
            horcrux_reset();
        }
    }
}

static void test_k(uint32_t a)
{
    check(
        HORCRUX_BARRETT_K,
        a,
        barrett_k_ref(a)
    );
}

static void test_d(int32_t a)
{
    check(
        HORCRUX_BARRETT_D,
        (uint32_t)a,
        (uint32_t)barrett_d_ref(a)
    );
}

int main(void)
{
    uart_init();
    horcrux_reset();

    printf("BARRETT REDUCTION TEST\n");

    /* Kyber directed tests */
    test_k(0);
    test_k(1);
    test_k(Q_KYBER - 1);
    test_k(Q_KYBER);
    test_k(Q_KYBER + 1);
    test_k(2 * Q_KYBER - 1);
    test_k(2 * Q_KYBER);
    test_k(2 * Q_KYBER + 1);
    test_k(32766);
    test_k(32767);

    /* Dilithium directed tests */
    test_d(0);
    test_d(1);
    test_d(-1);

    test_d(Q_DILITHIUM - 1);
    test_d(Q_DILITHIUM);
    test_d(Q_DILITHIUM + 1);

    test_d(-Q_DILITHIUM - 1);
    test_d(-Q_DILITHIUM);
    test_d(-Q_DILITHIUM + 1);

    /* Rounding boundaries */
    test_d((1 << 22) - 1);
    test_d(1 << 22);
    test_d((1 << 22) + 1);

    test_d(-(1 << 22) - 1);
    test_d(-(1 << 22));
    test_d(-(1 << 22) + 1);

    /* Randomized tests */
    for (unsigned int i = 0; i < NUM_RANDOM_TESTS; i++) {

        /* Kyber: 0 through 32767 */
        uint32_t a = random32() & 0x7FFF;

        /* Dilithium: signed, bounded input */
        int32_t b =
            (int32_t)(random32() & 0x3FFFFFFF)
            - 0x20000000;

        test_k(a);
        test_d(b);
    }

    printf("Total:  0x%x\n", passed + no_pass);
    printf("Passed: 0x%x\n", passed);

    if (no_pass == 0) {
        printf("BARRETT SUCCESS\n");
    } else {
        printf("No_pass: 0x%x\n", no_pass);
        printf("BARRETT ERROR\n");
    }

    uart_write_flush();

    return no_pass != 0;
}
