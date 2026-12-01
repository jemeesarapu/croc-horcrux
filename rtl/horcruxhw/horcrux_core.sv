///////////////////////////////////////////////////////////////////////////////////
//
// Copyright 2025 PoliTO - @VLSI Lab
// Solderpad Hardware License, Version 2.1, see LICENSE.md for details.
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
//
// HORCRUX: horcrux_core.sv
//
// Original Auth: Alessandra Dolmeta, Valeria Piscopo
// Email: alessandra.dolmeta@polito.it, valeria.piscopo@polito.it
// Affiliation: Politecnico di Torino - @VLSI Lab
// Date: October 2025
//
// NEW_JM: Modified for OBI memory-mapped HORCRUX integration.
//
///////////////////////////////////////////////////////////////////////////////////

module horcrux_core
  import horcrux_pkg::*;
(
    input logic clk_i,
    input logic rst_ni,

    // NEW_JM: Soft reset input from frontend
    input logic soft_rst_i,

    // Operand inputs from frontend
    input logic [RegWidth-1:0] a_i,
    input logic [RegWidth-1:0] b_i,
    input logic [RegWidth-1:0] c_i,

    // Opcode and execution control
    input logic [OpWidth-1:0] op_i,
    input logic               start_i,

    // Outputs to frontend
    output logic [RegWidth-1:0] result_o,
    output logic                done_o
);


    // ----------------------------------------------------------------
    // Internal signal declarations
    // ----------------------------------------------------------------

    logic [31:0] a1;
    logic [31:0] b1;
    logic [31:0] c1;

    // Internal decoded instruction.

    horcrux_insn insn;

    // Combinational result from selected execution kernel.

    logic [31:0] kernel_result;

    // Registered execution result and completion signal.

    logic [31:0] result_q;

    logic done_q;


    // ----------------------------------------------------------------
    // Operand assignments
    // ----------------------------------------------------------------

    assign a1 = a_i;

    assign b1 = b_i;

    assign c1 = c_i;


    // ----------------------------------------------------------------
    // Opcode decoding
    //
    // Convert the frontend's 8-bit opcode to the original
    // HORCRUX 7-bit execution instruction.
    //
    // Select nada when START is inactive.
    //
    // This prevents unintended updates to the persistent
    // Karatsuba registers between instructions.
    //
    // Invalid opcodes return zero and complete normally.
    // ----------------------------------------------------------------

    always_comb begin

        insn = nada;

        // NEW_JM: Soft reset
        // Prevent instruction execution during software reset.

        if (start_i && !soft_rst_i && !op_i[7]) begin

            case (horcrux_insn'(op_i[6:0]))

                keccak_rol32_h,
                keccak_rol32_l,

                bcop32,

                karats_1,
                karats_2,
                karats_3,
                karats_4,

                montg_k,
                montg_d,

                gf_carryless_mul_1,
                gf_carryless_mul_2,
                gf_carryless_mul_3,
                gf_carryless_mul_4,

                barrett_k,
                barrett_d,

                cbd3_1,
                cbd3_2,
                cbd3_3,
                cbd3_4,

                cbd2_1,
                cbd2_2,
                cbd2_3,
                cbd2_4,
                cbd2_5,
                cbd2_6,
                cbd2_7,
                cbd2_8,

                compress1,
                compress2,
                compress3,
                compress4,

                rej_uniform: begin

                    insn = horcrux_insn'(op_i[6:0]);

                end

                default: begin

                    insn = nada;

                end

            endcase

        end

    end


    // ----------------------------------------------------------------
    // BCOP32 execution kernel
    // ----------------------------------------------------------------

    logic [31:0] bcop32_result;

    bcop32 bcop32_inst (

        .a      (a1),
        .b      (b1),
        .c      (c1),

        .result (bcop32_result)

    );


    // ----------------------------------------------------------------
    // Keccak rotation execution kernel
    // ----------------------------------------------------------------

    logic [31:0] rol32_1_result;

    logic [31:0] rol32_2_result;

    rol32 rol32_inst (

        .high    (b1),
        .low     (a1),
        .offset  (c1),

        .result1 (rol32_1_result),
        .result2 (rol32_2_result)

    );


    // ----------------------------------------------------------------
    // Karatsuba multiplication execution kernel
    //
    // This kernel preserves intermediate state between
    // karats_1, karats_2, karats_3 and karats_4.
    // ----------------------------------------------------------------

    logic [31:0] karatsuba_result1;

    logic [31:0] karatsuba_result2;

    karats karatsuba_inst (

        .clk_i        (clk_i),
        .rst_ni       (rst_ni),

        // NEW_JM: Soft reset
        .soft_rst_i   (soft_rst_i),

        .karatsuba1_i (a1),
        .karatsuba2_i (b1),

        .insn_i       (insn),

        .result1      (karatsuba_result1),
        .result2      (karatsuba_result2)

    );


    // ----------------------------------------------------------------
    // Galois field carryless multiplication execution kernel
    // ----------------------------------------------------------------

    logic [31:0] gf_carryless_mul_result;

    gf_carryless_mul gf_carryless_mul_inst (

        .gf_carryless_mul_i_0 (a1),
        .gf_carryless_mul_i_1 (b1),

        .insn_i              (insn),

        .gf_carryless_mul_o   (gf_carryless_mul_result)

    );


    // ----------------------------------------------------------------
    // Modular reduction execution kernel
    //
    // Supports:
    // Montgomery reduction - Kyber
    // Montgomery reduction - Dilithium
    // Barrett reduction    - Kyber
    // Barrett reduction    - Dilithium
    // ----------------------------------------------------------------

    logic [31:0] modular_reduction_result;

    modular_reduction modular_reduction_inst (

        .a      (a1),
        .b      (b1),

        .insn_i (insn),

        .result (modular_reduction_result)

    );


    // ----------------------------------------------------------------
    // Centered binomial distribution execution kernel
    // ----------------------------------------------------------------

    logic [31:0] cbd_result;

    cbd cbd_inst (

        .cbd1_i (a1),
        .cbd2_i (b1),

        .insn_i (insn),

        .cbd_o  (cbd_result)

    );


    // ----------------------------------------------------------------
    // Compression execution kernel
    // ----------------------------------------------------------------

    logic [31:0] compress_result;

    compress compress_inst (

        .a      (a1),
        .b      (b1),

        .insn_i (insn),

        .result (compress_result)

    );


    // ----------------------------------------------------------------
    // Uniform rejection sampling candidate construction
    //
    // Construct a 23-bit candidate from the lowest bytes
    // of the three input operands.
    // ----------------------------------------------------------------

    logic [31:0] rej_uniform_result;

    logic [31:0] temp_rej_uniform;

    assign temp_rej_uniform =
          (32'(a1) & 32'hFF)
        | ((32'(b1) & 32'hFF) << 8)
        | ((32'(c1) & 32'hFF) << 16);

    assign rej_uniform_result =
        temp_rej_uniform & 32'h007FFFFF;


    // ----------------------------------------------------------------
    // Result multiplexer
    //
    // Select the appropriate execution kernel result
    // according to the decoded instruction.
    //
    // Original HORCRUX result mapping is preserved.
    // ----------------------------------------------------------------

    always_comb begin

        kernel_result = '0;

        case (insn)

            // --------------------------------------------------------
            // No operation
            // --------------------------------------------------------

            nada: begin

                kernel_result = '0;

            end


            // --------------------------------------------------------
            // Keccak rotation
            // --------------------------------------------------------

            keccak_rol32_h: begin

                kernel_result = rol32_1_result;

            end

            keccak_rol32_l: begin

                kernel_result = rol32_2_result;

            end


            // --------------------------------------------------------
            // BCOP32
            // --------------------------------------------------------

            bcop32: begin

                kernel_result = bcop32_result;

            end


            // --------------------------------------------------------
            // Karatsuba multiplication
            // --------------------------------------------------------

            karats_1,
            karats_2,
            karats_3,
            karats_4: begin

                kernel_result = karatsuba_result2;

            end


            // --------------------------------------------------------
            // Galois field carryless multiplication
            // --------------------------------------------------------

            gf_carryless_mul_1,
            gf_carryless_mul_2,
            gf_carryless_mul_3,
            gf_carryless_mul_4: begin

                kernel_result = gf_carryless_mul_result;

            end


            // --------------------------------------------------------
            // Modular reduction
            // --------------------------------------------------------

            barrett_k,
            barrett_d,
            montg_k,
            montg_d: begin

                kernel_result = modular_reduction_result;

            end


            // --------------------------------------------------------
            // Centered binomial distribution
            // --------------------------------------------------------

            cbd3_1,
            cbd3_2,
            cbd3_3,
            cbd3_4,

            cbd2_1,
            cbd2_2,
            cbd2_3,
            cbd2_4,
            cbd2_5,
            cbd2_6,
            cbd2_7,
            cbd2_8: begin

                kernel_result = cbd_result;

            end


            // --------------------------------------------------------
            // Compression
            // --------------------------------------------------------

            compress1,
            compress2,
            compress3,
            compress4: begin

                kernel_result = compress_result;

            end


            // --------------------------------------------------------
            // Rejection sampling candidate
            // --------------------------------------------------------

            rej_uniform: begin

                kernel_result = rej_uniform_result;

            end


            // --------------------------------------------------------
            // Invalid or unsupported instruction
            // --------------------------------------------------------

            default: begin

                kernel_result = '0;

            end

        endcase

    end


    // ----------------------------------------------------------------
    // Execution control and result register
    //
    // Single-cycle execution:
    //
    // 1. Frontend asserts START with valid operands and opcode.
    //
    // 2. Opcode decoder selects the execution kernel.
    //
    // 3. Selected kernel generates a combinational result.
    //
    // 4. On the rising clock edge, capture the result and
    //    assert DONE.
    //
    // 5. Frontend captures the registered result on the
    //    following rising clock edge.
    //
    // Karatsuba also updates its internal state on the
    // clock edge that samples START.
    // ----------------------------------------------------------------

    always_ff @(posedge clk_i or negedge rst_ni) begin

        if (!rst_ni) begin

            // Asynchronous hardware reset.

            result_q <= '0;

            done_q <= 1'b0;

        end else if (soft_rst_i) begin

            // NEW_JM: Soft reset
            //
            // Synchronous software reset.
            // Takes priority over START.
            //
            // Karatsuba receives the same reset signal.

            result_q <= '0;

            done_q <= 1'b0;

        end else begin

            // DONE is a one-clock-cycle pulse when START
            // is asserted for one clock cycle.

            done_q <= 1'b0;

            if (start_i) begin

                // Capture the selected kernel result.

                result_q <= kernel_result;

                // Notify frontend that the result is ready.

                done_q <= 1'b1;

            end

        end

    end


    // ----------------------------------------------------------------
    // Output assignments
    // ----------------------------------------------------------------

    assign result_o = result_q;

    assign done_o = done_q;


endmodule
