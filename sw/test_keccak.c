#include <stdint.h>
#include <stdbool.h>
#include "horcrux.h"
#include "uart.h"
#include "print.h"

static uint32_t pass_count = 0;
static uint32_t no_pass_count = 0;

static uint32_t state[50];

/* ==========================================
 * Keccak-f[1600] known-answer test
 *
 * Input: 1600 zero bits
 *
 * Each 64-bit lane is stored as:
 *     low 32 bits, high 32 bits
 * ========================================== */

static const uint32_t expected[50] = {
    0x40E1DDE7U, 0xF1258F79U,
    0x33C0478AU, 0x84D5CCF9U,
    0xA65AA9EEU, 0xD598261EU,
    0x6F80494DU, 0xBD154730U,
    0x6253D057U, 0x8B284E05U,
    0x7F8E6FD4U, 0xFF97A42DU,
    0xA44647C4U, 0x90FEE5A0U,
    0xD6192E76U, 0x8C5BDA0CU,
    0x1B19059CU, 0xAD30A6F7U,
    0xD08FFC64U, 0x30935AB7U,
    0x2317D635U, 0xEB5AA93FU,
    0x0D712103U, 0xA9A6E626U,
    0xDBCF555FU, 0x81A57C16U,
    0x0347C826U, 0x43B831CDU,
    0x11A5569FU, 0x01F22F1AU,
    0x21D9AE61U, 0x05E5635AU,
    0x8CC970F2U, 0x64BEFEF2U,
    0x7BC46611U, 0x61367095U,
    0x4FD00ECBU, 0xB87C5A55U,
    0x1CCF32C8U, 0x8C3EE88AU,
    0xAE3A2614U, 0x940C7922U,
    0xA2C509E4U, 0x1841F924U,
    0xE70465C2U, 0x16F53526U,
    0x7F30A13BU, 0x75F644E9U,
    0x5CECA249U, 0xEAF1FF7BU
};

static void check(bool condition, uint32_t id)
{
    if (condition) {
        pass_count++;
    } else {
        no_pass_count++;
        printf("No_pass: %x\n", id);
    }
}

static void clear_state(void)
{
    for (uint32_t i = 0; i < 50; i++) {
        state[i] = 0;
    }
}

static void compare_state(uint32_t id)
{
    for (uint32_t i = 0; i < 50; i++) {

        if (state[i] == expected[i]) {

            pass_count++;

        } else {

            no_pass_count++;

            printf("No_pass: %x\n", id + i);
            printf("Expected: %x\n", expected[i]);
            printf("Received: %x\n", state[i]);
        }
    }
}

int main(void)
{
    uart_init();

    printf("KECCAK PERMUTATION TEST\n");

    /* ======================================
     * Test 1: Complete driver operation
     * ====================================== */

    horcrux_reset();

    clear_state();

    check(horcrux_keccak_permute(state), 0x100);

    compare_state(0x110);

    check(horcrux_is_done(), 0x150);
    check(!horcrux_is_busy(), 0x151);
    check(HORCRUX_RESULT == 0, 0x152);

    /* ======================================
     * Test 2: Separate load/start/read
     *
     * No reset between Test 1 and Test 2.
     * Verify that the previous sticky DONE
     * does not cause premature completion.
     * ====================================== */

    clear_state();

    check(horcrux_keccak_load(state), 0x200);

    horcrux_start(HORCRUX_KECCAK_PERM);

    uint32_t status = HORCRUX_STATUS;

    check((status & HORCRUX_STATUS_BUSY) != 0,
          0x201);

    check((status & HORCRUX_STATUS_DONE) == 0,
          0x202);

    check(horcrux_wait_done(), 0x203);

    check(horcrux_keccak_read(state), 0x204);

    compare_state(0x210);

    /* ======================================
     * Test 3: Consecutive permutations
     *
     * Permute the existing hardware state
     * without loading it again.
     * ====================================== */

    horcrux_start(HORCRUX_KECCAK_PERM);

    check(horcrux_wait_done(), 0x300);

    check(horcrux_keccak_read(state), 0x301);

    bool changed = false;

    for (uint32_t i = 0; i < 50; i++) {

        if (state[i] != expected[i]) {
            changed = true;
        }
    }

    check(changed, 0x302);

    /*
     * Execute the same second permutation
     * again, starting from the first KAT.
     * Compare against the persistent result.
     */

    check(horcrux_keccak_load(expected), 0x303);

    horcrux_start(HORCRUX_KECCAK_PERM);

    check(horcrux_wait_done(), 0x304);

    HORCRUX_KECCAK_ADDR = 0;

    for (uint32_t i = 0; i < 50; i++) {

        check(HORCRUX_KECCAK_DATA == state[i],
              0x310 + i);
    }

    /* ======================================
     * Test 4: BUSY state write protection
     * ====================================== */

    horcrux_reset();

    clear_state();

    check(horcrux_keccak_load(state), 0x400);

    HORCRUX_KECCAK_ADDR = 7;

    /*
     * Direct MMIO launch minimizes CPU
     * overhead before the protected write.
     */

    HORCRUX_CTRL =
        (HORCRUX_KECCAK_PERM <<
         HORCRUX_CTRL_OP_SHIFT)
        | HORCRUX_CTRL_START;

    HORCRUX_KECCAK_DATA = 0xDEADBEEFU;

    check(horcrux_wait_done(), 0x401);

    check(HORCRUX_KECCAK_ADDR == 7, 0x402);

    check(horcrux_keccak_read(state), 0x403);

    compare_state(0x410);

    /* ======================================
     * Test 5: Soft reset during permutation
     * ====================================== */

    HORCRUX_KECCAK_ADDR = 15;

    HORCRUX_CTRL =
        (HORCRUX_KECCAK_PERM <<
         HORCRUX_CTRL_OP_SHIFT)
        | HORCRUX_CTRL_START;

    HORCRUX_CTRL = HORCRUX_CTRL_SRST;

    check(HORCRUX_STATUS == 0, 0x500);
    check(HORCRUX_KECCAK_ADDR == 0, 0x501);

    for (uint32_t i = 0; i < 50; i++) {

        check(HORCRUX_KECCAK_DATA == 0,
              0x510 + i);
    }

    check(HORCRUX_STATUS == 0, 0x550);

    /* ======================================
     * Test 6: Restart after soft reset
     * ====================================== */

    clear_state();

    check(horcrux_keccak_permute(state), 0x600);

    compare_state(0x610);

    /* ======================================
     * Test 7: Original instruction
     * compatibility
     *
     * Execute BCOP32 after Keccak.
     * ====================================== */

    uint32_t a = 0x12345678U;
    uint32_t b = 0xAAAAAAAAU;
    uint32_t c = 0x55555555U;

    uint32_t result = 0;

    check(horcrux_execute(
              HORCRUX_BCOP32,
              a, b, c, &result),
          0x700);

    check(result == (a ^ (~b & c)), 0x701);

    /*
     * Original instructions must not
     * modify the Keccak state.
     */

    check(horcrux_keccak_read(state), 0x702);

    compare_state(0x710);

    /* ======================================
     * Test 8: Return to Keccak after BCOP32
     * ====================================== */

    clear_state();

    check(horcrux_keccak_permute(state), 0x800);

    compare_state(0x810);

    /* ======================================
     * Summary
     * ====================================== */

    printf("Total: %x\n",
           pass_count + no_pass_count);

    printf("Passed: %x\n", pass_count);
    printf("No_pass: %x\n", no_pass_count);

    if (no_pass_count == 0) {

        printf("KECCAK PERMUTATION TEST SUCCESS\n");

    } else {

        printf("KECCAK PERMUTATION TEST ERROR\n");
    }

    return no_pass_count;
}
