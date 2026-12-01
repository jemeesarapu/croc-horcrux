#include <stdint.h>
#include <stdbool.h>

#include "uart.h"
#include "print.h"
#include "config.h"
#include "horcrux.h"

static unsigned int passed = 0;
static unsigned int no_pass = 0;

static void check(bool condition, unsigned int id)
{
    if (condition) {
        passed++;
    } else {
        no_pass++;
	printf("Test 0x%x: NO_PASS\n", id);
    }
}

int main(void)
{
    uart_init();

    printf("HORCRUX MMIO TEST\n");

    uint32_t result = 0;
    uint32_t ctrl;
    bool ok;

    /* 1-3: Hardware reset */
    check(HORCRUX_CTRL == 0, 1);
    check(HORCRUX_STATUS == 0, 2);
    check(HORCRUX_RESULT == 0, 3);

    /* 4-5: CTRL write without START */
    ctrl = (uint32_t)HORCRUX_REJ_UNIFORM << 8;
    HORCRUX_CTRL = ctrl;

    check(HORCRUX_CTRL == ctrl, 4);
    check(HORCRUX_STATUS == 0, 5);

    /* 6-9: Operand registers */
    horcrux_write_operands(0x11, 0x22, 0x33);

    check(HORCRUX_RS1 == 0, 6);
    check(HORCRUX_RS2 == 0, 7);
    check(HORCRUX_RS3 == 0, 8);
    check(HORCRUX_STATUS == 0, 9);

    /* 10-13: Execute operation */
    horcrux_start(HORCRUX_REJ_UNIFORM);

    ok = horcrux_wait_done();

    check(ok, 10);
    check(HORCRUX_STATUS == HORCRUX_STATUS_DONE, 11);
    check(HORCRUX_RESULT == 0x00332211, 12);
    check(HORCRUX_CTRL == ctrl, 13);

    /* 14-15: Result retention */
    horcrux_write_operands(0x44, 0x55, 0x66);

    check(HORCRUX_RESULT == 0x00332211, 14);
    check(HORCRUX_STATUS == HORCRUX_STATUS_DONE, 15);

    /* 16-17: Read-only registers */
    HORCRUX_STATUS = 0xFFFFFFFF;
    HORCRUX_RESULT = 0xFFFFFFFF;

    check(HORCRUX_STATUS == HORCRUX_STATUS_DONE, 16);
    check(HORCRUX_RESULT == 0x00332211, 17);

    /* 18-20: Software reset */
    horcrux_reset();

    check(HORCRUX_STATUS == 0, 18);
    check(HORCRUX_RESULT == 0, 19);
    check(HORCRUX_CTRL == ctrl, 20);

    /* 21: Restart after reset */
    ok = horcrux_execute(
        HORCRUX_REJ_UNIFORM,
        0x44, 0x55, 0x66, &result
    );

    check(ok && result == 0x00665544, 21);

    /* 22: Consecutive operation */
    ok = horcrux_execute(
        HORCRUX_REJ_UNIFORM,
        0xAA, 0xBB, 0xCC, &result
    );

    check(ok && result == 0x004CBBAA, 22);

    /* Verification summary */
/* Verification summary */
printf("--- MMIO SUMMARY (HEX) ---\n");
printf("Total:   0x%x\n", passed + no_pass);
printf("Passed:  0x%x\n", passed);
printf("No_pass: 0x%x\n", no_pass);

if (no_pass == 0)
    printf("MMIO VERIFICATION SUCCESS\n");
else
    printf("MMIO VERIFICATION ERROR\n");

uart_write_flush();

return no_pass != 0;
   
}
