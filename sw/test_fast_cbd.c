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
 * Population count
 * ========================================== */

static uint32_t popcount(uint32_t value)
{
    uint32_t count = 0;

    while (value) {
        count += value & 1;
        value >>= 1;
    }

    return count;
}

/* ==========================================
 * Hardware input preprocessing
 * ========================================== */

static uint32_t preprocess(
    uint32_t raw,
    uint32_t eta
)
{
    uint32_t mask = (1U << eta) - 1;
    uint32_t packed = 0;

    for (uint32_t i = 0; i + eta <= 32; i += eta) {

        uint32_t group = (raw >> i) & mask;

        packed |= popcount(group) << i;
    }

    return packed;
}

/* ==========================================
 * Independent software reference
 * ========================================== */

static int32_t cbd_ref(
    uint32_t raw,
    uint32_t eta,
    uint32_t index
)
{
    uint32_t offset = 2 * eta * index;

    int32_t result = 0;

    for (uint32_t i = 0; i < eta; i++) {

        result += (raw >> (offset + i)) & 1;

        result -=
            (raw >> (offset + eta + i)) & 1;
    }

    return result;
}

/* ==========================================
 * Verify one CBD family
 * ========================================== */

static void test(
    uint32_t raw,
    uint32_t eta
)
{
    uint32_t packed = preprocess(raw, eta);

    uint32_t count;
    horcrux_opcode_t base_opcode;

    if (eta == 3) {
        count = 4;
        base_opcode = HORCRUX_CBD3_1;
    } else {
        count = 8;
        base_opcode = HORCRUX_CBD2_1;
    }

    for (uint32_t i = 0; i < count; i++) {

        horcrux_opcode_t opcode =
            (horcrux_opcode_t)(base_opcode + i);

        uint32_t expected =
            (uint32_t)cbd_ref(raw, eta, i);

        uint32_t actual = 0;

        bool ok = horcrux_execute_fast(
            opcode,
            packed,
            0,
            0,
            &actual
        );

        if (ok && actual == expected) {

            passed++;

        } else {

            no_pass++;

            printf("NO_PASS\n");
            printf("OP:  0x%x\n", (unsigned int)opcode);
            printf("RAW: 0x%x\n", raw);
            printf("IN:  0x%x\n", packed);
            printf("EXP: 0x%x\n", expected);
            printf("ACT: 0x%x\n", actual);

            if (!ok) {
                printf("TIMEOUT\n");
                horcrux_reset();
            }
        }
    }
}

/* ==========================================
 * Main
 * ========================================== */

int main(void)
{
    uart_init();
    horcrux_reset();

    printf("CBD TEST\n");

    /* CBD3 directed tests */
    test(0x00000000, 3);
    test(0xFFFFFFFF, 3);
    test(0x001C71C7, 3);
    test(0x00E38E38, 3);
    test(0xAAAAAAAA, 3);
    test(0x55555555, 3);
    test(0x12345678, 3);
    test(0x87654321, 3);

    /* CBD2 directed tests */
    test(0x00000000, 2);
    test(0xFFFFFFFF, 2);
    test(0x33333333, 2);
    test(0xCCCCCCCC, 2);
    test(0xAAAAAAAA, 2);
    test(0x55555555, 2);
    test(0x12345678, 2);
    test(0x87654321, 2);

    /* Randomized tests */
    for (unsigned int i = 0; i < NUM_RANDOM_TESTS; i++) {

        uint32_t raw3 = random32();
        uint32_t raw2 = random32();

        test(raw3, 3);
        test(raw2, 2);
    }

    printf("Total:  0x%x\n", passed + no_pass);
    printf("Passed: 0x%x\n", passed);

    if (no_pass == 0) {
        printf("CBD SUCCESS\n");
    } else {
        printf("No_pass: 0x%x\n", no_pass);
        printf("CBD ERROR\n");
    }

    uart_write_flush();

    return no_pass != 0;
}
