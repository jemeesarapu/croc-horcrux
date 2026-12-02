// Register map for the HORCRUX PQC coprocessor
// (modeled on cordichw_pkg / mmreg_pkg).
// NEW_JM: Byte offsets 0x00..0x1C -> word addresses 0..7.
//
// Instruction enumeration adapted from:
// Copyright 2025 PoliTO - @VLSI Lab
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

package horcrux_pkg;

   parameter int AddressBits = 3;
   parameter int RegWidth    = 32;
   parameter int NumRegs     = 6;
   parameter int OpWidth     = 8;

   // NEW_JM: Keccak state access parameters.
   // Six existing physical registers and two additional
   // memory-mapped state access locations.

   parameter int NumMmioRegs       = 8;
   parameter int KeccakStateWords  = 50;
   parameter int KeccakAddrWidth   = 6;

   parameter logic [KeccakAddrWidth-1:0] KECCAK_ADDR_DEFAULT = '0;

   parameter logic [KeccakAddrWidth-1:0] KECCAK_ADDR_MAX =
      KeccakAddrWidth'(KeccakStateWords - 1);


   typedef struct packed {
      logic [RegWidth-1:0] ctrl;     // word 0 (0x00) RW : [0] start
                                     //                     [1] soft reset
                                     //                     [15:8] opcode
      logic [RegWidth-1:0] status;   // word 1 (0x04) R  : busy, done
      logic [RegWidth-1:0] rs1;      // word 2 (0x08) W  : operand 1
      logic [RegWidth-1:0] rs2;      // word 3 (0x0C) W  : operand 2
      logic [RegWidth-1:0] rs3;      // word 4 (0x10) W  : operand 3
      logic [RegWidth-1:0] result;   // word 5 (0x14) R  : result
   } horcrux_reg_fields_t;

   typedef union packed {
      horcrux_reg_fields_t         strct;
      logic [NumRegs*RegWidth-1:0] arr;
   } horcrux_reg_union_t;


   // -----------------------------------------------------------------
   // Register word offsets
   // -----------------------------------------------------------------

   parameter logic [AddressBits-1:0] CTRL_OFFSET   = 3'd0;
   parameter logic [AddressBits-1:0] STATUS_OFFSET = 3'd1;
   parameter logic [AddressBits-1:0] RS1_OFFSET    = 3'd2;
   parameter logic [AddressBits-1:0] RS2_OFFSET    = 3'd3;
   parameter logic [AddressBits-1:0] RS3_OFFSET    = 3'd4;
   parameter logic [AddressBits-1:0] RESULT_OFFSET = 3'd5;

   // NEW_JM: Keccak state access registers.
   // KECCAK_ADDR: 6-bit auto-incrementing state pointer.
   // KECCAK_DATA: direct access to selected Keccak state word.

   parameter logic [AddressBits-1:0] KECCAK_ADDR_OFFSET = 3'd6;
   parameter logic [AddressBits-1:0] KECCAK_DATA_OFFSET = 3'd7;


   // -----------------------------------------------------------------
   // Register reset values
   // -----------------------------------------------------------------

   parameter logic [RegWidth-1:0] CTRL_DEFAULT   = '0;
   parameter logic [RegWidth-1:0] STATUS_DEFAULT = '0;
   parameter logic [RegWidth-1:0] RS1_DEFAULT    = '0;
   parameter logic [RegWidth-1:0] RS2_DEFAULT    = '0;
   parameter logic [RegWidth-1:0] RS3_DEFAULT    = '0;
   parameter logic [RegWidth-1:0] RESULT_DEFAULT = '0;

   // First struct member is the MSB, so ctrl (word 0)
   // sits at the top of arr.

   parameter logic [NumRegs*RegWidth-1:0] register_default = {
      CTRL_DEFAULT,
      STATUS_DEFAULT,
      RS1_DEFAULT,
      RS2_DEFAULT,
      RS3_DEFAULT,
      RESULT_DEFAULT
   };


   // -----------------------------------------------------------------
   // CTRL bit fields
   // -----------------------------------------------------------------

   parameter int CTRL_START_BIT = 0;
   parameter int CTRL_SRST_BIT  = 1;
   parameter int CTRL_OP_LSB    = 8;
   parameter int CTRL_OP_MSB    = 15;

   parameter logic [RegWidth-1:0] CTRL_SELFCLR_MASK =
      {{(RegWidth-2){1'b0}}, 2'b11};


   // -----------------------------------------------------------------
   // STATUS bit fields
   //
   // 0    = idle
   // BUSY = running
   // DONE = result valid
   // -----------------------------------------------------------------

   parameter int STATUS_BUSY_BIT = 0;
   parameter int STATUS_DONE_BIT = 1;

   parameter logic [RegWidth-1:0] STATUS_BUSY =
      {{(RegWidth-1){1'b0}}, 1'b1};

   parameter logic [RegWidth-1:0] STATUS_DONE =
      {{(RegWidth-2){1'b0}}, 2'b10};


   // -----------------------------------------------------------------
   // NEW_JM: HORCRUX execution instruction enumeration.
   //
   // Original instruction values are preserved.
   // MMIO opcode field: 8 bits.
   // Execution instruction enum: 7 bits.
   // -----------------------------------------------------------------

   typedef enum logic [6:0] {

      nada                = 7'h00,

      // Keccak instruction-level operations
      keccak_rol32_h      = 7'h01,
      keccak_rol32_l      = 7'h02,
      bcop32              = 7'h03,

      // Karatsuba multiplication
      karats_1            = 7'h04,
      karats_2            = 7'h05,
      karats_3            = 7'h06,
      karats_4            = 7'h07,

      // Montgomery reduction
      montg_k             = 7'h08,
      montg_d             = 7'h09,

      // Galois field carryless multiplication
      gf_carryless_mul_1  = 7'h0B,
      gf_carryless_mul_2  = 7'h0C,
      gf_carryless_mul_3  = 7'h0D,
      gf_carryless_mul_4  = 7'h0E,

      // Barrett reduction
      barrett_k           = 7'h10,
      barrett_d           = 7'h11,

      // Centered binomial distribution (eta = 3)
      cbd3_1              = 7'h12,
      cbd3_2              = 7'h13,
      cbd3_3              = 7'h14,
      cbd3_4              = 7'h15,

      // Centered binomial distribution (eta = 2)
      cbd2_1              = 7'h16,
      cbd2_2              = 7'h17,
      cbd2_3              = 7'h18,
      cbd2_4              = 7'h19,
      cbd2_5              = 7'h1A,
      cbd2_6              = 7'h1B,
      cbd2_7              = 7'h1C,
      cbd2_8              = 7'h1D,

      // Polynomial coefficient compression
      compress1           = 7'h1E,
      compress2           = 7'h1F,
      compress3           = 7'h20,
      compress4           = 7'h21,

      // Uniform rejection sampling
      rej_uniform         = 7'h22,

      // NEW_JM: Full Keccak-f[1600] permutation
      keccak_perm         = 7'h23

   } horcrux_insn;


   // -----------------------------------------------------------------
   // Original HORCRUX input and output structures.
   // Retained for compatibility with existing execution units.
   // -----------------------------------------------------------------

   typedef struct packed {
      logic [31:0] rs1_0;
      logic [31:0] rs2_0;
      logic [31:0] rs3_0;
   } in_t;

   typedef struct packed {
      logic [31:0] rd1;
   } out_t;

endpackage // horcrux_pkg
