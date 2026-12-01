///////////////////////////////////////////////////////////////////////////////////
//
// Copyright 2025 PoliTO - @VLSI Lab
// Solderpad Hardware License, Version 2.1, see LICENSE.md for details.
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
//
// HORCRUX: karats.sv
//
// Original Auth: Alessandra Dolmeta, Valeria Piscopo
// Email: alessandra.dolmeta@polito.it, valeria.piscopo@polito.it
// Affiliation: Politecnico di Torino - @VLSI Lab
// Date: October 2025
//
// NEW_JM: Modified for memory-mapped HORCRUX integration.
//         Added synchronous software reset.
//         Removed redundant register self-assignments.
//         Eliminated inferred combinational latches.
//         Simplified carryless multiplication logic.
//
///////////////////////////////////////////////////////////////////////////////////

module karats (

    input logic clk_i,
    input logic rst_ni,

    // NEW_JM: Synchronous software reset.
    input logic soft_rst_i,

    input logic [31:0] karatsuba1_i,
    input logic [31:0] karatsuba2_i,

    input horcrux_pkg::horcrux_insn insn_i,

    output logic [31:0] result1,
    output logic [31:0] result2

);

    import horcrux_pkg::*;


    // ----------------------------------------------------------------
    // Internal operand signals
    // ----------------------------------------------------------------

    logic [31:0] a;
    logic [31:0] b;


    // ----------------------------------------------------------------
    // Persistent Karatsuba registers
    //
    // These registers retain intermediate results between
    // separate Karatsuba instructions.
    // ----------------------------------------------------------------

    logic [31:0] a1_reg;
    logic [31:0] b1_reg;

    logic [31:0] reg_A;
    logic [31:0] reg_B;


    // ----------------------------------------------------------------
    // Carryless multiplication signals
    // ----------------------------------------------------------------

    logic [63:0] product;

    logic [31:0] product_low;
    logic [31:0] product_high;


    // ----------------------------------------------------------------
    // Intermediate results
    // ----------------------------------------------------------------

    logic [31:0] res0_0;
    logic [31:0] res0_1;
    logic [31:0] res0_2;

    logic [31:0] res1_1;
    logic [31:0] res1_2;
    logic [31:0] res1_3;

    logic [31:0] res2_1;
    logic [31:0] res2_2;


    // ----------------------------------------------------------------
    // Persistent state registers
    //
    // Hardware reset is asynchronous.
    // Software reset is synchronous.
    //
    // Both resets clear all intermediate Karatsuba state.
    // ----------------------------------------------------------------

    always_ff @(posedge clk_i or negedge rst_ni) begin

        if (!rst_ni) begin

            a1_reg <= '0;
            b1_reg <= '0;

            reg_A <= '0;
            reg_B <= '0;

        end else if (soft_rst_i) begin

            // NEW_JM: Synchronous software reset.

            a1_reg <= '0;
            b1_reg <= '0;

            reg_A <= '0;
            reg_B <= '0;

        end else begin

            case (insn_i)

                karats_1: begin

                    reg_A <= res0_1;
                    reg_B <= res0_2;

                end

                karats_2: begin

                    reg_A <= res1_1;
                    reg_B <= res1_2;

                    a1_reg <= a;
                    b1_reg <= b;

                end

                karats_3: begin

                    reg_A <= res2_2;

                end

                default: begin

                    // NEW_JM:
                    // Preserve all internal registers.
                    //
                    // No explicit self-assignments required.

                end

            endcase

        end

    end


    // ----------------------------------------------------------------
    // Operand selection
    //
    // KARATS_1:
    // Multiply the low operand halves.
    //
    // KARATS_2:
    // Multiply the high operand halves.
    //
    // KARATS_3:
    // Multiply XOR combinations of the low and high halves.
    //
    // KARATS_4:
    // No multiplication required.
    // ----------------------------------------------------------------

    always_comb begin

        // Default assignments prevent inferred latches.

        a = '0;
        b = '0;

        if (!soft_rst_i) begin

            case (insn_i)

                karats_1: begin

                    a = karatsuba1_i;
                    b = karatsuba2_i;

                end

                karats_2: begin

                    a = karatsuba1_i;
                    b = karatsuba2_i;

                end

                karats_3: begin

                    a = karatsuba1_i ^ a1_reg;
                    b = karatsuba2_i ^ b1_reg;

                end

                default: begin

                    a = '0;
                    b = '0;

                end

            endcase

        end

    end


    // ----------------------------------------------------------------
    // 32-bit carryless multiplier
    //
    // NEW_JM:
    // Replaces the original manually expanded temp0 through
    // temp63 equations with equivalent combinational logic.
    //
    // Carryless multiplication uses XOR instead of addition
    // when combining partial products.
    //
    // The loop is statically bounded and synthesizable.
    // No additional clock cycles are introduced.
    // ----------------------------------------------------------------

    always_comb begin

        product = '0;

        for (int i = 0; i < 32; i++) begin

            product = product ^
                ({32'b0, (a & {32{b[i]}})} << i);

        end

    end

    assign product_low  = product[31:0];

    assign product_high = product[63:32];


    // ----------------------------------------------------------------
    // Karatsuba intermediate calculations and result selection
    //
    // Original instruction behavior is preserved.
    //
    // NEW_JM:
    // All combinational signals receive default assignments
    // to prevent inferred latches.
    // ----------------------------------------------------------------

    always_comb begin

        // ------------------------------------------------------------
        // Default assignments
        // ------------------------------------------------------------

        res0_0 = '0;
        res0_1 = '0;
        res0_2 = '0;

        res1_1 = '0;
        res1_2 = '0;
        res1_3 = '0;

        res2_1 = '0;
        res2_2 = '0;

        result1 = '0;
        result2 = '0;


        // ------------------------------------------------------------
        // Instruction execution
        // ------------------------------------------------------------

        if (!soft_rst_i) begin

            case (insn_i)

                // ----------------------------------------------------
                // KARATS_1
                //
                // Calculate low-half carryless product.
                // Return the lowest 32-bit product word.
                // ----------------------------------------------------

                karats_1: begin

                    res0_0 = product_low;

                    res0_1 = product_low ^ product_high;

                    res0_2 = product_high;

                    result2 = res0_0;

                end


                // ----------------------------------------------------
                // KARATS_2
                //
                // Calculate high-half carryless product.
                // Return the highest 32-bit product word.
                // ----------------------------------------------------

                karats_2: begin

                    res1_1 = product_low ^ reg_A;

                    res1_2 =
                        product_low ^ product_high ^ reg_B;

                    res1_3 = product_high;

                    result2 = res1_3;

                end


                // ----------------------------------------------------
                // KARATS_3
                //
                // Calculate the cross product using saved operands.
                // Combine it with previous intermediate results.
                // ----------------------------------------------------

                karats_3: begin

                    res2_1 = product_low ^ reg_A;

                    res2_2 = product_high ^ reg_B;

                    result2 = res2_1;

                    result1 = res2_2;

                end


                // ----------------------------------------------------
                // KARATS_4
                //
                // Return the remaining saved product word.
                // No internal state update is required.
                // ----------------------------------------------------

                karats_4: begin

                    result2 = reg_A;

                end


                // ----------------------------------------------------
                // NADA or unrelated HORCRUX instruction
                // ----------------------------------------------------

                default: begin

                    result1 = '0;
                    result2 = '0;

                end

            endcase

        end

    end

endmodule
