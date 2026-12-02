`timescale 1ns / 1ps

module keccak32_tb;

    localparam int STATE_WORDS = 50;
    localparam int NUM_ROUNDS  = 24;
    localparam int CLK_PERIOD  = 50; // 20 MHz

    logic        clk;
    logic        rst_n;
    logic        soft_rst;
    logic        start;
    logic        busy;
    logic        done;

    logic        state_we;
    logic [5:0]  state_addr;
    logic [31:0] state_wdata;
    logic [5:0]  state_raddr;
    logic [31:0] state_rdata;

    logic [31:0] input_state    [0:49];
    logic [31:0] expected_state [0:49];

    int pass_count = 0;
    int no_pass_count = 0;

    // ------------------------------------------------------------
    // DUT
    // ------------------------------------------------------------

    keccak32 dut (
        .clk_i         (clk),
        .rst_ni        (rst_n),
        .soft_rst_i    (soft_rst),

        .start_i       (start),
        .busy_o        (busy),
        .done_o        (done),

        .state_we_i    (state_we),
        .state_addr_i  (state_addr),
        .state_wdata_i (state_wdata),
        .state_raddr_i (state_raddr),
        .state_rdata_o (state_rdata)
    );

    // ------------------------------------------------------------
    // Clock generation
    // ------------------------------------------------------------

    initial clk = 1'b0;

    always #(CLK_PERIOD/2) clk = ~clk;

    // ------------------------------------------------------------
    // Keccak reference constants
    // ------------------------------------------------------------

    localparam logic [63:0] RC [0:23] = '{
        64'h0000000000000001,
        64'h0000000000008082,
        64'h800000000000808A,
        64'h8000000080008000,
        64'h000000000000808B,
        64'h0000000080000001,
        64'h8000000080008081,
        64'h8000000000008009,
        64'h000000000000008A,
        64'h0000000000000088,
        64'h0000000080008009,
        64'h000000008000000A,
        64'h000000008000808B,
        64'h800000000000008B,
        64'h8000000000008089,
        64'h8000000000008003,
        64'h8000000000008002,
        64'h8000000000000080,
        64'h000000000000800A,
        64'h800000008000000A,
        64'h8000000080008081,
        64'h8000000000008080,
        64'h0000000080000001,
        64'h8000000080008008
    };

    localparam int RHO [0:24] = '{
         0,  1, 62, 28, 27,
        36, 44,  6, 55, 20,
         3, 10, 43, 25, 39,
        41, 45, 15, 21,  8,
        18,  2, 61, 56, 14
    };

    // Known-answer vector:
    // Keccak-f[1600] applied to an all-zero state.

    localparam logic [63:0] ZERO_KAT [0:24] = '{
        64'hF1258F7940E1DDE7,
        64'h84D5CCF933C0478A,
        64'hD598261EA65AA9EE,
        64'hBD1547306F80494D,
        64'h8B284E056253D057,
        64'hFF97A42D7F8E6FD4,
        64'h90FEE5A0A44647C4,
        64'h8C5BDA0CD6192E76,
        64'hAD30A6F71B19059C,
        64'h30935AB7D08FFC64,
        64'hEB5AA93F2317D635,
        64'hA9A6E6260D712103,
        64'h81A57C16DBCF555F,
        64'h43B831CD0347C826,
        64'h01F22F1A11A5569F,
        64'h05E5635A21D9AE61,
        64'h64BEFEF28CC970F2,
        64'h613670957BC46611,
        64'hB87C5A554FD00ECB,
        64'h8C3EE88A1CCF32C8,
        64'h940C7922AE3A2614,
        64'h1841F924A2C509E4,
        64'h16F53526E70465C2,
        64'h75F644E97F30A13B,
        64'hEAF1FF7B5CECA249
    };

    // ------------------------------------------------------------
    // 64-bit reference rotation
    // ------------------------------------------------------------

    function automatic logic [63:0] rol64(
        input logic [63:0] value,
        input int shift
    );
        if (shift == 0)
            return value;
        else
            return (value << shift) |
                   (value >> (64-shift));
    endfunction

    // ------------------------------------------------------------
    // Reference Keccak-f[1600] permutation
    //
    // Uses 64-bit lanes instead of the DUT's split 32-bit lanes.
    // ------------------------------------------------------------

    task automatic keccak_reference(
        input  logic [31:0] in_words  [0:49],
        output logic [31:0] out_words [0:49]
    );

        logic [63:0] a [0:24];
        logic [63:0] b [0:24];
        logic [63:0] c [0:4];
        logic [63:0] d [0:4];

        // Convert 32-bit words into 64-bit lanes

        for (int i = 0; i < 25; i++) begin
            a[i] = {
                in_words[2*i+1],
                in_words[2*i]
            };
        end

        for (int r = 0; r < NUM_ROUNDS; r++) begin

            // Theta

            for (int x = 0; x < 5; x++) begin
                c[x] = a[x]    ^
                       a[x+5]  ^
                       a[x+10] ^
                       a[x+15] ^
                       a[x+20];
            end

            for (int x = 0; x < 5; x++) begin
                d[x] = c[(x+4)%5] ^
                       rol64(c[(x+1)%5], 1);
            end

            for (int y = 0; y < 5; y++) begin
                for (int x = 0; x < 5; x++) begin
                    a[x+5*y] ^= d[x];
                end
            end

            // Rho and Pi

            for (int y = 0; y < 5; y++) begin
                for (int x = 0; x < 5; x++) begin
                    b[y+5*((2*x+3*y)%5)] =
                        rol64(a[x+5*y], RHO[x+5*y]);
                end
            end

            // Chi

            for (int y = 0; y < 5; y++) begin
                for (int x = 0; x < 5; x++) begin

                    a[x+5*y] =
                        b[x+5*y] ^
                        ((~b[((x+1)%5)+5*y]) &
                           b[((x+2)%5)+5*y]);

                end
            end

            // Iota

            a[0] ^= RC[r];

        end

        // Convert back into 32-bit words

        for (int i = 0; i < 25; i++) begin
            out_words[2*i]   = a[i][31:0];
            out_words[2*i+1] = a[i][63:32];
        end

    endtask

    // ------------------------------------------------------------
    // Test result checker
    // ------------------------------------------------------------

    task automatic check(
        input logic condition,
        input string message
    );

        if (condition === 1'b1) begin
            pass_count++;
        end else begin
            no_pass_count++;
            $display("No_pass: %s", message);
        end

    endtask

    // ------------------------------------------------------------
    // Write one state word
    // ------------------------------------------------------------

    task automatic write_word(
        input logic [5:0]  addr,
        input logic [31:0] data
    );

        @(negedge clk);

        state_we    = 1'b1;
        state_addr  = addr;
        state_wdata = data;

        @(negedge clk);

        state_we = 1'b0;

    endtask

    // ------------------------------------------------------------
    // Read one state word
    // ------------------------------------------------------------

    task automatic read_word(
        input  logic [5:0]  addr,
        output logic [31:0] data
    );

        state_raddr = addr;

        #1;

        data = state_rdata;

    endtask

    // ------------------------------------------------------------
    // Load all 50 state words
    // ------------------------------------------------------------

    task automatic load_state;

        for (int i = 0; i < STATE_WORDS; i++) begin
            write_word(6'(i), input_state[i]);
        end

    endtask

    // ------------------------------------------------------------
    // Compare all 50 state words
    // ------------------------------------------------------------

    task automatic compare_state(
        input string test_name
    );

        logic [31:0] actual;

        for (int i = 0; i < STATE_WORDS; i++) begin

            read_word(6'(i), actual);

            check(
                actual === expected_state[i],
                $sformatf(
                    "%s word %0d: expected=%08h actual=%08h",
                    test_name,
                    i,
                    expected_state[i],
                    actual
                )
            );

        end

    endtask

    // ------------------------------------------------------------
    // Soft reset
    // ------------------------------------------------------------

    task automatic apply_soft_reset;

        @(negedge clk);

        soft_rst = 1'b1;

        @(posedge clk);
        #1;

        check(!busy, "BUSY cleared by soft reset");
        check(!done, "DONE cleared by soft reset");

        @(negedge clk);

        soft_rst = 1'b0;

    endtask

    // ------------------------------------------------------------
    // Start permutation
    // ------------------------------------------------------------

    task automatic start_permutation;

        @(negedge clk);

        start = 1'b1;

        @(posedge clk);
        #1;

        check(busy,  "BUSY asserted after START");
        check(!done, "DONE cleared after START");

        @(negedge clk);

        start = 1'b0;

    endtask

    // ------------------------------------------------------------
    // Wait for permutation completion
    // ------------------------------------------------------------

    task automatic wait_permutation;

        int cycles;

        cycles = 0;

        while (!done && cycles < 100) begin

            @(posedge clk);
            #1;

            cycles++;

            if (cycles < NUM_ROUNDS) begin
                check(busy,  "BUSY during permutation");
                check(!done, "No premature DONE");
            end

        end

        check(done,  "Permutation completed");
        check(!busy, "BUSY cleared after completion");

        check(
            cycles == NUM_ROUNDS,
            $sformatf(
                "Expected 24 cycles, measured %0d",
                cycles
            )
        );

        $display("Permutation cycles: %0d", cycles);

    endtask

    // ------------------------------------------------------------
    // Check that state is entirely zero
    // ------------------------------------------------------------

    task automatic check_zero_state(
        input string test_name
    );

        for (int i = 0; i < STATE_WORDS; i++) begin
            expected_state[i] = 32'h00000000;
        end

        compare_state(test_name);

    endtask

    // ------------------------------------------------------------
    // Main test sequence
    // ------------------------------------------------------------

    initial begin

        logic [31:0] actual;

        rst_n       = 1'b0;
        soft_rst    = 1'b0;
        start       = 1'b0;
        state_we    = 1'b0;
        state_addr  = '0;
        state_wdata = '0;
        state_raddr = '0;

        repeat (3) @(negedge clk);

        rst_n = 1'b1;

        $display("");
        $display("========================================");
        $display("KECCAK32 STANDALONE VERIFICATION");
        $display("========================================");

        // ========================================================
        // TEST 1: Global reset
        // ========================================================

        $display("TEST 1: Global reset");

        check(!busy, "BUSY after global reset");
        check(!done, "DONE after global reset");

        check_zero_state("Global reset");

        // ========================================================
        // TEST 2: All-zero known-answer vector
        // ========================================================

        $display("TEST 2: All-zero known-answer vector");

        for (int i = 0; i < 25; i++) begin
            expected_state[2*i]   = ZERO_KAT[i][31:0];
            expected_state[2*i+1] = ZERO_KAT[i][63:32];
        end

        start_permutation();
        wait_permutation();

        compare_state("Zero KAT");

        // ========================================================
        // TEST 3: Consecutive permutation without reset
        // ========================================================

        $display("TEST 3: Consecutive permutation");

        for (int i = 0; i < STATE_WORDS; i++) begin
            input_state[i] = expected_state[i];
        end

        keccak_reference(input_state, expected_state);

        start_permutation();
        wait_permutation();

        compare_state("Consecutive permutation");

        // ========================================================
        // TEST 4: Incrementing input pattern
        // ========================================================

        $display("TEST 4: Incrementing input pattern");

        for (int i = 0; i < STATE_WORDS; i++) begin
            input_state[i] = 32'(i);
        end

        load_state();

        keccak_reference(input_state, expected_state);

        start_permutation();
        wait_permutation();

        compare_state("Incrementing pattern");

        // ========================================================
        // TEST 5: All-one input
        // ========================================================

        $display("TEST 5: All-one input");

        for (int i = 0; i < STATE_WORDS; i++) begin
            input_state[i] = 32'hFFFFFFFF;
        end

        load_state();

        keccak_reference(input_state, expected_state);

        start_permutation();
        wait_permutation();

        compare_state("All-one input");

        // ========================================================
        // TEST 6: Random input vectors
        // ========================================================

        $display("TEST 6: Random input vectors");

        for (int test_num = 0; test_num < 10; test_num++) begin

            for (int i = 0; i < STATE_WORDS; i++) begin
                input_state[i] = $urandom;
            end

            load_state();

            keccak_reference(input_state, expected_state);

            start_permutation();
            wait_permutation();

            compare_state(
                $sformatf("Random vector %0d", test_num)
            );

        end

        // ========================================================
        // TEST 7: Write protection while BUSY
        // ========================================================

        $display("TEST 7: BUSY write protection");

        for (int i = 0; i < STATE_WORDS; i++) begin
            input_state[i] = $urandom;
        end

        load_state();

        keccak_reference(input_state, expected_state);

        start_permutation();

        // Attempt an illegal state write during round 0

        state_we    = 1'b1;
        state_addr  = 6'd0;
        state_wdata = 32'hDEADBEEF;

        @(negedge clk);

        state_we = 1'b0;

        // Wait for remaining rounds

        repeat (23) @(negedge clk);

        check(done,  "DONE after protected execution");
        check(!busy, "BUSY cleared after protected execution");

        compare_state("BUSY write protection");

        // ========================================================
        // TEST 8: Soft reset while idle
        // ========================================================

        $display("TEST 8: Idle soft reset");

        apply_soft_reset();

        check_zero_state("Idle soft reset");

        // ========================================================
        // TEST 9: Soft reset during execution
        // ========================================================

        $display("TEST 9: Active soft reset");

        for (int i = 0; i < STATE_WORDS; i++) begin
            input_state[i] = $urandom;
        end

        load_state();

        start_permutation();

        repeat (5) @(negedge clk);

        check(busy, "BUSY before active soft reset");

        apply_soft_reset();

        check_zero_state("Active soft reset");

        repeat (30) @(negedge clk);

        check(!busy, "Permutation remained aborted");
        check(!done, "No stale DONE after reset");

        // ========================================================
        // TEST 10: Invalid state addresses
        // ========================================================

        $display("TEST 10: Invalid state addresses");

        for (int i = 50; i < 64; i++) begin

            write_word(6'(i), 32'hDEADBEEF);

            read_word(6'(i), actual);

            check(
                actual === 32'h00000000,
                $sformatf("Invalid address %0d", i)
            );

        end

        check_zero_state("Invalid address write protection");

        // ========================================================
        // TEST 11: Restart after soft reset
        // ========================================================

        $display("TEST 11: Restart after soft reset");

        for (int i = 0; i < 25; i++) begin
            expected_state[2*i]   = ZERO_KAT[i][31:0];
            expected_state[2*i+1] = ZERO_KAT[i][63:32];
        end

        start_permutation();
        wait_permutation();

        compare_state("Restart after reset");

        // ========================================================
        // Final results
        // ========================================================

        $display("");
        $display("========================================");
        $display("KECCAK32 TEST SUMMARY");
        $display("========================================");

        $display("Total checks : %0d",
                 pass_count + no_pass_count);

        $display("Passed       : %0d", pass_count);
        $display("No_pass      : %0d", no_pass_count);

        if (no_pass_count == 0) begin
            $display("KECCAK32 VERIFICATION SUCCESS");
            $finish;
        end else begin
            $fatal(1, "KECCAK32 VERIFICATION ERROR");
        end

    end

    // ------------------------------------------------------------
    // Simulation watchdog
    // ------------------------------------------------------------

    initial begin

        #10_000_000;

        $fatal(1, "Simulation timeout");

    end

endmodule
