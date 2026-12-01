`timescale 1ns/1ps

module horcrux_frontend_tb;

    import horcrux_pkg::*;

    // ----------------------------------------------------------------
    // OBI configuration
    // ----------------------------------------------------------------

    localparam obi_pkg::obi_cfg_t OBI_CFG =
        obi_pkg::ObiDefaultConfig;

    localparam int ID_WIDTH = OBI_CFG.IdWidth;


    // ----------------------------------------------------------------
    // OBI request and response structures
    // ----------------------------------------------------------------

    typedef struct packed {
        logic [31:0] addr;
        logic [31:0] wdata;
        logic        we;
        logic [3:0]  be;
        logic [ID_WIDTH-1:0] aid;
    } tb_obi_a_t;

    typedef struct packed {
        tb_obi_a_t a;
        logic      req;
    } tb_obi_req_t;

    typedef struct packed {
        logic [31:0] rdata;
        logic [ID_WIDTH-1:0] rid;
        logic err;
    } tb_obi_r_t;

    typedef struct packed {
        logic gnt;
        logic rvalid;
        tb_obi_r_t r;
    } tb_obi_rsp_t;


    // ----------------------------------------------------------------
    // Register addresses
    // ----------------------------------------------------------------

    localparam logic [31:0] CTRL_ADDR   = 32'h00000000;
    localparam logic [31:0] STATUS_ADDR = 32'h00000004;
    localparam logic [31:0] RS1_ADDR    = 32'h00000008;
    localparam logic [31:0] RS2_ADDR    = 32'h0000000C;
    localparam logic [31:0] RS3_ADDR    = 32'h00000010;
    localparam logic [31:0] RESULT_ADDR = 32'h00000014;

    localparam logic [31:0] SRST_MASK = 32'h00000002;


    // ----------------------------------------------------------------
    // Signal declarations
    // ----------------------------------------------------------------

    logic clk;
    logic rst_n;

    tb_obi_req_t obi_req;
    tb_obi_rsp_t obi_rsp;

    logic [OpWidth-1:0] op;

    logic [RegWidth-1:0] a;
    logic [RegWidth-1:0] b;
    logic [RegWidth-1:0] c;

    logic start;

    // NEW_JM: Software reset output from frontend.
    logic soft_rst;

    logic [RegWidth-1:0] result;
    logic done;

    int pass_count;
    int fail_count;


    // ----------------------------------------------------------------
    // Supported HORCRUX instructions
    // ----------------------------------------------------------------

    localparam int NUM_OPS = 32;

    localparam horcrux_insn OPERATIONS [0:NUM_OPS-1] = '{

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

        rej_uniform

    };


    // ----------------------------------------------------------------
    // DUT instantiation
    // ----------------------------------------------------------------

    horcrux_frontend #(

        .ObiCfg    (OBI_CFG),
        .obi_req_t (tb_obi_req_t),
        .obi_rsp_t (tb_obi_rsp_t)

    ) dut (

        .clk_i     (clk),
        .rst_ni    (rst_n),

        .obi_req_i (obi_req),
        .obi_rsp_o (obi_rsp),

        .op_o      (op),

        .a_o       (a),
        .b_o       (b),
        .c_o       (c),

        .start_o   (start),

        // NEW_JM: Software reset connection.
        .soft_rst_o (soft_rst),

        .result_i  (result),
        .done_i    (done)

    );


    // ----------------------------------------------------------------
    // Clock generation: 100 MHz
    // ----------------------------------------------------------------

    initial clk = 1'b0;

    always #5 clk = ~clk;


    // ----------------------------------------------------------------
    // Waveform generation
    // ----------------------------------------------------------------

    initial begin

        $dumpfile("horcrux_frontend.vcd");
        $dumpvars(0, horcrux_frontend_tb);

    end


    // ----------------------------------------------------------------
    // Simulation timeout
    // ----------------------------------------------------------------

    initial begin

        #1000000;
        $fatal(1, "Simulation timed out");

    end


    // ----------------------------------------------------------------
    // Generic assertion task
    // ----------------------------------------------------------------

    task automatic check(
        input logic condition,
        input string description
    );

        if (condition === 1'b1) begin

            pass_count++;

            $display("[PASS] %s", description);

        end else begin

            fail_count++;

            $display("[FAIL] %s", description);

        end

    endtask


    // ----------------------------------------------------------------
    // Generate CTRL register value
    // ----------------------------------------------------------------

    function automatic logic [31:0] ctrl_value(

        input horcrux_insn instruction,
        input logic start_bit

    );

        logic [31:0] value;

        value = '0;

        value[CTRL_OP_MSB:CTRL_OP_LSB] =
            OpWidth'(instruction);

        value[CTRL_START_BIT] = start_bit;

        return value;

    endfunction


    // ----------------------------------------------------------------
    // OBI write transaction
    // ----------------------------------------------------------------

    task automatic obi_write(

        input logic [31:0] address,
        input logic [31:0] data

    );

        @(negedge clk);

        obi_req = '0;

        obi_req.req     = 1'b1;
        obi_req.a.addr  = address;
        obi_req.a.wdata = data;
        obi_req.a.we    = 1'b1;
        obi_req.a.be    = 4'b1111;
        obi_req.a.aid   = '1;

        // NEW_JM: Verify combinational software reset forwarding.

        #1;

        if ((address == CTRL_ADDR) &&
            data[CTRL_SRST_BIT]) begin

            check(
                soft_rst === 1'b1,
                "Software reset asserted during CTRL write"
            );

        end else begin

            check(
                soft_rst === 1'b0,
                "Software reset inactive during normal write"
            );

        end

        // Accept request.

        @(posedge clk);
        #1;

        check(
            obi_rsp.gnt === 1'b1,
            "OBI write grant"
        );

        check(
            obi_rsp.rvalid === 1'b1,
            "OBI write response valid"
        );

        check(
            obi_rsp.r.err === 1'b0,
            "OBI write response error-free"
        );

        check(
            obi_rsp.r.rid === obi_req.a.aid,
            "OBI write response ID"
        );

        // Remove request.

        @(negedge clk);

        obi_req = '0;

        // Allow combinational outputs to settle.

        #1;

        check(
            soft_rst === 1'b0,
            "Software reset inactive after request removed"
        );

    endtask


    // ----------------------------------------------------------------
    // OBI read transaction
    // ----------------------------------------------------------------

    task automatic obi_read(

        input logic [31:0] address,
        input logic [31:0] expected,
        input string description

    );

        @(negedge clk);

        obi_req = '0;

        obi_req.req     = 1'b1;
        obi_req.a.addr  = address;
        obi_req.a.wdata = '0;
        obi_req.a.we    = 1'b0;
        obi_req.a.be    = 4'b1111;
        obi_req.a.aid   = '0;

        @(posedge clk);
        #1;

        check(
            obi_rsp.gnt === 1'b1,
            "OBI read grant"
        );

        check(
            obi_rsp.rvalid === 1'b1,
            "OBI read response valid"
        );

        check(
            obi_rsp.r.err === 1'b0,
            "OBI read response error-free"
        );

        check(
            obi_rsp.r.rid === obi_req.a.aid,
            "OBI read response ID"
        );

        check(
            soft_rst === 1'b0,
            "Software reset inactive during read"
        );

        check(
            obi_rsp.r.rdata === expected,
            $sformatf(
                "%s: expected=0x%08h actual=0x%08h",
                description,
                expected,
                obi_rsp.r.rdata
            )
        );

        @(negedge clk);

        obi_req = '0;

    endtask


    // ----------------------------------------------------------------
    // Verify forwarded operands
    // ----------------------------------------------------------------

    task automatic check_operands(

        input logic [31:0] expected_a,
        input logic [31:0] expected_b,
        input logic [31:0] expected_c

    );

        check(
            a === expected_a,
            $sformatf(
                "Operand A: expected=0x%08h actual=0x%08h",
                expected_a, a
            )
        );

        check(
            b === expected_b,
            $sformatf(
                "Operand B: expected=0x%08h actual=0x%08h",
                expected_b, b
            )
        );

        check(
            c === expected_c,
            $sformatf(
                "Operand C: expected=0x%08h actual=0x%08h",
                expected_c, c
            )
        );

    endtask


    // ----------------------------------------------------------------
    // Simulate execution core completion
    //
    // This task supplies a synthetic result.
    // It does not perform cryptographic calculations.
    // ----------------------------------------------------------------

    task automatic core_complete(

        input logic [31:0] result_value

    );

        @(negedge clk);

        while (start === 1'b1) begin

            @(negedge clk);

        end

        result = result_value;
        done   = 1'b1;

        @(posedge clk);
        #1;

        @(negedge clk);

        done   = 1'b0;
        result = '0;

    endtask


    // ----------------------------------------------------------------
    // Verify one HORCRUX instruction transaction
    // ----------------------------------------------------------------

    task automatic test_operation(

        input horcrux_insn instruction,

        input logic [31:0] operand_a,
        input logic [31:0] operand_b,
        input logic [31:0] operand_c,

        input logic [31:0] expected_result

    );

        $display("");
        $display("----------------------------------------");

        $display(
            "Testing instruction: %s (0x%02h)",
            instruction.name(),
            instruction
        );

        $display("----------------------------------------");


        // Write operands.

        obi_write(RS1_ADDR, operand_a);
        obi_write(RS2_ADDR, operand_b);
        obi_write(RS3_ADDR, operand_c);


        // Write opcode and START.

        obi_write(
            CTRL_ADDR,
            ctrl_value(instruction, 1'b1)
        );


        // Verify signals forwarded to execution core.

        check(
            start === 1'b1,
            "START asserted"
        );

        check(
            op === OpWidth'(instruction),
            "Correct opcode forwarded"
        );

        check_operands(
            operand_a,
            operand_b,
            operand_c
        );


        // Verify START pulse width.

        @(posedge clk);
        #1;

        check(
            start === 1'b0,
            "START deasserted after one cycle"
        );


        // Verify self-clearing CTRL bits.

        obi_read(
            CTRL_ADDR,
            ctrl_value(instruction, 1'b0),
            "CTRL START bit self-cleared"
        );


        // Verify BUSY.

        obi_read(
            STATUS_ADDR,
            STATUS_BUSY,
            "STATUS BUSY"
        );


        // Simulate execution completion.

        core_complete(expected_result);


        // Verify completion and result storage.

        obi_read(
            STATUS_ADDR,
            STATUS_DONE,
            "STATUS DONE"
        );

        obi_read(
            RESULT_ADDR,
            expected_result,
            "RESULT captured"
        );

    endtask


    // ----------------------------------------------------------------
    // Main test sequence
    // ----------------------------------------------------------------

    initial begin

        pass_count = 0;
        fail_count = 0;

        rst_n   = 1'b0;
        obi_req = '0;

        result = '0;
        done   = 1'b0;


        // ============================================================
        // TEST 1: Hardware reset
        // ============================================================

        $display("");
        $display("TEST 1: Hardware reset");

        repeat (3) @(posedge clk);

        @(negedge clk);

        rst_n = 1'b1;

        @(posedge clk);
        #1;

        check(start === 1'b0,
              "START cleared");

        check(soft_rst === 1'b0,
              "Software reset inactive");

        check(op === OpWidth'(nada),
              "Opcode reset to NADA");

        check_operands('0, '0, '0);

        check(obi_rsp.gnt === 1'b1,
              "OBI grant asserted");

        check(obi_rsp.rvalid === 1'b0,
              "OBI response invalid after reset");

        obi_read(
            CTRL_ADDR,
            CTRL_DEFAULT,
            "CTRL reset value"
        );

        obi_read(
            STATUS_ADDR,
            STATUS_DEFAULT,
            "STATUS reset value"
        );

        obi_read(
            RESULT_ADDR,
            RESULT_DEFAULT,
            "RESULT reset value"
        );


        // ============================================================
        // TEST 2: Operand register writes
        // ============================================================

        $display("");
        $display("TEST 2: Operand register writes");

        obi_write(RS1_ADDR, 32'h11111111);
        obi_write(RS2_ADDR, 32'h22222222);
        obi_write(RS3_ADDR, 32'h33333333);

        check_operands(
            32'h11111111,
            32'h22222222,
            32'h33333333
        );

        check(start === 1'b0,
              "Operand writes do not assert START");


        // ============================================================
        // TEST 3: Opcode write without START
        // ============================================================

        $display("");
        $display("TEST 3: Opcode write without START");

        obi_write(
            CTRL_ADDR,
            ctrl_value(keccak_rol32_h, 1'b0)
        );

        check(
            op === OpWidth'(keccak_rol32_h),
            "Keccak opcode forwarded"
        );

        check(
            start === 1'b0,
            "Opcode write does not assert START"
        );

        obi_read(
            STATUS_ADDR,
            STATUS_DEFAULT,
            "STATUS remains idle"
        );

        obi_write(
            CTRL_ADDR,
            ctrl_value(rej_uniform, 1'b0)
        );

        check(
            op === OpWidth'(rej_uniform),
            "Updated opcode forwarded"
        );

        check_operands(
            32'h11111111,
            32'h22222222,
            32'h33333333
        );


        // ============================================================
        // TEST 4: All 32 supported instructions
        //
        // Verify opcode forwarding, operand forwarding,
        // START, BUSY, DONE and result capture.
        // ============================================================

        $display("");
        $display("TEST 4: All HORCRUX instructions");

        for (int i = 0; i < NUM_OPS; i++) begin

            test_operation(

                OPERATIONS[i],

                32'hAAAA0000 + 32'(i),
                32'hBBBB0000 + 32'(i),
                32'hCCCC0000 + 32'(i),

                32'hDEAD0000 + 32'(i)

            );

        end


        // ============================================================
        // TEST 5: Prevent register modification while BUSY
        // ============================================================

        $display("");
        $display("TEST 5: BUSY protection");

        obi_write(RS1_ADDR, 32'h12345678);
        obi_write(RS2_ADDR, 32'h87654321);
        obi_write(RS3_ADDR, 32'hABCDEF01);

        obi_write(
            CTRL_ADDR,
            ctrl_value(montg_k, 1'b1)
        );

        check(
            start === 1'b1,
            "START asserted"
        );

        obi_read(
            STATUS_ADDR,
            STATUS_BUSY,
            "Core is BUSY"
        );


        // Attempt to overwrite operands.

        obi_write(RS1_ADDR, 32'hFFFFFFFF);
        obi_write(RS2_ADDR, 32'hEEEEEEEE);
        obi_write(RS3_ADDR, 32'hDDDDDDDD);


        // Attempt to change opcode.

        obi_write(
            CTRL_ADDR,
            ctrl_value(compress1, 1'b0)
        );

        check_operands(
            32'h12345678,
            32'h87654321,
            32'hABCDEF01
        );

        check(
            op === OpWidth'(montg_k),
            "Opcode protected while BUSY"
        );


        // Attempt to start another operation.

        obi_write(
            CTRL_ADDR,
            ctrl_value(barrett_d, 1'b1)
        );

        check(
            start === 1'b0,
            "Second START rejected while BUSY"
        );

        check(
            op === OpWidth'(montg_k),
            "Original opcode preserved"
        );

        obi_read(
            STATUS_ADDR,
            STATUS_BUSY,
            "Original operation remains BUSY"
        );

        core_complete(32'hCAFEBABE);

        obi_read(
            STATUS_ADDR,
            STATUS_DONE,
            "Original operation completed"
        );

        obi_read(
            RESULT_ADDR,
            32'hCAFEBABE,
            "Original operation result"
        );


        // ============================================================
        // TEST 6: Restart after DONE
        // ============================================================

        $display("");
        $display("TEST 6: Restart after DONE");

        test_operation(

            rej_uniform,

            32'h00000011,
            32'h00000022,
            32'h00000033,

            32'h00332211

        );


        // ============================================================
        // TEST 7: Software reset while BUSY
        //
        // NEW_JM:
        // Verify reset forwarding, cleared STATUS,
        // cleared RESULT and preserved operands/opcode.
        // ============================================================

        $display("");
        $display("TEST 7: Software reset while BUSY");

        obi_write(
            CTRL_ADDR,
            ctrl_value(barrett_k, 1'b1)
        );

        obi_read(
            STATUS_ADDR,
            STATUS_BUSY,
            "BUSY before software reset"
        );

        obi_read(
            RESULT_ADDR,
            32'h00332211,
            "Previous result retained before reset"
        );


        // Reset the active operation.

        obi_write(
            CTRL_ADDR,
            SRST_MASK
        );

        check(
            start === 1'b0,
            "START cleared by software reset"
        );

        check(
            soft_rst === 1'b0,
            "Software reset request ended"
        );

        obi_read(
            STATUS_ADDR,
            STATUS_DEFAULT,
            "STATUS cleared by software reset"
        );

        // NEW_JM: RESULT is now cleared instead of preserved.

        obi_read(
            RESULT_ADDR,
            RESULT_DEFAULT,
            "RESULT cleared by software reset"
        );


        // Verify opcode and operands are preserved.

        check(
            op === OpWidth'(barrett_k),
            "Opcode preserved by software reset"
        );

        obi_read(
            CTRL_ADDR,
            ctrl_value(barrett_k, 1'b0),
            "CTRL preserved and reset bit self-cleared"
        );

        check_operands(
            32'h00000011,
            32'h00000022,
            32'h00000033
        );


        // ============================================================
        // TEST 8: Unexpected DONE while idle
        // ============================================================

        $display("");
        $display("TEST 8: Unexpected DONE while idle");

        core_complete(32'hFFFFFFFF);

        obi_read(
            STATUS_ADDR,
            STATUS_DEFAULT,
            "Unexpected DONE ignored"
        );

        // NEW_JM: Result must remain zero following reset.

        obi_read(
            RESULT_ADDR,
            RESULT_DEFAULT,
            "Unexpected result ignored"
        );


        // ============================================================
        // TEST 9: Restart after software reset
        // ============================================================

        $display("");
        $display("TEST 9: Restart after software reset");

        test_operation(

            compress4,

            32'h11112222,
            32'h33334444,
            32'h55556666,

            32'hABCD1234

        );


        // ============================================================
        // TEST 10: Write-only operand registers
        // ============================================================

        $display("");
        $display("TEST 10: Write-only registers");

        obi_read(
            RS1_ADDR,
            32'b0,
            "RS1 read returns zero"
        );

        obi_read(
            RS2_ADDR,
            32'b0,
            "RS2 read returns zero"
        );

        obi_read(
            RS3_ADDR,
            32'b0,
            "RS3 read returns zero"
        );


        // ============================================================
        // TEST 11: Read-only register protection
        // ============================================================

        $display("");
        $display("TEST 11: Read-only registers");

        obi_write(
            STATUS_ADDR,
            32'hFFFFFFFF
        );

        obi_write(
            RESULT_ADDR,
            32'hFFFFFFFF
        );

        obi_read(
            STATUS_ADDR,
            STATUS_DONE,
            "STATUS write ignored"
        );

        obi_read(
            RESULT_ADDR,
            32'hABCD1234,
            "RESULT write ignored"
        );


        // ============================================================
        // TEST 12: Unmapped register addresses
        // ============================================================

        $display("");
        $display("TEST 12: Unmapped registers");

        obi_write(
            32'h00000018,
            32'hFFFFFFFF
        );

        obi_read(
            32'h00000018,
            32'b0,
            "Unmapped address 0x18"
        );

        obi_read(
            32'h0000001C,
            32'b0,
            "Unmapped address 0x1C"
        );


        // ============================================================
        // TEST 13: Idle OBI response
        // ============================================================

        $display("");
        $display("TEST 13: Idle OBI response");

        repeat (2) @(posedge clk);

        #1;

        check(
            obi_rsp.rvalid === 1'b0,
            "No response without request"
        );

        check(
            obi_rsp.gnt === 1'b1,
            "Grant remains asserted"
        );

        check(
            soft_rst === 1'b0,
            "Software reset inactive while idle"
        );


        // ============================================================
        // TEST 14: Software reset while DONE
        //
        // NEW_JM: Verify reset also works when no operation
        // is currently active.
        // ============================================================

        $display("");
        $display("TEST 14: Software reset while DONE");

        obi_read(
            STATUS_ADDR,
            STATUS_DONE,
            "DONE before software reset"
        );

        obi_write(
            CTRL_ADDR,
            SRST_MASK
        );

        obi_read(
            STATUS_ADDR,
            STATUS_DEFAULT,
            "DONE cleared by software reset"
        );

        obi_read(
            RESULT_ADDR,
            RESULT_DEFAULT,
            "Completed result cleared by software reset"
        );

        check(
            op === OpWidth'(compress4),
            "Opcode preserved"
        );

        check_operands(
            32'h11112222,
            32'h33334444,
            32'h55556666
        );


        // ============================================================
        // TEST 15: Software reset priority over START
        //
        // NEW_JM: Write START and SRST simultaneously.
        // Software reset must take priority.
        // ============================================================

        $display("");
        $display("TEST 15: Software reset priority");

        obi_write(

            CTRL_ADDR,

            ctrl_value(rej_uniform, 1'b1)
            | SRST_MASK

        );

        check(
            start === 1'b0,
            "Software reset overrides START"
        );

        check(
            op === OpWidth'(compress4),
            "Software reset prevents opcode overwrite"
        );

        obi_read(
            STATUS_ADDR,
            STATUS_DEFAULT,
            "STATUS remains idle"
        );

        obi_read(
            RESULT_ADDR,
            RESULT_DEFAULT,
            "RESULT remains cleared"
        );


        // ============================================================
        // TEST 16: Software reset priority over DONE
        //
        // NEW_JM: Simulate a core completion on the same
        // clock edge that accepts software reset.
        // ============================================================

        $display("");
        $display("TEST 16: Software reset versus DONE");

        obi_write(
            CTRL_ADDR,
            ctrl_value(karats_1, 1'b1)
        );

        obi_read(
            STATUS_ADDR,
            STATUS_BUSY,
            "BUSY before simultaneous reset and DONE"
        );


        // Drive software reset and DONE simultaneously.

        @(negedge clk);

        obi_req = '0;

        obi_req.req     = 1'b1;
        obi_req.a.addr  = CTRL_ADDR;
        obi_req.a.wdata = SRST_MASK;
        obi_req.a.we    = 1'b1;
        obi_req.a.be    = 4'b1111;
        obi_req.a.aid   = '1;

        result = 32'hDEADBEEF;
        done   = 1'b1;

        #1;

        check(
            soft_rst === 1'b1,
            "Software reset forwarded during DONE"
        );

        @(posedge clk);
        #1;

        check(
            obi_rsp.gnt === 1'b1,
            "Reset write accepted"
        );

        check(
            obi_rsp.rvalid === 1'b1,
            "Reset write response valid"
        );

        check(
            obi_rsp.r.err === 1'b0,
            "Reset write error-free"
        );

        check(
            obi_rsp.r.rid === obi_req.a.aid,
            "Reset write response ID"
        );

        @(negedge clk);

        obi_req = '0;

        result = '0;
        done   = 1'b0;

        #1;

        check(
            soft_rst === 1'b0,
            "Software reset request ended"
        );

        obi_read(
            STATUS_ADDR,
            STATUS_DEFAULT,
            "Software reset overrides DONE"
        );

        obi_read(
            RESULT_ADDR,
            RESULT_DEFAULT,
            "Simultaneous completion result discarded"
        );


        // ============================================================
        // TEST 17: Reset during START pulse
        //
        // NEW_JM: Back-to-back CTRL writes.
        // Verify reset can cancel an operation before
        // the execution core samples START.
        // ============================================================

        $display("");
        $display("TEST 17: Reset during START pulse");

        @(negedge clk);

        obi_req = '0;

        obi_req.req     = 1'b1;
        obi_req.a.addr  = CTRL_ADDR;
        obi_req.a.wdata =
            ctrl_value(karats_2, 1'b1);

        obi_req.a.we  = 1'b1;
        obi_req.a.be  = 4'b1111;
        obi_req.a.aid = '0;

        @(posedge clk);
        #1;

        check(
            start === 1'b1,
            "START asserted before cancellation"
        );

        check(
            obi_rsp.rvalid === 1'b1,
            "START write response valid"
        );


        // Immediately issue software reset.

        @(negedge clk);

        obi_req.a.wdata = SRST_MASK;
        obi_req.a.aid   = '1;

        #1;

        check(
            soft_rst === 1'b1,
            "Reset forwarded while START is active"
        );

        check(
            start === 1'b1,
            "Registered START active before reset edge"
        );

        @(posedge clk);
        #1;

        check(
            start === 1'b0,
            "START cancelled at reset edge"
        );

        check(
            obi_rsp.rvalid === 1'b1,
            "Back-to-back reset response valid"
        );

        check(
            obi_rsp.r.rid === obi_req.a.aid,
            "Back-to-back response ID correct"
        );

        @(negedge clk);

        obi_req = '0;

        #1;

        check(
            soft_rst === 1'b0,
            "Reset request removed"
        );

        obi_read(
            STATUS_ADDR,
            STATUS_DEFAULT,
            "Cancelled operation returns to idle"
        );

        obi_read(
            RESULT_ADDR,
            RESULT_DEFAULT,
            "Cancelled operation has no result"
        );


        // ============================================================
        // TEST 18: Restart after cancellation
        // ============================================================

        $display("");
        $display("TEST 18: Restart after cancellation");

        test_operation(

            rej_uniform,

            32'h000000AA,
            32'h000000BB,
            32'h000000CC,

            32'h004CBBAA

        );


        // ============================================================
        // TEST 19: Final hardware reset
        // ============================================================

        $display("");
        $display("TEST 19: Final hardware reset");

        @(negedge clk);

        rst_n   = 1'b0;
        obi_req = '0;

        result = '0;
        done   = 1'b0;

        repeat (2) @(posedge clk);

        @(negedge clk);

        rst_n = 1'b1;

        @(posedge clk);
        #1;

        check(
            start === 1'b0,
            "START cleared"
        );

        check(
            soft_rst === 1'b0,
            "Software reset inactive"
        );

        check(
            op === OpWidth'(nada),
            "Opcode reset to NADA"
        );

        check_operands('0, '0, '0);

        obi_read(
            CTRL_ADDR,
            CTRL_DEFAULT,
            "CTRL reset value"
        );

        obi_read(
            STATUS_ADDR,
            STATUS_DEFAULT,
            "STATUS reset value"
        );

        obi_read(
            RESULT_ADDR,
            RESULT_DEFAULT,
            "RESULT reset value"
        );


        // ============================================================
        // Final test summary
        // ============================================================

        $display("");
        $display("========================================");
        $display("HORCRUX FRONTEND TEST SUMMARY");
        $display("========================================");
        $display("Passed : %0d", pass_count);
        $display("Failed : %0d", fail_count);
        $display("Total  : %0d", pass_count + fail_count);
        $display("========================================");

        if (fail_count == 0) begin

            $display("ALL FRONTEND TESTS PASSED");

            $finish;

        end else begin

            $fatal(1, "FRONTEND TESTS FAILED");

        end

    end

endmodule
