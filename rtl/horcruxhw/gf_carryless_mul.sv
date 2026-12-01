///////////////////////////////////////////////////////////////////////////////////
//
// Copyright 2025 PoliTO - @VLSI Lab
// Solderpad Hardware License, Version 2.1, see LICENSE.md for details.
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
//
// HORCRUX: gf_carryless_mul.sv
//
// Auth: Alessandra Dolmeta, Valeria Piscopo
// Email: alessandra.dolmeta@polito.it, valeria.piscopo@polito.it
// Affiliation: Politecnico di Torino - @VLSI Lab
// Date: October 2025
//
// NEW_JM: Simplified partial-product selection.
//
///////////////////////////////////////////////////////////////////////////////////

module gf_carryless_mul(

    input logic [31:0] gf_carryless_mul_i_0,
    input logic [31:0] gf_carryless_mul_i_1,

    input horcrux_pkg::horcrux_insn insn_i,

    output logic [31:0] gf_carryless_mul_o

);

    import horcrux_pkg::*;

    logic [7:0] a;
    logic [7:0] b;

    logic [15:0] u [0:3];

    logic [1:0] digit;

    assign a = gf_carryless_mul_i_0[7:0];

    assign b = gf_carryless_mul_i_1[7:0];


    // ----------------------------------------------------------------
    // Precompute carryless partial products.
    // Preserve original seven-bit operand mask.
    // ----------------------------------------------------------------

    assign u[0] = 16'b0;

    assign u[1] = {9'b0, b[6:0]};

    assign u[2] = u[1] << 1;

    assign u[3] = u[1] ^ u[2];


    // ----------------------------------------------------------------
    // Select two-bit digit from operand A.
    // ----------------------------------------------------------------

    always_comb begin

        digit = 2'b00;

        case (insn_i)

            gf_carryless_mul_1:
                digit = a[1:0];

            gf_carryless_mul_2:
                digit = a[3:2];

            gf_carryless_mul_3:
                digit = a[5:4];

            gf_carryless_mul_4:
                digit = a[7:6];

            default:
                digit = 2'b00;

        endcase

    end


    // ----------------------------------------------------------------
    // NEW_JM: Direct partial-product selection.
    //
    // Replace arithmetic selection masks with a multiplexer.
    // ----------------------------------------------------------------

    assign gf_carryless_mul_o = {16'b0, u[digit]};


endmodule
