#include "horcrux.h"

/* ==========================================
 * Software Reset
 * ========================================== */

void horcrux_reset(void)
{
    HORCRUX_CTRL = HORCRUX_CTRL_SRST;
}

/* ==========================================
 * Status Functions
 * ========================================== */

uint32_t horcrux_get_status(void)
{
    return HORCRUX_STATUS;
}

bool horcrux_is_busy(void)
{
    return (HORCRUX_STATUS & HORCRUX_STATUS_BUSY) != 0;
}

bool horcrux_is_done(void)
{
    return (HORCRUX_STATUS & HORCRUX_STATUS_DONE) != 0;
}

/* ==========================================
 * Operand Write
 * ========================================== */

void horcrux_write_operands(
    uint32_t a,
    uint32_t b,
    uint32_t c
)
{
    HORCRUX_RS1 = a;
    HORCRUX_RS2 = b;
    HORCRUX_RS3 = c;
}

/* ==========================================
 * Start Operation
 * ========================================== */

void horcrux_start(horcrux_opcode_t opcode)
{
    HORCRUX_CTRL =
        (((uint32_t)opcode << HORCRUX_CTRL_OP_SHIFT)
         & HORCRUX_CTRL_OP_MASK)
        | HORCRUX_CTRL_START;
}

/* ==========================================
 * Wait for Completion
 * ========================================== */

bool horcrux_wait_done(void)
{
    for (uint32_t i = 0; i < HORCRUX_TIMEOUT; i++) {

        uint32_t status = HORCRUX_STATUS;

        if ((status & HORCRUX_STATUS_DONE) &&
            !(status & HORCRUX_STATUS_BUSY)) {

            return true;
        }
    }

    return false;
}

/* ==========================================
 * Read Result
 * ========================================== */

uint32_t horcrux_read_result(void)
{
    return HORCRUX_RESULT;
}

/* ==========================================
 * Complete HORCRUX Operation
 * ========================================== */

bool horcrux_execute(
    horcrux_opcode_t opcode,
    uint32_t a,
    uint32_t b,
    uint32_t c,
    uint32_t *result
)
{
    if (result == 0) {
        return false;
    }

    if (horcrux_is_busy()) {
        return false;
    }

    horcrux_write_operands(a, b, c);

    horcrux_start(opcode);

    if (!horcrux_wait_done()) {
        return false;
    }

    *result = horcrux_read_result();

    return true;
}
