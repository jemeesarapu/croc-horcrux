#ifndef HORCRUX_H
#define HORCRUX_H

#include <stdint.h>
#include <stdbool.h>

/* ==========================================
 * HORCRUX Memory Map
 * ========================================== */

#define HORCRUX_BASE_ADDR    0x20000000UL

#define HORCRUX_CTRL_ADDR    (HORCRUX_BASE_ADDR + 0x00)
#define HORCRUX_STATUS_ADDR  (HORCRUX_BASE_ADDR + 0x04)
#define HORCRUX_RS1_ADDR     (HORCRUX_BASE_ADDR + 0x08)
#define HORCRUX_RS2_ADDR     (HORCRUX_BASE_ADDR + 0x0C)
#define HORCRUX_RS3_ADDR     (HORCRUX_BASE_ADDR + 0x10)
#define HORCRUX_RESULT_ADDR  (HORCRUX_BASE_ADDR + 0x14)

/* NEW_JM: Keccak state access */

#define HORCRUX_KECCAK_ADDR_ADDR (HORCRUX_BASE_ADDR + 0x18)
#define HORCRUX_KECCAK_DATA_ADDR (HORCRUX_BASE_ADDR + 0x1C)

/* Memory-mapped registers */

#define HORCRUX_CTRL    (*(volatile uint32_t *)HORCRUX_CTRL_ADDR)
#define HORCRUX_STATUS  (*(volatile uint32_t *)HORCRUX_STATUS_ADDR)
#define HORCRUX_RS1     (*(volatile uint32_t *)HORCRUX_RS1_ADDR)
#define HORCRUX_RS2     (*(volatile uint32_t *)HORCRUX_RS2_ADDR)
#define HORCRUX_RS3     (*(volatile uint32_t *)HORCRUX_RS3_ADDR)
#define HORCRUX_RESULT  (*(volatile uint32_t *)HORCRUX_RESULT_ADDR)

/* NEW_JM: Keccak memory-mapped registers */

#define HORCRUX_KECCAK_ADDR \
    (*(volatile uint32_t *)HORCRUX_KECCAK_ADDR_ADDR)

#define HORCRUX_KECCAK_DATA \
    (*(volatile uint32_t *)HORCRUX_KECCAK_DATA_ADDR)

#define HORCRUX_KECCAK_STATE_WORDS 50U

/* ==========================================
 * Control Register
 * ========================================== */

#define HORCRUX_CTRL_START       (1U << 0)
#define HORCRUX_CTRL_SRST        (1U << 1)

#define HORCRUX_CTRL_OP_SHIFT    8
#define HORCRUX_CTRL_OP_MASK     (0xFFU << 8)

/* ==========================================
 * Status Register
 * ========================================== */

#define HORCRUX_STATUS_BUSY      (1U << 0)
#define HORCRUX_STATUS_DONE      (1U << 1)

/* Maximum number of polling attempts */

#define HORCRUX_TIMEOUT          10000U

/* ==========================================
 * HORCRUX Instruction Opcodes
 * ========================================== */

typedef enum {

    HORCRUX_NOP             = 0x00,

    /* Keccak rotation */
    HORCRUX_KECCAK_ROL32_H   = 0x01,
    HORCRUX_KECCAK_ROL32_L   = 0x02,

    /* Bitwise conditional operation */
    HORCRUX_BCOP32          = 0x03,

    /* Karatsuba multiplication */
    HORCRUX_KARATS_1        = 0x04,
    HORCRUX_KARATS_2        = 0x05,
    HORCRUX_KARATS_3        = 0x06,
    HORCRUX_KARATS_4        = 0x07,

    /* Montgomery reduction */
    HORCRUX_MONTG_K         = 0x08,
    HORCRUX_MONTG_D         = 0x09,

    /* GF carryless multiplication */
    HORCRUX_GF_MUL_1        = 0x0B,
    HORCRUX_GF_MUL_2        = 0x0C,
    HORCRUX_GF_MUL_3        = 0x0D,
    HORCRUX_GF_MUL_4        = 0x0E,

    /* Barrett reduction */
    HORCRUX_BARRETT_K       = 0x10,
    HORCRUX_BARRETT_D       = 0x11,

    /* CBD3 */
    HORCRUX_CBD3_1          = 0x12,
    HORCRUX_CBD3_2          = 0x13,
    HORCRUX_CBD3_3          = 0x14,
    HORCRUX_CBD3_4          = 0x15,

    /* CBD2 */
    HORCRUX_CBD2_1          = 0x16,
    HORCRUX_CBD2_2          = 0x17,
    HORCRUX_CBD2_3          = 0x18,
    HORCRUX_CBD2_4          = 0x19,
    HORCRUX_CBD2_5          = 0x1A,
    HORCRUX_CBD2_6          = 0x1B,
    HORCRUX_CBD2_7          = 0x1C,
    HORCRUX_CBD2_8          = 0x1D,

    /* Compression */
    HORCRUX_COMPRESS1       = 0x1E,
    HORCRUX_COMPRESS2       = 0x1F,
    HORCRUX_COMPRESS3       = 0x20,
    HORCRUX_COMPRESS4       = 0x21,

    /* Rejection sampling */
    HORCRUX_REJ_UNIFORM     = 0x22,

    /* NEW_JM: Full Keccak-f[1600] permutation */
    HORCRUX_KECCAK_PERM     = 0x23

} horcrux_opcode_t;

/* ==========================================
 * Driver Function Prototypes
 * ========================================== */

void horcrux_reset(void);

uint32_t horcrux_get_status(void);

bool horcrux_is_busy(void);

bool horcrux_is_done(void);

void horcrux_write_operands(
    uint32_t a,
    uint32_t b,
    uint32_t c
);

void horcrux_start(horcrux_opcode_t opcode);

bool horcrux_wait_done(void);

uint32_t horcrux_read_result(void);

bool horcrux_execute(
    horcrux_opcode_t opcode,
    uint32_t a,
    uint32_t b,
    uint32_t c,
    uint32_t *result
);

/* ==========================================
 * NEW_JM: Keccak Driver Functions
 * ========================================== */

bool horcrux_keccak_load(
    const uint32_t state[HORCRUX_KECCAK_STATE_WORDS]
);

bool horcrux_keccak_read(
    uint32_t state[HORCRUX_KECCAK_STATE_WORDS]
);

bool horcrux_keccak_permute(
    uint32_t state[HORCRUX_KECCAK_STATE_WORDS]
);

#endif
