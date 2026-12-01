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

/* Software reference: 64-bit rotate using 32-bit words */
static void rol_ref(
    uint32_t low,
    uint32_t high,
    uint32_t shift,
    uint32_t *result_low,
    uint32_t *result_high
)
{
    shift &= 63;

    if (shift >= 32) {
        uint32_t temp = low;
        low = high;
        high = temp;

        shift -= 32;
    }

    if (shift == 0) {
        *result_low = low;
        *result_high = high;
    } else {
        *result_low =
            (low << shift) | (high >> (32 - shift));

        *result_high =
            (high << shift) | (low >> (32 - shift));
    }
}

static void check(
    horcrux_opcode_t opcode,
    uint32_t a,
    uint32_t b,
    uint32_t shift,
    uint32_t expected
)
{
    uint32_t actual = 0;

    bool ok = horcrux_execute_fast(
        opcode,
        a, b, shift, &actual
    );

    if (ok && actual == expected) {
        passed++;
    } else {
        no_pass++;

        printf("NO_PASS\n");
        printf("OP:  0x%x\n", (unsigned int)opcode);
        printf("A:   0x%x\n", a);
        printf("B:   0x%x\n", b);
        printf("SH:  0x%x\n", shift);
        printf("EXP: 0x%x\n", expected);
        printf("ACT: 0x%x\n", actual);

        if (!ok) {
            printf("TIMEOUT\n");
            horcrux_reset();
        }
    }
}

static void test(
    uint32_t low,
    uint32_t high,
    uint32_t shift
)
{
    uint32_t expected_low;
    uint32_t expected_high;

    rol_ref(
        low, high, shift,
        &expected_low,
        &expected_high
    );

    check(
        HORCRUX_KECCAK_ROL32_H,
        low, high, shift,
        expected_high
    );

    check(
        HORCRUX_KECCAK_ROL32_L,
        low, high, shift,
        expected_low
    );
}

int main(void)
{
    uart_init();
    horcrux_reset();

    printf("KECCAK ROTATION TEST\n");

    /* Test every valid rotation offset */
    for (uint32_t shift = 0; shift < 64; shift++) {
        test(0x12345678, 0xABCDEF01, shift);
    }

    /* Directed boundary tests */
    test(0, 0, 0);
    test(0xFFFFFFFF, 0xFFFFFFFF, 31);
    test(0x80000000, 0, 1);
    test(0, 0x80000000, 1);
    test(1, 0, 32);
    test(0, 1, 32);
    test(1, 0, 63);
    test(0, 1, 63);

    /* Randomized tests */
    for (unsigned int i = 0; i < NUM_RANDOM_TESTS; i++) {
        uint32_t low = random32();
        uint32_t high = random32();
        uint32_t shift = random32() & 63;

        test(low, high, shift);
    }

    printf("Total:  0x%x\n", passed + no_pass);
    printf("Passed: 0x%x\n", passed);

    if (no_pass == 0) {
        printf("KECCAK ROTATION SUCCESS\n");
    } else {
        printf("No_pass: 0x%x\n", no_pass);
        printf("KECCAK ROTATION ERROR\n");
    }

    uart_write_flush();

    return no_pass != 0;
}
