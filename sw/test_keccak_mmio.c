#include <stdint.h>
#include <stdbool.h>
#include "horcrux.h"
#include "uart.h"
#include "print.h"

static uint32_t pass_count = 0;
static uint32_t no_pass_count = 0;

static void check(bool condition, uint32_t id)
{
    if (condition) {
        pass_count++;
    } else {
        no_pass_count++;
        printf("No_pass: %x\n", id);
    }
}

int main(void)
{
    uart_init();

    printf("KECCAK MMIO TEST\n");

    /* ======================================
     * Test 1: Reset
     * ====================================== */

    horcrux_reset();

    check(HORCRUX_STATUS == 0, 0x100);
    check(HORCRUX_KECCAK_ADDR == 0, 0x101);

    for (uint32_t i = 0; i < 50; i++) {
        check(HORCRUX_KECCAK_DATA == 0, 0x110 + i);
    }

    check(HORCRUX_KECCAK_ADDR == 0, 0x150);

    /* ======================================
     * Test 2: Pointer write and read
     * ====================================== */

    for (uint32_t i = 0; i < 50; i++) {

        HORCRUX_KECCAK_ADDR = i;

        check(HORCRUX_KECCAK_ADDR == i,
              0x200 + i);
    }

    /* ======================================
     * Test 3: Invalid pointer addresses
     * ====================================== */

    HORCRUX_KECCAK_ADDR = 17;

    for (uint32_t i = 50; i < 64; i++) {

        HORCRUX_KECCAK_ADDR = i;

        check(HORCRUX_KECCAK_ADDR == 17,
              0x300 + i);
    }

    HORCRUX_KECCAK_ADDR = 0xFFFFFFFFU;

    check(HORCRUX_KECCAK_ADDR == 17, 0x350);

    HORCRUX_KECCAK_ADDR = 64;

    check(HORCRUX_KECCAK_ADDR == 17, 0x351);

    /* ======================================
     * Test 4: Auto-increment on write
     * ====================================== */

    HORCRUX_KECCAK_ADDR = 0;

    for (uint32_t i = 0; i < 50; i++) {

        HORCRUX_KECCAK_DATA =
            0xA5A50000U | i;

        check(HORCRUX_KECCAK_ADDR ==
              ((i == 49) ? 0 : i + 1),
              0x400 + i);
    }

    /* ======================================
     * Test 5: Auto-increment on read
     * ====================================== */

    HORCRUX_KECCAK_ADDR = 0;

    for (uint32_t i = 0; i < 50; i++) {

        uint32_t data = HORCRUX_KECCAK_DATA;

        check(data == (0xA5A50000U | i),
              0x500 + i);

        check(HORCRUX_KECCAK_ADDR ==
              ((i == 49) ? 0 : i + 1),
              0x550 + i);
    }

    /* ======================================
     * Test 6: Explicit wraparound
     * ====================================== */

    HORCRUX_KECCAK_ADDR = 49;

    HORCRUX_KECCAK_DATA = 0x12345678U;

    check(HORCRUX_KECCAK_ADDR == 0, 0x600);

    HORCRUX_KECCAK_DATA = 0xDEADBEEFU;

    check(HORCRUX_KECCAK_ADDR == 1, 0x601);

    HORCRUX_KECCAK_ADDR = 49;

    check(HORCRUX_KECCAK_DATA ==
          0x12345678U, 0x602);

    check(HORCRUX_KECCAK_ADDR == 0, 0x603);

    check(HORCRUX_KECCAK_DATA ==
          0xDEADBEEFU, 0x604);

    check(HORCRUX_KECCAK_ADDR == 1, 0x605);

    /* ======================================
     * Test 7: Pointer read has no side effect
     * ====================================== */

    HORCRUX_KECCAK_ADDR = 25;

    for (uint32_t i = 0; i < 10; i++) {

        check(HORCRUX_KECCAK_ADDR == 25,
              0x700 + i);
    }

    /* ======================================
     * Test 8: Driver load and read
     * ====================================== */

    uint32_t state[50];

    for (uint32_t i = 0; i < 50; i++) {
        state[i] = 0x87654321U ^ i;
    }

    check(horcrux_keccak_load(state), 0x800);

    check(HORCRUX_KECCAK_ADDR == 0, 0x801);

    for (uint32_t i = 0; i < 50; i++) {
        state[i] = 0;
    }

    check(horcrux_keccak_read(state), 0x802);

    for (uint32_t i = 0; i < 50; i++) {

        check(state[i] == (0x87654321U ^ i),
              0x810 + i);
    }

    check(HORCRUX_KECCAK_ADDR == 0, 0x850);

    /* ======================================
     * Test 9: Soft reset clears state
     * ====================================== */

    HORCRUX_KECCAK_ADDR = 37;

    horcrux_reset();

    check(HORCRUX_KECCAK_ADDR == 0, 0x900);
    check(HORCRUX_STATUS == 0, 0x901);

    for (uint32_t i = 0; i < 50; i++) {

        check(HORCRUX_KECCAK_DATA == 0,
              0x910 + i);
    }

    check(HORCRUX_KECCAK_ADDR == 0, 0x950);

    /* ======================================
     * Summary
     * ====================================== */

    printf("Total: %x\n",
           pass_count + no_pass_count);

    printf("Passed: %x\n", pass_count);
    printf("No_pass: %x\n", no_pass_count);

    if (no_pass_count == 0) {

        printf("KECCAK MMIO TEST SUCCESS\n");

    } else {

        printf("KECCAK MMIO TEST ERROR\n");
    }

    return no_pass_count;
}
