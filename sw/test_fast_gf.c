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

/* Software reference: carryless partial multiplication */
static uint32_t gf_ref(
    uint32_t a,
    uint32_t b,
    uint32_t index
)
{
    uint32_t digit = (a >> (2 * index)) & 3;
    uint32_t operand = b & 0x7F;
    uint32_t result = 0;

    for (uint32_t i = 0; i < 2; i++) {
        if (digit & (1U << i))
            result ^= operand << i;
    }

    return result;
}

static void test(uint32_t a, uint32_t b)
{
    for (uint32_t i = 0; i < 4; i++) {

        horcrux_opcode_t opcode =
            (horcrux_opcode_t)(HORCRUX_GF_MUL_1 + i);

        uint32_t expected = gf_ref(a, b, i);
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
}

int main(void)
{
    uart_init();
    horcrux_reset();

    printf("GF CARRYLESS MULTIPLICATION TEST\n");

    /* Directed tests */
    test(0, 0);
    test(0xFF, 0);
    test(0, 0x7F);
    test(0xFF, 0x7F);

    /* Exercise all four possible two-bit digits */
    test(0x00, 0x53);
    test(0x55, 0x53);
    test(0xAA, 0x53);
    test(0xFF, 0x53);

    /* Check operand masking */
    test(0xFFFFFFFF, 0xFFFFFFFF);
    test(0x100, 0x80);
    test(0xFF, 0x80);
    test(0xE4, 0x7F);

    /* Randomized tests */
    for (unsigned int i = 0; i < NUM_RANDOM_TESTS; i++) {
        uint32_t a = random32();
        uint32_t b = random32();

        test(a, b);
    }

    printf("Total:  0x%x\n", passed + no_pass);
    printf("Passed: 0x%x\n", passed);

    if (no_pass == 0) {
        printf("GF SUCCESS\n");
    } else {
        printf("No_pass: 0x%x\n", no_pass);
        printf("GF ERROR\n");
    }

    uart_write_flush();

    return no_pass != 0;
}
