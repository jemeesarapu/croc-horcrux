#ifndef HORCRUX_FAST_H
#define HORCRUX_FAST_H

#include "horcrux.h"

#define HORCRUX_INLINE \
    static inline __attribute__((always_inline))

/* ==========================================
 * Start, wait and read result
 * ========================================== */

HORCRUX_INLINE bool horcrux_fast_run(
    horcrux_opcode_t opcode,
    uint32_t *result
)
{
    HORCRUX_CTRL =
        ((uint32_t)opcode << HORCRUX_CTRL_OP_SHIFT)
        | HORCRUX_CTRL_START;

    uint32_t timeout = HORCRUX_TIMEOUT;

    while (!(HORCRUX_STATUS & HORCRUX_STATUS_DONE)) {

        if (--timeout == 0)
            return false;
    }

    *result = HORCRUX_RESULT;

    return true;
}

/* ==========================================
 * Zero operand execution
 * ========================================== */

HORCRUX_INLINE bool horcrux_fast_0(
    horcrux_opcode_t opcode,
    uint32_t *result
)
{
    return horcrux_fast_run(opcode, result);
}

/* ==========================================
 * One operand execution
 * ========================================== */

HORCRUX_INLINE bool horcrux_fast_1(
    horcrux_opcode_t opcode,
    uint32_t a,
    uint32_t *result
)
{
    HORCRUX_RS1 = a;

    return horcrux_fast_run(opcode, result);
}

/* ==========================================
 * Two operand execution
 * ========================================== */

HORCRUX_INLINE bool horcrux_fast_2(
    horcrux_opcode_t opcode,
    uint32_t a,
    uint32_t b,
    uint32_t *result
)
{
    HORCRUX_RS1 = a;
    HORCRUX_RS2 = b;

    return horcrux_fast_run(opcode, result);
}

/* ==========================================
 * Three operand execution
 * ========================================== */

HORCRUX_INLINE bool horcrux_fast_3(
    horcrux_opcode_t opcode,
    uint32_t a,
    uint32_t b,
    uint32_t c,
    uint32_t *result
)
{
    HORCRUX_RS1 = a;
    HORCRUX_RS2 = b;
    HORCRUX_RS3 = c;

    return horcrux_fast_run(opcode, result);
}

#endif
