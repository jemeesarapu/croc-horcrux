
`timescale 1ns/1ps

module horcrux_frontend_tb;

  import horcrux_pkg::*;

  localparam obi_pkg::obi_cfg_t OBI_CFG = obi_pkg::ObiDefaultConfig;
  localparam int ID_WIDTH = OBI_CFG.IdWidth;

  // ------------------------------------------------------------
  // OBI interface types
  // ------------------------------------------------------------

  typedef struct packed {
    logic [31:0]          addr;
    logic [31:0]          wdata;
    logic                 we;
    logic [3:0]           be;
    logic [ID_WIDTH-1:0]  aid;
  } tb_obi_a_t;

  typedef struct packed {
    tb_obi_a_t a;
    logic      req;
  } tb_obi_req_t;

  typedef struct packed {
    logic [31:0]          rdata;
    logic [ID_WIDTH-1:0]  rid;
    logic                 err;
  } tb_obi_r_t;

  typedef struct packed {
    logic       gnt;
    logic       rvalid;
    tb_obi_r_t  r;
  } tb_obi_rsp_t;

  // ------------------------------------------------------------
  // DUT signals
  // ------------------------------------------------------------

  logic clk;
  logic rst_n;

  tb_obi_req_t obi_req;
  tb_obi_rsp_t obi_rsp;

  logic [OpWidth-1:0] op;
  logic [RegWidth-1:0] a, b, c;
  logic start;

  logic [RegWidth-1:0] result;
  logic done;

  // ------------------------------------------------------------
  // DUT
  // ------------------------------------------------------------

  horcrux_frontend #(
    .ObiCfg(OBI_CFG),
    .obi_req_t(tb_obi_req_t),
    .obi_rsp_t(tb_obi_rsp_t)
  ) dut (
    .clk_i(clk),
    .rst_ni(rst_n),

    .obi_req_i(obi_req),
    .obi_rsp_o(obi_rsp),

    .op_o(op),
    .a_o(a),
    .b_o(b),
    .c_o(c),
    .start_o(start),

    .result_i(result),
    .done_i(done)
  );

  // ------------------------------------------------------------
  // Clock
  // ------------------------------------------------------------

  initial clk = 0;
  always #5 clk = ~clk;

  // ------------------------------------------------------------
  // Test counters and checking
  // ------------------------------------------------------------

  integer tests_passed = 0;
  integer tests_failed = 0;

  task automatic check(
    input logic condition,
    input string description
  );
    begin
      if (condition) begin
        $display("[PASS] %s", description);
        tests_passed++;
      end else begin
        $error("[FAIL] %s", description);
        tests_failed++;
      end
    end
  endtask

  // ------------------------------------------------------------
  // OBI write transaction
  // ------------------------------------------------------------

  task automatic obi_write(
    input logic [31:0] addr,
    input logic [31:0] data
  );
    begin
      @(negedge clk);

      obi_req.req       = 1'b1;
      obi_req.a.addr    = addr;
      obi_req.a.wdata   = data;
      obi_req.a.we      = 1'b1;
      obi_req.a.be      = 4'b1111;
      obi_req.a.aid     = '0;

      @(posedge clk);
      #1;

      if (!obi_rsp.gnt)
        $fatal(1, "OBI write was not granted");

      @(negedge clk);
      obi_req.req = 1'b0;
      obi_req.a.we = 1'b0;

      @(posedge clk);
      #1;

      check(obi_rsp.rvalid, "OBI write response valid");
      check(!obi_rsp.r.err, "OBI write response has no error");
    end
  endtask

  // ------------------------------------------------------------
  // OBI read transaction
  // ------------------------------------------------------------

  task automatic obi_read(
    input logic [31:0] addr,
    input logic [31:0] expected,
    input string description
  );
    begin
      @(negedge clk);

      obi_req.req       = 1'b1;
      obi_req.a.addr    = addr;
      obi_req.a.wdata   = '0;
      obi_req.a.we      = 1'b0;
      obi_req.a.be      = 4'b1111;
      obi_req.a.aid     = '0;

      @(posedge clk);
      #1;

      if (!obi_rsp.gnt)
        $fatal(1, "OBI read was not granted");

      @(negedge clk);
      obi_req.req = 1'b0;

      #1;

      check(obi_rsp.rvalid, "OBI read response valid");
      check(obi_rsp.r.rdata === expected, description);
      check(!obi_rsp.r.err, "OBI read response has no error");

      @(posedge clk);
    end
  endtask

  // ------------------------------------------------------------
  // Test sequence
  // ------------------------------------------------------------

  initial begin

    $dumpfile("horcrux_frontend.vcd");
    $dumpvars(0, horcrux_frontend_tb);

    obi_req = '0;
    result  = '0;
    done    = 1'b0;
    rst_n   = 1'b0;

    // ==========================================================
    // TEST 1: Reset
    // ==========================================================

    repeat (3) @(posedge clk);
    @(negedge clk);
    rst_n = 1'b1;

    @(posedge clk);
    #1;

    check(start == 0, "Reset: start is low");
    check(op == 0, "Reset: opcode is zero");
    check(a == 0 && b == 0 && c == 0,
          "Reset: operands are zero");

    obi_read(32'h04, STATUS_DEFAULT, "Reset: STATUS = IDLE");
    obi_read(32'h14, RESULT_DEFAULT, "Reset: RESULT = 0");

    // ==========================================================
    // TEST 2: Register writes and opcode readback
    // ==========================================================

    obi_write(32'h00, (32'h01 << 8));
    obi_write(32'h08, 32'h12345678);
    obi_write(32'h0C, 32'hABCDEF01);
    obi_write(32'h10, 32'hDEADBEEF);

    obi_read(32'h00, 32'h00000100,
             "CTRL readback: OP_MODRED");

    check(a == 32'h12345678, "MODRED: operand A = RS1");
    check(b == 32'hABCDEF01, "MODRED: operand B = RS2");
    check(c == 0, "MODRED: operand C forced to zero");

    // ==========================================================
    // TEST 3: KECCAK operand mux
    // ==========================================================

    obi_write(32'h00, (32'h02 << 8));

    check(op == OP_KECCAK, "KECCAK opcode selected");
    check(a == 32'h12345678, "KECCAK: A = RS1");
    check(b == 32'hABCDEF01, "KECCAK: B = RS2");
    check(c == 32'hDEADBEEF, "KECCAK: C = RS3");

    // ==========================================================
    // TEST 4: REJSAMP operand mux
    // ==========================================================

    obi_write(32'h00, (32'h03 << 8));

    check(op == OP_REJSAMP, "REJSAMP opcode selected");
    check(a == 32'h12345678, "REJSAMP: A = RS1");
    check(b == 32'hDEADBEEF, "REJSAMP: B = RS3");
    check(c == 0, "REJSAMP: C forced to zero");

    // ==========================================================
    // TEST 5: Start and BUSY status
    // ==========================================================

    obi_write(32'h00, (32'h01 << 8) | 32'h1);

    // START must be a one-cycle pulse
    @(posedge clk);
    #1;

    check(start == 0, "START pulse has ended");

    obi_read(32'h04, STATUS_BUSY, "STATUS = BUSY");

    // ==========================================================
    // TEST 6: Writes ignored while busy
    // ==========================================================

    obi_write(32'h08, 32'hFFFFFFFF);

    check(a == 32'h12345678,
          "RS1 write ignored while BUSY");

    obi_write(32'h00, (32'h02 << 8));

    check(op == OP_MODRED,
          "CTRL write ignored while BUSY");

    // ==========================================================
    // TEST 7: Core completes and result commits
    // ==========================================================

    @(negedge clk);
    result = 32'hCAFEBABE;
    done   = 1'b1;

    @(posedge clk);
    #1;

    check(start == 0, "START remains low after completion");

    // Clear core done
    @(negedge clk);
    done = 1'b0;

    obi_read(32'h04, STATUS_DONE, "STATUS = DONE");
    obi_read(32'h14, 32'hCAFEBABE,
             "RESULT contains committed core result");

    // ==========================================================
    // TEST 8: START clears DONE
    // ==========================================================

    obi_write(32'h00, (32'h01 << 8) | 32'h1);

    obi_read(32'h04, STATUS_BUSY,
             "New START clears DONE and sets BUSY");

    // Complete second operation
    @(negedge clk);
    result = 32'h11223344;
    done   = 1'b1;

    @(posedge clk);
    #1;

    @(negedge clk);
    done = 1'b0;

    obi_read(32'h14, 32'h11223344,
             "Second operation commits new result");

    obi_read(32'h04, STATUS_DONE,
             "Second operation reaches DONE");

    // ==========================================================
    // TEST 9: Soft reset while BUSY
    // ==========================================================

    obi_write(32'h00, (32'h01 << 8) | 32'h1);

    obi_read(32'h04, STATUS_BUSY,
             "Precondition: BUSY before soft reset");

    obi_write(32'h00, 32'h2);

    obi_read(32'h04, STATUS_DEFAULT,
             "Soft reset clears BUSY/DONE");

    check(op == OP_MODRED,
          "Soft reset preserves stored opcode");

    // ==========================================================
    // TEST 10: Write-only registers
    // ==========================================================

    obi_read(32'h08, 32'h0,
             "RS1 reads as zero");

    obi_read(32'h0C, 32'h0,
             "RS2 reads as zero");

    obi_read(32'h10, 32'h0,
             "RS3 reads as zero");

    // ==========================================================
    // TEST 11: Unmapped register
    // ==========================================================

    obi_read(32'h18, 32'h0,
             "Unmapped address returns zero");

    // ==========================================================
    // SUMMARY
    // ==========================================================

    $display("");
    $display("====================================");
    $display(" HORCRUX FRONTEND TEST SUMMARY");
    $display("====================================");
    $display("Passed: %0d", tests_passed);
    $display("Failed: %0d", tests_failed);
    $display("====================================");

    if (tests_failed != 0)
      $fatal(1, "HORCRUX FRONTEND TEST FAILED");

    $display("ALL TESTS PASSED");
    $finish;

  end

endmodule
