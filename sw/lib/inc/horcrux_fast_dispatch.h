#ifndef HORCRUX_FAST_DISPATCH_H
#define HORCRUX_FAST_DISPATCH_H

#include "horcrux_fast.h"

static inline __attribute__((always_inline))
bool horcrux_execute_fast(
    horcrux_opcode_t opcode,
    uint32_t a,
    uint32_t b,
    uint32_t c,
    uint32_t *result
)
{
    switch (opcode) {

        /* Zero operands */

        case HORCRUX_KARATS_4:
            return horcrux_fast_0(opcode, result);

        /* One operand */

        case HORCRUX_MONTG_K:
        case HORCRUX_BARRETT_K:
        case HORCRUX_BARRETT_D:

        case HORCRUX_CBD3_1:
        case HORCRUX_CBD3_2:
        case HORCRUX_CBD3_3:
        case HORCRUX_CBD3_4:

        case HORCRUX_CBD2_1:
        case HORCRUX_CBD2_2:
        case HORCRUX_CBD2_3:
        case HORCRUX_CBD2_4:
        case HORCRUX_CBD2_5:
        case HORCRUX_CBD2_6:
        case HORCRUX_CBD2_7:
        case HORCRUX_CBD2_8:

        case HORCRUX_COMPRESS1:
        case HORCRUX_COMPRESS2:
        case HORCRUX_COMPRESS3:
        case HORCRUX_COMPRESS4:

            return horcrux_fast_1(
                opcode, a, result
            );

        /* Two operands */

        case HORCRUX_MONTG_D:

        case HORCRUX_GF_MUL_1:
        case HORCRUX_GF_MUL_2:
        case HORCRUX_GF_MUL_3:
        case HORCRUX_GF_MUL_4:

        case HORCRUX_KARATS_1:
        case HORCRUX_KARATS_2:
        case HORCRUX_KARATS_3:

            return horcrux_fast_2(
                opcode, a, b, result
            );

        /* Three operands */

        case HORCRUX_REJ_UNIFORM:
        case HORCRUX_BCOP32:
        case HORCRUX_KECCAK_ROL32_H:
        case HORCRUX_KECCAK_ROL32_L:

            return horcrux_fast_3(
                opcode, a, b, c, result
            );

        default:
            return false;
    }
}

#endif
