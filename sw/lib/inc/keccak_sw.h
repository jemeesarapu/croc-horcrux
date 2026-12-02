#ifndef KECCAK_SW_H
#define KECCAK_SW_H

#include <stdint.h>

#define KECCAK_LANES 25
#define KECCAK_WORDS 50
#define KECCAK_ROUNDS 24

static const uint64_t keccak_rc[24] = {
    0x0000000000000001ULL,
    0x0000000000008082ULL,
    0x800000000000808AULL,
    0x8000000080008000ULL,
    0x000000000000808BULL,
    0x0000000080000001ULL,
    0x8000000080008081ULL,
    0x8000000000008009ULL,
    0x000000000000008AULL,
    0x0000000000000088ULL,
    0x0000000080008009ULL,
    0x000000008000000AULL,
    0x000000008000808BULL,
    0x800000000000008BULL,
    0x8000000000008089ULL,
    0x8000000000008003ULL,
    0x8000000000008002ULL,
    0x8000000000000080ULL,
    0x000000000000800AULL,
    0x800000008000000AULL,
    0x8000000080008081ULL,
    0x8000000000008080ULL,
    0x0000000080000001ULL,
    0x8000000080008008ULL
};

static const uint8_t keccak_rho[25] = {
     0,  1, 62, 28, 27,
    36, 44,  6, 55, 20,
     3, 10, 43, 25, 39,
    41, 45, 15, 21,  8,
    18,  2, 61, 56, 14
};

static const uint8_t keccak_pi[25] = {
     0, 10, 20,  5, 15,
    16,  1, 11, 21,  6,
     7, 17,  2, 12, 22,
    23,  8, 18,  3, 13,
    14, 24,  9, 19,  4
};

static inline uint64_t keccak_rol64(
    uint64_t value,
    uint32_t shift)
{
    if (shift == 0)
        return value;

    return (value << shift) |
           (value >> (64 - shift));
}

static __attribute__((noinline))
void keccak_sw(uint32_t state[50])
{
    uint64_t a[25];
    uint64_t b[25];
    uint64_t c[5];
    uint64_t d[5];

    /* Convert 32-bit words to 64-bit lanes */

    for (uint32_t i = 0; i < 25; i++) {

        a[i] = ((uint64_t)state[2*i + 1] << 32)
             | state[2*i];
    }

    for (uint32_t round = 0;
         round < 24;
         round++) {

        /* Theta */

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

        /* Rho and Pi */

        for (uint32_t i = 0; i < 25; i++) {

            b[keccak_pi[i]] =
                keccak_rol64(a[i], keccak_rho[i]);
        }

        /* Chi */

        for (uint32_t y = 0; y < 25; y += 5) {

            for (uint32_t x = 0; x < 5; x++) {

                uint32_t xp1 = x + 1;
                uint32_t xp2 = x + 2;

                if (xp1 >= 5) xp1 -= 5;
                if (xp2 >= 5) xp2 -= 5;

                a[y + x] = b[y + x]
                         ^ (~b[y + xp1]
                         & b[y + xp2]);
            }
        }

        /* Iota */

        a[0] ^= keccak_rc[round];
    }

    /* Convert lanes back to 32-bit words */

    for (uint32_t i = 0; i < 25; i++) {

        state[2*i] = (uint32_t)a[i];

        state[2*i + 1] =
            (uint32_t)(a[i] >> 32);
    }
}

#endif
