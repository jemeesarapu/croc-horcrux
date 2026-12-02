///////////////////////////////////////////////////////////////////////////////////
//
// HORCRUX: horcrux_top.sv
//
// Memory-mapped HORCRUX cryptographic coprocessor
// adapted for the Croc RISC-V SoC.
//
// Original HORCRUX design:
// Copyright 2025 PoliTO - @VLSI Lab
// Solderpad Hardware License, Version 2.1, see LICENSE.md for details.
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
//
// NEW_JM: OBI-based top-level integration.
// NEW_JM: Full Keccak-f[1600] permutation integration.
//
// Description:
//   Connects the memory-mapped OBI frontend to the
//   HORCRUX cryptographic execution core.
//
///////////////////////////////////////////////////////////////////////////////////

module horcrux_top

    import horcrux_pkg::*;

#(

    parameter obi_pkg::obi_cfg_t ObiCfg =
        obi_pkg::ObiDefaultConfig,

    parameter type obi_req_t = logic,

    parameter type obi_rsp_t = logic

)(

    // Clock and hardware reset.

    input logic clk_i,

    input logic rst_ni,


    // OBI subordinate interface.

    input  obi_req_t obi_req_i,

    output obi_rsp_t obi_rsp_o

);


    // ================================================================
    // Internal frontend-to-core signals
    // ================================================================

    logic [OpWidth-1:0] op;

    logic [RegWidth-1:0] a;

    logic [RegWidth-1:0] b;

    logic [RegWidth-1:0] c;

    logic start;

    logic soft_rst;


    // ================================================================
    // Internal core-to-frontend signals
    // ================================================================

    logic [RegWidth-1:0] result;

    logic done;


    // ================================================================
    // NEW_JM: Keccak state access interface
    //
    // Connects the frontend's auto-incrementing MMIO pointer
    // to the Keccak state storage inside the execution core.
    // ================================================================

    logic                       keccak_state_we;

    logic [KeccakAddrWidth-1:0] keccak_state_addr;

    logic [RegWidth-1:0]        keccak_state_wdata;

    logic [KeccakAddrWidth-1:0] keccak_state_raddr;

    logic [RegWidth-1:0]        keccak_state_rdata;


    // ================================================================
    // HORCRUX memory-mapped frontend
    //
    // Responsibilities:
    //   - OBI request and response handling
    //   - Memory-mapped register bank
    //   - Operand storage
    //   - Opcode selection
    //   - START generation
    //   - Software reset generation
    //   - BUSY/DONE status management
    //   - Result capture
    //   - NEW_JM: Keccak state access and auto-increment
    // ================================================================

    horcrux_frontend #(

        .ObiCfg    (ObiCfg),

        .obi_req_t (obi_req_t),

        .obi_rsp_t (obi_rsp_t)

    ) i_horcrux_frontend (

        // Clock and hardware reset.

        .clk_i      (clk_i),

        .rst_ni     (rst_ni),


        // External OBI interface.

        .obi_req_i  (obi_req_i),

        .obi_rsp_o  (obi_rsp_o),


        // Frontend-to-core interface.

        .op_o       (op),

        .a_o        (a),

        .b_o        (b),

        .c_o        (c),

        .start_o    (start),

        .soft_rst_o (soft_rst),


        // NEW_JM: Keccak state access interface.

        .keccak_state_we_o    (keccak_state_we),

        .keccak_state_addr_o  (keccak_state_addr),

        .keccak_state_wdata_o (keccak_state_wdata),

        .keccak_state_raddr_o (keccak_state_raddr),

        .keccak_state_rdata_i (keccak_state_rdata),


        // Core-to-frontend interface.

        .result_i   (result),

        .done_i     (done)

    );


    // ================================================================
    // HORCRUX cryptographic execution core
    //
    // Responsibilities:
    //   - Instruction decoding
    //   - Cryptographic kernel execution
    //   - Result selection
    //   - Result registration
    //   - DONE generation
    //   - Internal software reset
    //   - NEW_JM: Full Keccak permutation execution
    //   - NEW_JM: Multicycle execution control
    // ================================================================

    horcrux_core i_horcrux_core (

        // Clock and hardware reset.

        .clk_i      (clk_i),

        .rst_ni     (rst_ni),


        // Software reset.

        .soft_rst_i (soft_rst),


        // Instruction and operands.

        .op_i       (op),

        .a_i        (a),

        .b_i        (b),

        .c_i        (c),

        .start_i    (start),


        // NEW_JM: Keccak state access interface.

        .keccak_state_we_i    (keccak_state_we),

        .keccak_state_addr_i  (keccak_state_addr),

        .keccak_state_wdata_i (keccak_state_wdata),

        .keccak_state_raddr_i (keccak_state_raddr),

        .keccak_state_rdata_o (keccak_state_rdata),


        // Execution result.

        .result_o   (result),

        .done_o     (done)

    );


endmodule
