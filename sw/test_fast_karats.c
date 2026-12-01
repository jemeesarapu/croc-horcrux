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

/* ==========================================
 * Independent software reference
 *
 * 64-bit x 64-bit carryless multiplication
 * producing a 128-bit result.
 *
 * result[0] = least significant word
 * result[3] = most significant word
 * ========================================== */

static void karats_ref(
    uint32_t al,
    uint32_t ah,
    uint32_t bl,
    uint32_t bh,
    uint32_t result[4]
)
{
    uint32_t a[4] = {al, ah, 0, 0};

    result[0] = 0;
    result[1] = 0;
    result[2] = 0;
    result[3] = 0;

    for (uint32_t i = 0; i < 64; i++) {

        /* Check current multiplier bit */
        if (bl & 1U) {

            result[0] ^= a[0];
            result[1] ^= a[1];
            result[2] ^= a[2];
            result[3] ^= a[3];
        }

        /* Shift multiplier right */
        bl = (bl >> 1) | (bh << 31);
        bh >>= 1;

        /* Shift multiplicand left */
        a[3] = (a[3] << 1) | (a[2] >> 31);
        a[2] = (a[2] << 1) | (a[1] >> 31);
        a[1] = (a[1] << 1) | (a[0] >> 31);
        a[0] <<= 1;
    }
}

/* ==========================================
 * Verify one Karatsuba instruction
 * ========================================== */

static bool check(
    horcrux_opcode_t opcode,
    uint32_t a,
    uint32_t b,
    uint32_t expected
)
{
    uint32_t actual = 0;

    bool ok = horcrux_execute_fast(
        opcode,
        a,
        b,
        0,
        &actual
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

        if (!ok)
            printf("TIMEOUT\n");
    }

    return ok;
}

/* ==========================================
 * Verify complete four-instruction sequence
 * ========================================== */

static void test(
    uint32_t al,
    uint32_t ah,
    uint32_t bl,
    uint32_t bh
)
{
    uint32_t expected[4];

    karats_ref(al, ah, bl, bh, expected);

    /* Step 1: low-word multiplication */
    if (!check(
        HORCRUX_KARATS_1,
        al, bl,
        expected[0]
    ))
        goto recover;

    /* Step 2: high-word multiplication */
    if (!check(
        HORCRUX_KARATS_2,
        ah, bh,
        expected[3]
    ))
        goto recover;

    /* Step 3: first middle word */
    if (!check(
        HORCRUX_KARATS_3,
        al, bl,
        expected[1]
    ))
        goto recover;

    /* Step 4: second middle word */
    if (!check(
        HORCRUX_KARATS_4,
        0, 0,
        expected[2]
    ))
        goto recover;

    return;

recover:

    /* Recover from an incomplete sequence */
    horcrux_reset();
}

/* ==========================================
 * Verify software reset clears internal state
 * ========================================== */

static void test_reset(void)
{
    horcrux_reset();

    /* Populate internal Karatsuba registers */
    if (!check(
        HORCRUX_KARATS_1,
        0x80000000,
        0x80000001,
        0x80000000
    ))
        goto recover;

    if (!check(
        HORCRUX_KARATS_2,
        3,
        5,
        0
    ))
        goto recover;

    /* Verify nonzero retained state */
    if (!check(
        HORCRUX_KARATS_4,
        0,
        0,
        0xC000000F
    ))
        goto recover;

    /* Clear internal state */
    horcrux_reset();

    /* Previously retained result must be zero */
    check(
        HORCRUX_KARATS_4,
        0,
        0,
        0
    );

recover:

    horcrux_reset();
}

/* ==========================================
 * Main
 * ========================================== */

int main(void)
{
    uart_init();
    horcrux_reset();

    printf("KARATSUBA TEST\n");

    /* Zero operands */
    test(0, 0, 0, 0);

    test(
        0xFFFFFFFF, 0xFFFFFFFF,
        0, 0
    );

    test(
        0, 0,
        0xFFFFFFFF, 0xFFFFFFFF
    );

    /* Multiplication by one */
    test(
        0x12345678, 0xABCDEF01,
        1, 0
    );

    test(
        1, 0,
        0x12345678, 0xABCDEF01
    );

    /* Low-word only */
    test(
        0xFFFFFFFF, 0,
        0xFFFFFFFF, 0
    );

    /* High-word only */
    test(
        0, 0xFFFFFFFF,
        0, 0xFFFFFFFF
    );

    /* Cross-word multiplication */
    test(
        0xFFFFFFFF, 0,
        0, 0xFFFFFFFF
    );

    test(
        0, 0xFFFFFFFF,
        0xFFFFFFFF, 0
    );

    /* Highest possible product bit */
    test(
        0, 0x80000000,
        0, 0x80000000
    );

    /* Maximum operand patterns */
    test(
        0xFFFFFFFF, 0xFFFFFFFF,
        0xFFFFFFFF, 0xFFFFFFFF
    );

    /* Alternating bit patterns */
    test(
        0xAAAAAAAA, 0x55555555,
        0x55555555, 0xAAAAAAAA
    );

    /* General directed test */
    test(
        0x12345678, 0xABCDEF01,
        0x87654321, 0xFEDCBA98
    );

    /* Randomized complete sequences */
    for (unsigned int i = 0; i < NUM_RANDOM_TESTS; i++) {

        uint32_t al = random32();
        uint32_t ah = random32();
        uint32_t bl = random32();
        uint32_t bh = random32();

        test(al, ah, bl, bh);
    }

    /* Internal state reset verification */
    test_reset();

    /* Verify normal operation after reset */
    test(
        0x12345678, 0xABCDEF01,
        0x87654321, 0xFEDCBA98
    );

    printf("Total:  0x%x\n", passed + no_pass);
    printf("Passed: 0x%x\n", passed);

    if (no_pass == 0) {
        printf("KARATSUBA SUCCESS\n");
    } else {
        printf("No_pass: 0x%x\n", no_pass);
        printf("KARATSUBA ERROR\n");
    }

    uart_write_flush();

    return no_pass != 0;
}
