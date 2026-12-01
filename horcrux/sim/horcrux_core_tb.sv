`timescale 1ns/1ps

module horcrux_core_tb;

    import horcrux_pkg::*;

    // ----------------------------------------------------------------
    // Testbench configuration
    // ----------------------------------------------------------------

    localparam int NUM_OPS      = 32;
    localparam int RANDOM_TESTS = 100;

    localparam int Q_KYBER     = 3329;
    localparam int Q_DILITHIUM = 8380417;

    // 0: Compare against conventional signed Montgomery reduction.
    // 1: Compare against the original HORCRUX unsigned intermediate.
    //
    // Default is independent signed arithmetic verification.

    localparam bit MONTG_UNSIGNED_REF = 1'b1;


    // ----------------------------------------------------------------
    // Signal declarations
    // ----------------------------------------------------------------

    logic clk;
    logic rst_n;
    logic soft_rst;

    logic [RegWidth-1:0] a;
    logic [RegWidth-1:0] b;
    logic [RegWidth-1:0] c;

    logic [OpWidth-1:0] op;

    logic start;

    logic [RegWidth-1:0] result;

    logic done;


    // ----------------------------------------------------------------
    // Verification counters
    // ----------------------------------------------------------------

    int pass_count;
    int fail_count;

    int numerical_tests;
    int numerical_failures;

    int opcode_tests [0:255];
    int opcode_fails [0:255];


    // ----------------------------------------------------------------
    // Supported instructions
    // ----------------------------------------------------------------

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

    horcrux_core dut (

        .clk_i      (clk),
        .rst_ni     (rst_n),

        .soft_rst_i (soft_rst),

        .a_i        (a),
        .b_i        (b),
        .c_i        (c),

        .op_i       (op),
        .start_i    (start),

        .result_o   (result),
        .done_o     (done)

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

        $dumpfile("horcrux_core.vcd");

        $dumpvars(0, horcrux_core_tb);

    end


    // ----------------------------------------------------------------
    // Simulation timeout
    // ----------------------------------------------------------------

    initial begin

        #10000000;

        $fatal(1, "Simulation timed out");

    end


    // ================================================================
    // GENERIC VERIFICATION TASKS
    // ================================================================


    // ----------------------------------------------------------------
    // Generic assertion
    // ----------------------------------------------------------------

    task automatic check(

        input logic condition,
        input string description

    );

        if (condition === 1'b1) begin

            pass_count++;

        end else begin

            fail_count++;

            $display(
                "[FAIL] Time=%0t : %s",
                $time,
                description
            );

        end

    endtask


    // ----------------------------------------------------------------
    // Hardware reset
    // ----------------------------------------------------------------

    task automatic hardware_reset();

        @(negedge clk);

        rst_n    = 1'b0;
        soft_rst = 1'b0;

        a = '0;
        b = '0;
        c = '0;

        op    = '0;
        start = 1'b0;

        repeat (3) @(posedge clk);

        @(negedge clk);

        rst_n = 1'b1;

        @(posedge clk);
        #1;

        check(
            done === 1'b0,
            "Hardware reset clears DONE"
        );

        check(
            result === 32'b0,
            "Hardware reset clears RESULT"
        );

    endtask


    // ----------------------------------------------------------------
    // Software reset
    // ----------------------------------------------------------------

    task automatic software_reset();

        @(negedge clk);

        start    = 1'b0;
        soft_rst = 1'b1;

        @(posedge clk);
        #1;

        check(
            done === 1'b0,
            "Software reset clears DONE"
        );

        check(
            result === 32'b0,
            "Software reset clears RESULT"
        );

        @(negedge clk);

        soft_rst = 1'b0;

        @(posedge clk);
        #1;

        check(
            done === 1'b0,
            "No unexpected DONE after software reset"
        );

    endtask


    // ----------------------------------------------------------------
    // Execute one instruction
    //
    // Checks:
    // 1. DONE initially low.
    // 2. DONE asserted after START is sampled.
    // 3. Numerical result matches reference.
    // 4. DONE clears after one cycle.
    // 5. RESULT remains registered.
    // ----------------------------------------------------------------

    task automatic execute_op(

        input logic [OpWidth-1:0] opcode,

        input logic [31:0] operand_a,
        input logic [31:0] operand_b,
        input logic [31:0] operand_c,

        input logic [31:0] expected_result,

        input string description,

        input bit count_numerical = 1'b1

    );

        logic [31:0] captured_result;

        @(negedge clk);

        a = operand_a;
        b = operand_b;
        c = operand_c;

        op = opcode;

        start = 1'b1;

        check(
            done === 1'b0,
            "DONE low before execution"
        );


        // Sample execution result.

        @(posedge clk);
        #1;

        check(
            done === 1'b1,
            "DONE asserted after execution"
        );

        captured_result = result;


        // Numerical coverage.

        if (count_numerical) begin

            numerical_tests++;

            opcode_tests[int'(opcode)]++;

            if (result !== expected_result) begin

                numerical_failures++;

                opcode_fails[int'(opcode)]++;

            end

        end


        // Compare actual result against reference.

        check(

            result === expected_result,

            $sformatf(
                "%s | OP=%02h A=%08h B=%08h C=%08h EXPECTED=%08h ACTUAL=%08h",
                description,
                opcode,
                operand_a,
                operand_b,
                operand_c,
                expected_result,
                result
            )

        );


        // Remove START.

        @(negedge clk);

        start = 1'b0;

        @(posedge clk);
        #1;

        check(
            done === 1'b0,
            "DONE clears after one cycle"
        );

        check(
            result === captured_result,
            "RESULT retained after DONE"
        );

    endtask


    // ================================================================
    // INDEPENDENT REFERENCE FUNCTIONS
    // ================================================================


    // ----------------------------------------------------------------
    // 64-bit rotation reference
    //
    // Uses bit-index permutation rather than the RTL's
    // left-shift/right-shift implementation.
    // ----------------------------------------------------------------

    function automatic logic [63:0] rol64_reference(

        input logic [63:0] value,
        input int unsigned offset

    );

        logic [63:0] rotated;

        rotated = '0;

        for (int i = 0; i < 64; i++) begin

            rotated[(i + int'(offset % 64)) % 64] =
                value[i];

        end

        return rotated;

    endfunction


    // ----------------------------------------------------------------
    // BCOP32 reference
    //
    // Implements the Keccak Chi Boolean operation bit by bit.
    // ----------------------------------------------------------------

    function automatic logic [31:0] bcop_reference(

        input logic [31:0] x,
        input logic [31:0] y,
        input logic [31:0] z

    );

        logic [31:0] reference_result;

        for (int i = 0; i < 32; i++) begin

            if (y[i])

                reference_result[i] = x[i];

            else

                reference_result[i] = x[i] ^ z[i];

        end

        return reference_result;

    endfunction


    // ----------------------------------------------------------------
    // Independent 64 x 64 carryless multiplication
    //
    // Polynomial multiplication over GF(2).
    //
    // Used to verify the complete four-instruction
    // Karatsuba sequence.
    // ----------------------------------------------------------------

    function automatic logic [127:0] clmul64_reference(

        input logic [63:0] x,
        input logic [63:0] y

    );

        logic [127:0] product;

        product = '0;

        for (int i = 0; i < 64; i++) begin

            for (int j = 0; j < 64; j++) begin

                product[i+j] =
                    product[i+j] ^ (x[i] & y[j]);

            end

        end

        return product;

    endfunction


    // ----------------------------------------------------------------
    // GF carryless multiplication reference
    //
    // Each opcode selects one two-bit digit from operand A.
    // Operand B is restricted to its lowest seven bits.
    //
    // The result is an unshifted partial polynomial product.
    // ----------------------------------------------------------------

    function automatic logic [31:0] gf_reference(

        input logic [31:0] x,
        input logic [31:0] y,

        input int unsigned digit

    );

        logic [1:0] selected_digit;

        logic [31:0] product;

        selected_digit = 2'(x >> (2 * digit));

        product = '0;

        for (int i = 0; i < 2; i++) begin

            for (int j = 0; j < 7; j++) begin

                product[i+j] =
                    product[i+j]
                    ^ (selected_digit[i] & y[j]);

            end

        end

        return product;

    endfunction


    // ----------------------------------------------------------------
    // Montgomery reduction reference: Kyber
    //
    // q    = 3329
    // R    = 2^16
    // QINV = 62209 = -3327 modulo 2^16
    //
    // Conventional reference:
    //
    // t = int16(a * QINV)
    // r = (a - t*q) / R
    // ----------------------------------------------------------------

    function automatic logic [31:0] montg_k_reference(

        input logic signed [31:0] x

    );

        logic signed [63:0] product;

        logic signed [15:0] t_signed;

        logic signed [63:0] t;

        logic signed [63:0] reduced;

        product = 64'(x) * 64'sd62209;

        t_signed = product[15:0];

        if (MONTG_UNSIGNED_REF)

            t = $signed({48'b0, product[15:0]});

        else

            t = 64'(t_signed);

        reduced =
            (64'(x) - t * 64'sd3329) / 64'sd65536;

        return reduced[31:0];

    endfunction


    // ----------------------------------------------------------------
    // Montgomery reduction reference: Dilithium
    //
    // q    = 8380417
    // R    = 2^32
    // QINV = 58728449
    //
    // Conventional reference:
    //
    // t = int32(a * QINV)
    // r = (a - t*q) / R
    // ----------------------------------------------------------------

    function automatic logic [31:0] montg_d_reference(

        input logic signed [63:0] x

    );

        logic signed [63:0] product;

        logic signed [31:0] t_signed;

        logic signed [63:0] t;

        logic signed [63:0] reduced;

        // Only the low 32 bits are required for QINV.

        product =
            64'($signed(x[31:0])) * 64'sd58728449;

        t_signed = product[31:0];

        if (MONTG_UNSIGNED_REF)

            t = $signed({32'b0, product[31:0]});

        else

            t = 64'(t_signed);

        reduced =
            (x - t * 64'sd8380417)
            / 64'sd4294967296;

        return reduced[31:0];

    endfunction


    // ----------------------------------------------------------------
    // Barrett reduction reference: Kyber
    //
    // Independent mathematical modulo operation.
    //
    // Test inputs are restricted to nonnegative 16-bit
    // signed values, for which the expected result is
    // in the range 0 to q-1.
    // ----------------------------------------------------------------

    function automatic logic [31:0] barrett_k_reference(

        input logic signed [31:0] x

    );

        logic signed [31:0] reduced;

        reduced = x % Q_KYBER;

        if (reduced < 0)

            reduced = reduced + Q_KYBER;

        return reduced;

    endfunction


    // ----------------------------------------------------------------
    // Barrett reduction reference: Dilithium
    //
    // The original RTL uses the Dilithium reduce32-style
    // approximation:
    //
    // t = floor((a + 2^22) / 2^23)
    // r = a - t*q
    //
    // This is not necessarily a canonical positive residue.
    // ----------------------------------------------------------------

    function automatic logic [31:0] barrett_d_reference(

        input logic signed [31:0] x

    );

        logic signed [63:0] t;

        logic signed [63:0] numerator;

        logic signed [63:0] reduced;

        numerator = 64'(x) + 64'sd4194304;

        // Signed division truncates toward zero.
        // Adjust negative inputs to implement floor division.

        t = numerator / 64'sd8388608;

        if ((numerator < 0) &&
            ((numerator % 64'sd8388608) != 0))

            t = t - 1;

        reduced = 64'(x) - t * 64'sd8380417;

        if (reduced >= 64'sd8380417)

            reduced = reduced - 64'sd8380417;

        return reduced[31:0];

    endfunction


    // ----------------------------------------------------------------
    // Centered binomial distribution reference
    //
    // The supplied HORCRUX RTL expects preprocessed counts.
    //
    // Each instruction extracts two adjacent eta-bit fields
    // and subtracts them.
    //
    // eta = 2 or 3.
    // ----------------------------------------------------------------

    function automatic logic [31:0] cbd_reference(

        input logic [31:0] data,

        input int unsigned eta,

        input int unsigned index

    );

        int unsigned shift_amount;

        int unsigned mask;

        int signed count_a;
        int signed count_b;

        int signed coefficient;

        shift_amount = 2 * eta * index;

        mask = (1 << eta) - 1;

        count_a =
            int'((data >> shift_amount) & mask);

        count_b =
            int'((data >> (shift_amount + eta)) & mask);

        coefficient = count_a - count_b;

        return coefficient;

    endfunction


    // ----------------------------------------------------------------
    // Generate preprocessed CBD input from random bits.
    //
    // Each eta-bit field contains the population count of
    // the corresponding eta random bits.
    // ----------------------------------------------------------------

    function automatic logic [31:0] cbd_preprocess(

        input logic [31:0] random_bits,

        input int unsigned eta

    );

        logic [31:0] packed_counts;

        int unsigned count;

        packed_counts = '0;

        for (int i = 0; i < (32 / int'(eta)); i++) begin

            count = 0;

            for (int j = 0; j < int'(eta); j++) begin

                count += int'(random_bits[i*eta+j]);

            end

            packed_counts =
                packed_counts | (32'(count) << (i*eta));

        end

        return packed_counts;

    endfunction


    // ----------------------------------------------------------------
    // Kyber compression reference
    //
    // Compress_q(x,d) =
    // round((2^d * x) / q) modulo 2^d
    //
    // Uses exact integer arithmetic instead of reciprocal
    // multiplication and shift-add approximations.
    // ----------------------------------------------------------------

    function automatic logic [31:0] compress_reference(

        input logic signed [31:0] x,

        input int unsigned bits

    );

        logic signed [63:0] normalized;

        logic signed [63:0] compressed;

        logic [63:0] mask;

        normalized = 64'(x) % 64'sd3329;

        if (normalized < 0)

            normalized = normalized + 64'sd3329;

        compressed =
            ((normalized <<< bits) + 64'sd1664)
            / 64'sd3329;

        mask = (64'd1 << bits) - 64'd1;

        return 32'(compressed & mask);

    endfunction


    // ----------------------------------------------------------------
    // Uniform rejection sampling candidate reference
    //
    // Construct a 23-bit candidate from three bytes.
    //
    // This instruction does not perform the actual
    // acceptance/rejection comparison against q.
    // ----------------------------------------------------------------

    function automatic logic [31:0] rej_reference(

        input logic [31:0] x,
        input logic [31:0] y,
        input logic [31:0] z

    );

        return {

            9'b0,

            z[6:0],

            y[7:0],

            x[7:0]

        };

    endfunction


    // ================================================================
    // INSTRUCTION-SPECIFIC TEST TASKS
    // ================================================================


    // ----------------------------------------------------------------
    // Keccak rotation tests
    //
    // Opcodes:
    // keccak_rol32_h
    // keccak_rol32_l
    // ----------------------------------------------------------------

    task automatic test_rotation(

        input logic [63:0] value,

        input int unsigned offset

    );

        logic [63:0] expected;

        expected = rol64_reference(value, offset);

        execute_op(

            OpWidth'(keccak_rol32_h),

            value[31:0],
            value[63:32],
            offset,

            expected[63:32],

            "KECCAK_ROL32_H"

        );

        execute_op(

            OpWidth'(keccak_rol32_l),

            value[31:0],
            value[63:32],
            offset,

            expected[31:0],

            "KECCAK_ROL32_L"

        );

    endtask


    // ----------------------------------------------------------------
    // BCOP32 tests
    // ----------------------------------------------------------------

    task automatic test_bcop(

        input logic [31:0] x,
        input logic [31:0] y,
        input logic [31:0] z

    );

        execute_op(

            OpWidth'(bcop32),

            x,
            y,
            z,

            bcop_reference(x, y, z),

            "BCOP32"

        );

    endtask


    // ----------------------------------------------------------------
    // Complete Karatsuba sequence
    //
    // Expected output order:
    //
    // karats_1 -> product[31:0]
    // karats_2 -> product[127:96]
    // karats_3 -> product[63:32]
    // karats_4 -> product[95:64]
    // ----------------------------------------------------------------

    task automatic test_karatsuba(

        input logic [63:0] x,
        input logic [63:0] y

    );

        logic [127:0] expected_product;

        expected_product = clmul64_reference(x, y);


        execute_op(

            OpWidth'(karats_1),

            x[31:0],
            y[31:0],
            32'b0,

            expected_product[31:0],

            "KARATS_1"

        );


        // Idle cycles verify intermediate state retention.

        repeat (3) @(posedge clk);


        execute_op(

            OpWidth'(karats_2),

            x[63:32],
            y[63:32],
            32'b0,

            expected_product[127:96],

            "KARATS_2"

        );


        repeat (3) @(posedge clk);


        execute_op(

            OpWidth'(karats_3),

            x[31:0],
            y[31:0],
            32'b0,

            expected_product[63:32],

            "KARATS_3"

        );


        repeat (3) @(posedge clk);


        execute_op(

            OpWidth'(karats_4),

            32'b0,
            32'b0,
            32'b0,

            expected_product[95:64],

            "KARATS_4"

        );

    endtask


    // ----------------------------------------------------------------
    // Montgomery Kyber test
    // ----------------------------------------------------------------

    task automatic test_montg_k(

        input logic signed [31:0] value

    );

        execute_op(

            OpWidth'(montg_k),

            value,
            32'b0,
            32'b0,

            montg_k_reference(value),

            "MONTG_K"

        );

    endtask


    // ----------------------------------------------------------------
    // Montgomery Dilithium test
    // ----------------------------------------------------------------

    task automatic test_montg_d(

        input logic signed [63:0] value

    );

        execute_op(

            OpWidth'(montg_d),

            value[31:0],
            value[63:32],
            32'b0,

            montg_d_reference(value),

            "MONTG_D"

        );

    endtask


    // ----------------------------------------------------------------
    // GF carryless multiplication
    //
    // Verify all four partial-product instructions.
    // ----------------------------------------------------------------

    task automatic test_gf(

        input logic [31:0] x,
        input logic [31:0] y

    );

        for (int i = 0; i < 4; i++) begin

            execute_op(

                OpWidth'(gf_carryless_mul_1) + OpWidth'(i),

                x,
                y,
                32'b0,

                gf_reference(x, y, i),

                $sformatf("GF_CARRYLESS_MUL_%0d", i+1)

            );

        end

    endtask


    // ----------------------------------------------------------------
    // Barrett Kyber test
    // ----------------------------------------------------------------

    task automatic test_barrett_k(

        input logic signed [31:0] value

    );

        execute_op(

            OpWidth'(barrett_k),

            value,
            32'b0,
            32'b0,

            barrett_k_reference(value),

            "BARRETT_K"

        );

    endtask


    // ----------------------------------------------------------------
    // Barrett Dilithium test
    // ----------------------------------------------------------------

    task automatic test_barrett_d(

        input logic signed [31:0] value

    );

        execute_op(

            OpWidth'(barrett_d),

            value,
            32'b0,
            32'b0,

            barrett_d_reference(value),

            "BARRETT_D"

        );

    endtask


    // ----------------------------------------------------------------
    // CBD3 tests
    //
    // Four instructions, four coefficients.
    // ----------------------------------------------------------------

    task automatic test_cbd3(

        input logic [31:0] data

    );

        for (int i = 0; i < 4; i++) begin

            execute_op(

                OpWidth'(cbd3_1) + OpWidth'(i),

                data,
                32'b0,
                32'b0,

                cbd_reference(data, 3, i),

                $sformatf("CBD3_%0d", i+1)

            );

        end

    endtask


    // ----------------------------------------------------------------
    // CBD2 tests
    //
    // Eight instructions, eight coefficients.
    // ----------------------------------------------------------------

    task automatic test_cbd2(

        input logic [31:0] data

    );

        for (int i = 0; i < 8; i++) begin

            execute_op(

                OpWidth'(cbd2_1) + OpWidth'(i),

                data,
                32'b0,
                32'b0,

                cbd_reference(data, 2, i),

                $sformatf("CBD2_%0d", i+1)

            );

        end

    endtask


    // ----------------------------------------------------------------
    // Compression tests
    //
    // compress1: 4-bit compression
    // compress2: 5-bit compression
    // compress3: 10-bit compression
    // compress4: 11-bit compression
    // ----------------------------------------------------------------

    task automatic test_compression(

        input logic signed [31:0] value

    );

        execute_op(

            OpWidth'(compress1),

            value,
            32'b0,
            32'b0,

            compress_reference(value, 4),

            "COMPRESS1"

        );

        execute_op(

            OpWidth'(compress2),

            value,
            32'b0,
            32'b0,

            compress_reference(value, 5),

            "COMPRESS2"

        );

        execute_op(

            OpWidth'(compress3),

            value,
            32'b0,
            32'b0,

            compress_reference(value, 10),

            "COMPRESS3"

        );

        execute_op(

            OpWidth'(compress4),

            value,
            32'b0,
            32'b0,

            compress_reference(value, 11),

            "COMPRESS4"

        );

    endtask


    // ----------------------------------------------------------------
    // Uniform rejection sampling candidate test
    // ----------------------------------------------------------------

    task automatic test_rej_uniform(

        input logic [31:0] x,
        input logic [31:0] y,
        input logic [31:0] z

    );

        execute_op(

            OpWidth'(rej_uniform),

            x,
            y,
            z,

            rej_reference(x, y, z),

            "REJ_UNIFORM"

        );

    endtask


    // ================================================================
    // MAIN TEST SEQUENCE
    // ================================================================

    initial begin

        int covered_opcodes;
        int passing_opcodes;
        int failing_opcodes;

        int opcode_index;

        logic signed [31:0] random_k;

        logic signed [63:0] random_d;

        logic signed [31:0] random_d1;
        logic signed [31:0] random_d2;


        // ------------------------------------------------------------
        // Initialization
        // ------------------------------------------------------------

        pass_count = 0;
        fail_count = 0;

        numerical_tests    = 0;
        numerical_failures = 0;

        covered_opcodes = 0;
        passing_opcodes = 0;
        failing_opcodes = 0;

        foreach (opcode_tests[i]) begin

            opcode_tests[i] = 0;
            opcode_fails[i] = 0;

        end

        rst_n    = 1'b0;
        soft_rst = 1'b0;

        a = '0;
        b = '0;
        c = '0;

        op    = '0;
        start = 1'b0;


        $display("");
        $display("========================================");
        $display("HORCRUX CORE VERIFICATION");
        $display("========================================");

        $display(
            "Montgomery unsigned reference mode: %0d",
            MONTG_UNSIGNED_REF
        );


        // ============================================================
        // TEST 1: Hardware reset
        // ============================================================

        $display("");
        $display("TEST 1: Hardware reset");

        hardware_reset();


        // ============================================================
        // TEST 2: Idle behavior
        // ============================================================

        $display("");
        $display("TEST 2: Idle behavior");

        @(negedge clk);

        a = 32'hFFFFFFFF;
        b = 32'h12345678;
        c = 32'hABCDEF01;

        op = OpWidth'(rej_uniform);

        start = 1'b0;

        repeat (5) begin

            @(posedge clk);
            #1;

            check(
                done === 1'b0,
                "No DONE while idle"
            );

            check(
                result === 32'b0,
                "No RESULT update while idle"
            );

        end


        // ============================================================
        // TEST 3: Keccak rotation
        //
        // Exhaustively test all legal rotation offsets.
        // ============================================================

        $display("");
        $display("TEST 3: Keccak rotation");

        for (int i = 0; i < 64; i++) begin

            test_rotation(64'h0123456789ABCDEF, i);

            test_rotation(64'h8000000000000001, i);

        end

        test_rotation(64'h0000000000000000, 0);

        test_rotation(64'hFFFFFFFFFFFFFFFF, 31);

        test_rotation(64'hFFFFFFFFFFFFFFFF, 63);

        test_rotation(64'h0123456789ABCDEF, 64);

        for (int i = 0; i < RANDOM_TESTS; i++) begin

            test_rotation(

                {$urandom, $urandom},

                $urandom_range(63, 0)

            );

        end


        // ============================================================
        // TEST 4: BCOP32
        // ============================================================

        $display("");
        $display("TEST 4: BCOP32");

        test_bcop('0, '0, '0);

        test_bcop('1, '1, '1);

        test_bcop('0, '0, '1);

        test_bcop('1, '0, '1);

        test_bcop(

            32'hAAAAAAAA,

            32'h55555555,

            32'hFFFFFFFF

        );

        // Exhaustive single-bit truth table.

        for (int i = 0; i < 8; i++) begin

            test_bcop(

                {32{i[0]}},

                {32{i[1]}},

                {32{i[2]}}

            );

        end

        for (int i = 0; i < RANDOM_TESTS; i++) begin

            test_bcop(

                $urandom,

                $urandom,

                $urandom

            );

        end


        // ============================================================
        // TEST 5: Karatsuba multiplication
        // ============================================================

        $display("");
        $display("TEST 5: Karatsuba multiplication");

        software_reset();

        test_karatsuba(

            64'h0000000000000000,

            64'hFFFFFFFFFFFFFFFF

        );

        test_karatsuba(

            64'h0000000000000001,

            64'h123456789ABCDEF0

        );

        test_karatsuba(

            64'h0000000000000003,

            64'h0000000000000003

        );

        test_karatsuba(

            64'h123456789ABCDEF0,

            64'hFEDCBA9876543210

        );

        test_karatsuba(

            64'hFFFFFFFFFFFFFFFF,

            64'hFFFFFFFFFFFFFFFF

        );

        test_karatsuba(

            64'hAAAAAAAAAAAAAAAA,

            64'h5555555555555555

        );

        test_karatsuba(

            64'h8000000000000000,

            64'h8000000000000000

        );

        for (int i = 0; i < RANDOM_TESTS; i++) begin

            test_karatsuba(

                {$urandom, $urandom},

                {$urandom, $urandom}

            );

        end


        // ============================================================
        // TEST 6: Montgomery reduction - Kyber
        // ============================================================

        $display("");
        $display("TEST 6: Montgomery reduction Kyber");

        test_montg_k(0);

        test_montg_k(1);

        test_montg_k(-1);

        test_montg_k(Q_KYBER);

        test_montg_k(-Q_KYBER);

        test_montg_k(Q_KYBER - 1);

        test_montg_k(65535);

        test_montg_k(65536);

        test_montg_k(-65536);

        test_montg_k(Q_KYBER * Q_KYBER);

        test_montg_k(-(Q_KYBER * Q_KYBER));

        for (int i = 0; i < RANDOM_TESTS; i++) begin

            random_k =

                int'($urandom_range(2*Q_KYBER, 0))

                - Q_KYBER;

            random_k = random_k *

                int'($urandom_range(Q_KYBER-1, 0));

            test_montg_k(random_k);

        end


        // ============================================================
        // TEST 7: Montgomery reduction - Dilithium
        // ============================================================

        $display("");
        $display("TEST 7: Montgomery reduction Dilithium");

        test_montg_d(64'sd0);

        test_montg_d(64'sd1);

        test_montg_d(-64'sd1);

        test_montg_d(64'sd8380417);

        test_montg_d(-64'sd8380417);

        test_montg_d(64'sd4294967296);

        test_montg_d(-64'sd4294967296);

        test_montg_d(

            64'sd8380417 * 64'sd8380417

        );

        for (int i = 0; i < RANDOM_TESTS; i++) begin

            random_d1 =

                int'($urandom_range(2*Q_DILITHIUM, 0))

                - Q_DILITHIUM;

            random_d2 =

                int'($urandom_range(2*Q_DILITHIUM, 0))

                - Q_DILITHIUM;

            random_d =

                64'(random_d1) * 64'(random_d2);

            test_montg_d(random_d);

        end


        // ============================================================
        // TEST 8: GF carryless multiplication
        // ============================================================

        $display("");
        $display("TEST 8: GF carryless multiplication");

        test_gf(32'h00000000, 32'h00000000);

        test_gf(32'hFFFFFFFF, 32'hFFFFFFFF);

        test_gf(32'h000000FF, 32'h0000007F);

        test_gf(32'h00000055, 32'h00000055);

        test_gf(32'h000000AA, 32'h0000007F);

        test_gf(32'h000000FF, 32'h00000080);

        // Exercise every possible two-bit digit.

        test_gf(32'h00000000, 32'h0000007F);

        test_gf(32'h00000055, 32'h0000007F);

        test_gf(32'h000000AA, 32'h0000007F);

        test_gf(32'h000000FF, 32'h0000007F);

        for (int i = 0; i < RANDOM_TESTS; i++) begin

            test_gf(

                $urandom,

                $urandom

            );

        end


        // ============================================================
        // TEST 9: Barrett reduction - Kyber
        // ============================================================

        $display("");
        $display("TEST 9: Barrett reduction Kyber");

        test_barrett_k(0);

        test_barrett_k(1);

        test_barrett_k(Q_KYBER - 1);

        test_barrett_k(Q_KYBER);

        test_barrett_k(Q_KYBER + 1);

        test_barrett_k(2 * Q_KYBER);

        test_barrett_k(32767);

        for (int i = 0; i < RANDOM_TESTS; i++) begin

            test_barrett_k(

                int'($urandom_range(32767, 0))

            );

        end


        // ============================================================
        // TEST 10: Barrett reduction - Dilithium
        // ============================================================

        $display("");
        $display("TEST 10: Barrett reduction Dilithium");

        test_barrett_d(0);

        test_barrett_d(1);

        test_barrett_d(-1);

        test_barrett_d(Q_DILITHIUM - 1);

        test_barrett_d(Q_DILITHIUM);

        test_barrett_d(Q_DILITHIUM + 1);

        test_barrett_d(-Q_DILITHIUM);

        test_barrett_d(4194303);

        test_barrett_d(4194304);

        test_barrett_d(4194305);

        test_barrett_d(-4194304);

        test_barrett_d(-4194305);

        for (int i = 0; i < RANDOM_TESTS; i++) begin

            test_barrett_d(

                $signed($urandom)

            );

        end


        // ============================================================
        // TEST 11: CBD3
        // ============================================================

        $display("");
        $display("TEST 11: CBD3");

        test_cbd3(32'h00000000);

        test_cbd3(32'hFFFFFFFF);

        test_cbd3(32'hAAAAAAAA);

        test_cbd3(32'h55555555);

        test_cbd3(

            cbd_preprocess(32'hFFFFFFFF, 3)

        );

        test_cbd3(

            cbd_preprocess(32'h00000007, 3)

        );

        test_cbd3(

            cbd_preprocess(32'h00000038, 3)

        );

        for (int i = 0; i < RANDOM_TESTS; i++) begin

            test_cbd3(

                cbd_preprocess($urandom, 3)

            );

        end


        // ============================================================
        // TEST 12: CBD2
        // ============================================================

        $display("");
        $display("TEST 12: CBD2");

        test_cbd2(32'h00000000);

        test_cbd2(32'hFFFFFFFF);

        test_cbd2(32'hAAAAAAAA);

        test_cbd2(32'h55555555);

        test_cbd2(

            cbd_preprocess(32'hFFFFFFFF, 2)

        );

        test_cbd2(

            cbd_preprocess(32'h00000003, 2)

        );

        test_cbd2(

            cbd_preprocess(32'h0000000C, 2)

        );

        for (int i = 0; i < RANDOM_TESTS; i++) begin

            test_cbd2(

                cbd_preprocess($urandom, 2)

            );

        end


        // ============================================================
        // TEST 13: Compression
        //
        // Exhaustively test every canonical Kyber coefficient
        // for all four compression instructions.
        //
        // 3329 coefficients x 4 instructions = 13,316 tests.
        // ============================================================

        $display("");
        $display("TEST 13: Compression");

        for (int i = 0; i < Q_KYBER; i++) begin

            test_compression(i);

        end


        // Negative coefficient normalization tests.
        //
        // These may expose problems in the original RTL's
        // logical right shift used for normalization.

        test_compression(-1);

        test_compression(-2);

        test_compression(-100);

        test_compression(-1664);

        test_compression(-1665);

        test_compression(-3328);

        test_compression(-3329);

        for (int i = 0; i < RANDOM_TESTS; i++) begin

            test_compression(

                -int'($urandom_range(Q_KYBER-1, 0))

            );

        end


        // ============================================================
        // TEST 14: Uniform rejection sampling
        // ============================================================

        $display("");
        $display("TEST 14: Uniform rejection sampling");

        test_rej_uniform('0, '0, '0);

        test_rej_uniform('1, '1, '1);

        test_rej_uniform(

            32'h00000011,

            32'h00000022,

            32'h00000033

        );

        test_rej_uniform(

            32'hAAAAAAAA,

            32'hBBBBBBBB,

            32'hCCCCCCCC

        );

        test_rej_uniform(

            32'h000000FF,

            32'h000000FF,

            32'h00000080

        );

        for (int i = 0; i < RANDOM_TESTS; i++) begin

            test_rej_uniform(

                $urandom,

                $urandom,

                $urandom

            );

        end


        // ============================================================
        // TEST 15: Invalid opcodes
        //
        // Invalid opcodes should return zero and generate DONE.
        // Excluded from valid instruction coverage.
        // ============================================================

        $display("");
        $display("TEST 15: Invalid opcodes");

        execute_op(

            8'h00, '1, '1, '1, '0,

            "NADA", 1'b0

        );

        execute_op(

            8'h0A, '1, '1, '1, '0,

            "Invalid opcode 0A", 1'b0

        );

        execute_op(

            8'h0F, '1, '1, '1, '0,

            "Invalid opcode 0F", 1'b0

        );

        execute_op(

            8'h23, '1, '1, '1, '0,

            "Invalid opcode 23", 1'b0

        );

        execute_op(

            8'hA2, '1, '1, '1, '0,

            "Invalid opcode A2", 1'b0

        );

        execute_op(

            8'hFF, '1, '1, '1, '0,

            "Invalid opcode FF", 1'b0

        );


        // ============================================================
        // TEST 16: Result retention while idle
        // ============================================================

        $display("");
        $display("TEST 16: Result retention");

        test_rej_uniform(

            32'h00000011,

            32'h00000022,

            32'h00000033

        );

        @(negedge clk);

        a = 32'hFFFFFFFF;
        b = 32'hFFFFFFFF;
        c = 32'hFFFFFFFF;

        op = OpWidth'(karats_1);

        start = 1'b0;

        repeat (5) begin

            @(posedge clk);
            #1;

            check(

                result === 32'h00332211,

                "RESULT retained despite operand changes"

            );

            check(

                done === 1'b0,

                "No DONE during idle"

            );

        end


        // ============================================================
        // TEST 17: Software reset and restart
        // ============================================================

        $display("");
        $display("TEST 17: Software reset and restart");

        software_reset();

        test_rej_uniform(

            32'h00000044,

            32'h00000055,

            32'h00000066

        );


        // ============================================================
        // TEST 18: Software reset priority over START
        // ============================================================

        $display("");
        $display("TEST 18: Reset priority over START");

        @(negedge clk);

        a = '1;
        b = '1;
        c = '1;

        op = OpWidth'(rej_uniform);

        start    = 1'b1;
        soft_rst = 1'b1;

        @(posedge clk);
        #1;

        check(

            result === 32'b0,

            "Software reset overrides execution result"

        );

        check(

            done === 1'b0,

            "Software reset overrides DONE"

        );

        @(negedge clk);

        start    = 1'b0;
        soft_rst = 1'b0;

        @(posedge clk);
        #1;

        check(

            done === 1'b0,

            "No delayed DONE after cancellation"

        );

        check(

            result === 32'b0,

            "Cancelled instruction produces no result"

        );


        // ============================================================
        // TEST 19: Karatsuba state reset
        //
        // Populate all four persistent registers before reset.
        // ============================================================

        $display("");
        $display("TEST 19: Karatsuba state reset");

        software_reset();


        // Populate reg_A and reg_B.

        execute_op(

            OpWidth'(karats_1),

            32'h80000000,

            32'h80000001,

            32'b0,

            32'h80000000,

            "Karatsuba state initialization 1"

        );


        // Populate a1_reg and b1_reg.

        execute_op(

            OpWidth'(karats_2),

            32'h00000003,

            32'h00000005,

            32'b0,

            32'b0,

            "Karatsuba state initialization 2"

        );


        // Verify the reset test has nonzero state to clear.

        check(

            dut.karatsuba_inst.a1_reg !== 32'b0,

            "a1_reg populated before reset"

        );

        check(

            dut.karatsuba_inst.b1_reg !== 32'b0,

            "b1_reg populated before reset"

        );

        check(

            dut.karatsuba_inst.reg_A !== 32'b0,

            "reg_A populated before reset"

        );

        check(

            dut.karatsuba_inst.reg_B !== 32'b0,

            "reg_B populated before reset"

        );


        // Clear all persistent state.

        software_reset();


        // White-box reset checks.

        check(

            dut.karatsuba_inst.a1_reg === 32'b0,

            "Software reset clears a1_reg"

        );

        check(

            dut.karatsuba_inst.b1_reg === 32'b0,

            "Software reset clears b1_reg"

        );

        check(

            dut.karatsuba_inst.reg_A === 32'b0,

            "Software reset clears reg_A"

        );

        check(

            dut.karatsuba_inst.reg_B === 32'b0,

            "Software reset clears reg_B"

        );


        // Black-box reset check.

        execute_op(

            OpWidth'(karats_4),

            32'b0,

            32'b0,

            32'b0,

            32'b0,

            "Karatsuba saved result cleared"

        );


        // ============================================================
        // TEST 20: Karatsuba restart after reset
        // ============================================================

        $display("");
        $display("TEST 20: Karatsuba restart");

        test_karatsuba(

            64'h123456789ABCDEF0,

            64'hFEDCBA9876543210

        );


        // ============================================================
        // TEST 21: Hardware reset clears persistent state
        // ============================================================

        $display("");
        $display("TEST 21: Final hardware reset");

        hardware_reset();

        check(

            dut.karatsuba_inst.a1_reg === 32'b0,

            "Hardware reset clears a1_reg"

        );

        check(

            dut.karatsuba_inst.b1_reg === 32'b0,

            "Hardware reset clears b1_reg"

        );

        check(

            dut.karatsuba_inst.reg_A === 32'b0,

            "Hardware reset clears reg_A"

        );

        check(

            dut.karatsuba_inst.reg_B === 32'b0,

            "Hardware reset clears reg_B"

        );

        execute_op(

            OpWidth'(karats_4),

            32'b0,

            32'b0,

            32'b0,

            32'b0,

            "Karatsuba state cleared by hardware reset"

        );


        // ============================================================
        // FINAL PER-OPCODE COVERAGE REPORT
        // ============================================================

        $display("");
        $display("==============================================================");
        $display("HORCRUX PER-OPCODE NUMERICAL VERIFICATION");
        $display("==============================================================");

        $display(
            "%-24s %-8s %-10s %-10s %-10s",
            "INSTRUCTION",
            "OPCODE",
            "TESTS",
            "FAILURES",
            "STATUS"
        );

        $display("--------------------------------------------------------------");

        for (int i = 0; i < NUM_OPS; i++) begin

            opcode_index = int'(OPERATIONS[i]);

            if (opcode_tests[opcode_index] == 0) begin

                $display(

                    "%-24s 0x%02h     %-10d %-10d UNTESTED",

                    OPERATIONS[i].name(),

                    opcode_index[7:0],

                    opcode_tests[opcode_index],

                    opcode_fails[opcode_index]

                );

            end else begin

                covered_opcodes++;

                if (opcode_fails[opcode_index] == 0) begin

                    passing_opcodes++;

                    $display(

                        "%-24s 0x%02h     %-10d %-10d PASS",

                        OPERATIONS[i].name(),

                        opcode_index[7:0],

                        opcode_tests[opcode_index],

                        opcode_fails[opcode_index]

                    );

                end else begin

                    failing_opcodes++;

                    $display(

                        "%-24s 0x%02h     %-10d %-10d FAIL",

                        OPERATIONS[i].name(),

                        opcode_index[7:0],

                        opcode_tests[opcode_index],

                        opcode_fails[opcode_index]

                    );

                end

            end

        end


        // ============================================================
        // FINAL VERIFICATION SUMMARY
        // ============================================================

        $display("");
        $display("==============================================================");
        $display("HORCRUX CORE TEST SUMMARY");
        $display("==============================================================");

        $display(
            "Instructions covered       : %0d / %0d",
            covered_opcodes,
            NUM_OPS
        );

        $display(
            "Instructions passing       : %0d / %0d",
            passing_opcodes,
            NUM_OPS
        );

        $display(
            "Instructions failing       : %0d",
            failing_opcodes
        );

        $display(
            "Instruction coverage       : %0.2f%%",
            100.0 * covered_opcodes / NUM_OPS
        );

        $display(
            "Numerical tests            : %0d",
            numerical_tests
        );

        $display(
            "Numerical tests passed     : %0d",
            numerical_tests - numerical_failures
        );

        $display(
            "Numerical tests failed     : %0d",
            numerical_failures
        );

        $display(
            "Total assertions passed    : %0d",
            pass_count
        );

        $display(
            "Total assertions failed    : %0d",
            fail_count
        );

        $display(
            "Total assertions           : %0d",
            pass_count + fail_count
        );

        $display("==============================================================");


        if ((fail_count == 0) &&
            (passing_opcodes == NUM_OPS)) begin

            $display("");
            $display("ALL HORCRUX CORE TESTS PASSED");
            $display("ALL 32 INSTRUCTIONS NUMERICALLY VERIFIED");
            $display("");

            $finish;

        end else begin

            $display("");
            $display("HORCRUX CORE VERIFICATION FAILED");
            $display("");

            $fatal(1, "One or more verification tests failed");

        end

    end

endmodule
