#ifndef KECCAK_INST_H
#define KECCAK_INST_H

#include <stdint.h>
#include <stdbool.h>
#include "keccak_sw.h"
#include "horcrux_fast.h"

/* Hardware-assisted 64-bit rotation */

static inline bool keccak_inst_rol64(
    uint64_t value,
    uint32_t shift,
    uint64_t *result)
{
    if (shift == 0) {
        *result = value;
        return true;
    }

    uint32_t lo = (uint32_t)value;
    uint32_t hi = (uint32_t)(value >> 32);

    uint32_t out_lo;
    uint32_t out_hi;

    if (!horcrux_fast_3(
            HORCRUX_KECCAK_ROL32_H,
            lo, hi, shift, &out_hi))
        return false;

    if (!horcrux_fast_3(
            HORCRUX_KECCAK_ROL32_L,
            lo, hi, shift, &out_lo))
        return false;

    *result = ((uint64_t)out_hi << 32)
            | out_lo;

    return true;
}

/* Hardware-assisted 64-bit Chi */

static inline bool keccak_inst_chi(
    uint64_t a,
    uint64_t b,
    uint64_t c,
    uint64_t *result)
{
    uint32_t lo;
    uint32_t hi;

    if (!horcrux_fast_3(
            HORCRUX_BCOP32,
            (uint32_t)a,
            (uint32_t)b,
            (uint32_t)c,
            &lo))
        return false;

    if (!horcrux_fast_3(
            HORCRUX_BCOP32,
            (uint32_t)(a >> 32),
            (uint32_t)(b >> 32),
            (uint32_t)(c >> 32),
            &hi))
        return false;

    *result = ((uint64_t)hi << 32) | lo;

    return true;
}

/* Instruction-accelerated Keccak-f1600 */

static __attribute__((noinline))
bool keccak_inst(uint32_t state[50])
{
    uint64_t a[25];
    uint64_t b[25];
    uint64_t c[5];
    uint64_t d[5];

    /* Convert words to lanes */

    for (uint32_t i = 0; i < 25; i++) {

        a[i] = ((uint64_t)state[2*i + 1] << 32)
             | state[2*i];
    }

    for (uint32_t round = 0;
         round < 24;
         round++) {

        /* Theta: software */

        for (uint32_t x = 0; x < 5; x++) {

            c[x] = a[x]
                 ^ a[x + 5]
                 ^ a[x + 10]
                 ^ a[x + 15]
                 ^ a[x + 20];
        }

        for (uint32_t x = 0; x < 5; x++) {

            uint32_t xm1 = (x == 0) ? 4 : x - 1;
            uint32_t xp1 = (x == 4) ? 0 : x + 1;

            d[x] = c[xm1]
                 ^ keccak_rol64(c[xp1], 1);
        }

        for (uint32_t y = 0; y < 25; y += 5) {

            for (uint32_t x = 0; x < 5; x++) {

                a[y + x] ^= d[x];
            }
        }

        /* Rho: hardware, Pi: software */

        for (uint32_t i = 0; i < 25; i++) {

            if (!keccak_inst_rol64(
                    a[i],
                    keccak_rho[i],
                    &b[keccak_pi[i]]))
                return false;
        }

        /* Chi: hardware */

        for (uint32_t y = 0; y < 25; y += 5) {

            for (uint32_t x = 0; x < 5; x++) {

                uint32_t xp1 = x + 1;
                uint32_t xp2 = x + 2;

                if (xp1 >= 5) xp1 -= 5;
                if (xp2 >= 5) xp2 -= 5;

                if (!keccak_inst_chi(
                        b[y + x],
                        b[y + xp1],
                        b[y + xp2],
                        &a[y + x]))
                    return false;
            }
        }

        /* Iota: software */

        a[0] ^= keccak_rc[round];
    }

    /* Convert lanes back to words */

    for (uint32_t i = 0; i < 25; i++) {

        state[2*i] = (uint32_t)a[i];

        state[2*i + 1] =
            (uint32_t)(a[i] >> 32);
    }

    return true;
}

#endif
