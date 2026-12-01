`timescale 1ns/1ps

module horcrux_top_tb;

    import horcrux_pkg::*;

    // ================================================================
    // CONFIGURATION
    // ================================================================

    localparam int NUM_OPS = 32;
    localparam int RANDOM_TESTS = 100;
    localparam int MAX_WAIT_CYCLES = 100;

    localparam int Q_KYBER = 3329;
    localparam int Q_DILITHIUM = 8380417;

    localparam obi_pkg::obi_cfg_t OBI_CFG =
        obi_pkg::ObiDefaultConfig;

    localparam int ID_WIDTH = OBI_CFG.IdWidth;


    // ================================================================
    // MEMORY-MAPPED REGISTER ADDRESSES
    // ================================================================

    localparam logic [31:0] CTRL_ADDR   = 32'h00;
    localparam logic [31:0] STATUS_ADDR = 32'h04;
    localparam logic [31:0] RS1_ADDR    = 32'h08;
    localparam logic [31:0] RS2_ADDR    = 32'h0C;
    localparam logic [31:0] RS3_ADDR    = 32'h10;
    localparam logic [31:0] RESULT_ADDR = 32'h14;

    localparam logic [31:0] SRST_MASK = 32'h00000002;


    // ================================================================
    // OBI INTERFACE TYPES
    // ================================================================

    typedef struct packed {

        logic [31:0] addr;
        logic [31:0] wdata;
        logic we;
        logic [3:0] be;
        logic [ID_WIDTH-1:0] aid;

    } tb_obi_a_t;


    typedef struct packed {

        tb_obi_a_t a;
        logic req;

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


    // ================================================================
    // SIGNALS
    // ================================================================

    logic clk;
    logic rst_n;

    tb_obi_req_t obi_req;
    tb_obi_rsp_t obi_rsp;

    logic [ID_WIDTH-1:0] next_id;


    // ================================================================
    // VERIFICATION COUNTERS
    // ================================================================

    int pass_count;
    int fail_count;

    int numerical_tests;
    int numerical_failures;

    int opcode_tests [0:255];
    int opcode_fails [0:255];

    int obi_transactions;


    // ================================================================
    // SUPPORTED INSTRUCTIONS
    // ================================================================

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


    // ================================================================
    // DUT INSTANTIATION
    // ================================================================

    horcrux_top #(

        .ObiCfg    (OBI_CFG),
        .obi_req_t (tb_obi_req_t),
        .obi_rsp_t (tb_obi_rsp_t)

    ) dut (

        .clk_i     (clk),
        .rst_ni    (rst_n),

        .obi_req_i (obi_req),
        .obi_rsp_o (obi_rsp)

    );


    // ================================================================
    // CLOCK AND WAVEFORM GENERATION
    // ================================================================

    initial clk = 1'b0;

    always #5 clk = ~clk;

    initial begin

        $dumpfile("horcrux_top.vcd");
        $dumpvars(0, horcrux_top_tb);

    end


    // ================================================================
    // GLOBAL SIMULATION TIMEOUT
    // ================================================================

    initial begin

        #100000000;

        $fatal(1, "HORCRUX top simulation timed out");

    end


    // ================================================================
    // GENERIC ASSERTION TASK
    // ================================================================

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


    // ================================================================
    // OBI TRANSACTION TASK
    //
    // Drives a request on a falling edge.
    // Samples grant on a rising edge.
    // Waits for the corresponding response.
    //
    // Supports the current frontend's registered response.
    // ================================================================

    task automatic obi_access(

        input logic write_enable,
        input logic [31:0] address,
        input logic [31:0] write_data,

        output logic [31:0] read_data

    );

        logic [ID_WIDTH-1:0] transaction_id;

        bit granted;
        bit responded;

        transaction_id = next_id;

        next_id = next_id + 1'b1;

        granted   = 1'b0;
        responded = 1'b0;

        read_data = '0;


        // Drive request.

        @(negedge clk);

        obi_req = '0;

        obi_req.req     = 1'b1;
        obi_req.a.addr  = address;
        obi_req.a.wdata = write_data;
        obi_req.a.we    = write_enable;
        obi_req.a.be    = 4'b1111;
        obi_req.a.aid   = transaction_id;


        // Wait for grant.

        for (int i = 0; i < MAX_WAIT_CYCLES; i++) begin

            @(posedge clk);

            if (obi_rsp.gnt === 1'b1) begin

                granted = 1'b1;

                // Allow registered response to settle.

                #1;

                if (obi_rsp.rvalid === 1'b1) begin

                    responded = 1'b1;

                    read_data = obi_rsp.r.rdata;

                    check(

                        obi_rsp.r.err === 1'b0,

                        "OBI response error-free"

                    );

                    check(

                        obi_rsp.r.rid === transaction_id,

                        "OBI response ID matches request"

                    );

                end

                break;

            end

        end


        check(granted, "OBI request granted");

        if (!granted)

            $fatal(1, "OBI grant timeout");


        // Remove request after acceptance.

        @(negedge clk);

        obi_req = '0;


        // Wait for response if it was not already captured.

        if (!responded) begin

            for (int i = 0; i < MAX_WAIT_CYCLES; i++) begin

                @(posedge clk);
                #1;

                if (obi_rsp.rvalid === 1'b1) begin

                    responded = 1'b1;

                    read_data = obi_rsp.r.rdata;

                    check(

                        obi_rsp.r.err === 1'b0,

                        "OBI response error-free"

                    );

                    check(

                        obi_rsp.r.rid === transaction_id,

                        "OBI response ID matches request"

                    );

                    break;

                end

            end

        end


        check(responded, "OBI response received");

        if (!responded)

            $fatal(1, "OBI response timeout");


        obi_transactions++;

    endtask


    // ================================================================
    // OBI WRITE
    // ================================================================

    task automatic obi_write(

        input logic [31:0] address,
        input logic [31:0] data

    );

        logic [31:0] unused_data;

        obi_access(

            1'b1,
            address,
            data,
            unused_data

        );

    endtask


    // ================================================================
    // OBI READ
    // ================================================================

    task automatic obi_read(

        input logic [31:0] address,

        output logic [31:0] data

    );

        obi_access(

            1'b0,
            address,
            32'b0,
            data

        );

    endtask


    // ================================================================
    // READ REGISTER AND CHECK EXPECTED VALUE
    // ================================================================

    task automatic check_register(

        input logic [31:0] address,
        input logic [31:0] expected,

        input string description

    );

        logic [31:0] actual;

        obi_read(address, actual);

        check(

            actual === expected,

            $sformatf(

                "%s | ADDR=%08h EXPECTED=%08h ACTUAL=%08h",

                description,
                address,
                expected,
                actual

            )

        );

    endtask


    // ================================================================
    // HARDWARE RESET
    // ================================================================

    task automatic hardware_reset();

        @(negedge clk);

        rst_n = 1'b0;

        obi_req = '0;
        next_id = '0;

        repeat (3) @(posedge clk);

        @(negedge clk);

        rst_n = 1'b1;

        @(posedge clk);
        #1;

        check(

            obi_rsp.rvalid === 1'b0,

            "No pending response after hardware reset"

        );

        check_register(

            CTRL_ADDR,
            CTRL_DEFAULT,

            "CTRL reset value"

        );

        check_register(

            STATUS_ADDR,
            STATUS_DEFAULT,

            "STATUS reset value"

        );

        check_register(

            RESULT_ADDR,
            RESULT_DEFAULT,

            "RESULT reset value"

        );

    endtask


    // ================================================================
    // SOFTWARE RESET THROUGH MMIO
    // ================================================================

    task automatic software_reset();

        obi_write(CTRL_ADDR, SRST_MASK);

        check_register(

            STATUS_ADDR,
            STATUS_DEFAULT,

            "Software reset clears STATUS"

        );

        check_register(

            RESULT_ADDR,
            RESULT_DEFAULT,

            "Software reset clears RESULT"

        );

    endtask


    // ================================================================
    // CTRL REGISTER ENCODING
    // ================================================================

    function automatic logic [31:0] ctrl_value(

        input logic [OpWidth-1:0] opcode,

        input bit start_bit

    );

        logic [31:0] value;

        value = '0;

        value[CTRL_OP_MSB:CTRL_OP_LSB] = opcode;

        value[CTRL_START_BIT] = start_bit;

        return value;

    endfunction


    // ================================================================
    // WAIT FOR INSTRUCTION COMPLETION
    // ================================================================

    task automatic wait_for_done();

        logic [31:0] status;

        bit completed;

        completed = 1'b0;

        for (int i = 0; i < MAX_WAIT_CYCLES; i++) begin

            obi_read(STATUS_ADDR, status);

            check(

                !(status[STATUS_BUSY_BIT] &&
                  status[STATUS_DONE_BIT]),

                "BUSY and DONE not simultaneously asserted"

            );

            if (status[STATUS_DONE_BIT] === 1'b1) begin

                completed = 1'b1;

                check(

                    status[STATUS_BUSY_BIT] === 1'b0,

                    "BUSY cleared when DONE asserted"

                );

                break;

            end

        end

        check(completed, "Instruction completed");

        if (!completed)

            $fatal(1, "HORCRUX instruction timeout");

    endtask


    // ================================================================
    // EXECUTE INSTRUCTION THROUGH OBI
    //
    // This task is equivalent to the eventual CPU MMIO driver.
    // ================================================================

    task automatic execute_op(

        input logic [OpWidth-1:0] opcode,

        input logic [31:0] operand_a,
        input logic [31:0] operand_b,
        input logic [31:0] operand_c,

        input logic [31:0] expected_result,

        input string description,

        input bit count_numerical = 1'b1

    );

        logic [31:0] actual_result;


        // Load operand registers.

        obi_write(RS1_ADDR, operand_a);
        obi_write(RS2_ADDR, operand_b);
        obi_write(RS3_ADDR, operand_c);


        // Launch instruction.

        obi_write(

            CTRL_ADDR,

            ctrl_value(opcode, 1'b1)

        );


        // Wait for completion.

        wait_for_done();


        // Retrieve result.

        obi_read(RESULT_ADDR, actual_result);


        // Check numerical result.

        if (count_numerical) begin

            numerical_tests++;

            opcode_tests[int'(opcode)]++;

            if (actual_result !== expected_result) begin

                numerical_failures++;

                opcode_fails[int'(opcode)]++;

            end

        end


        check(

            actual_result === expected_result,

            $sformatf(

                "%s | OP=%02h A=%08h B=%08h C=%08h EXPECTED=%08h ACTUAL=%08h",

                description,
                opcode,

                operand_a,
                operand_b,
                operand_c,

                expected_result,
                actual_result

            )

        );


        // Verify START self-clears and opcode is retained.

        check_register(

            CTRL_ADDR,

            ctrl_value(opcode, 1'b0),

            "CTRL opcode retained, START self-cleared"

        );

    endtask


    // ================================================================
    // NUMERICAL REFERENCE FUNCTIONS
    // ================================================================


    // ----------------------------------------------------------------
    // Keccak rotation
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
    // BCOP32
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
    // Karatsuba: independent polynomial multiplication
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
    // GF carryless partial multiplication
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
    // Montgomery reduction: Kyber
    //
    // Original HORCRUX C software uses uint16_t t.
    // ----------------------------------------------------------------

    function automatic logic [31:0] montg_k_reference(

        input logic signed [31:0] x

    );

        logic signed [63:0] product;
        logic signed [63:0] t;
        logic signed [63:0] reduced;

        product = 64'(x) * 64'sd62209;

        // Unsigned intermediate, confirmed by original C software.

        t = $signed({48'b0, product[15:0]});

        reduced =

            (64'(x) - t * 64'sd3329)
            >>> 16;

        return reduced[31:0];

    endfunction


    // ----------------------------------------------------------------
    // Montgomery reduction: Dilithium
    //
    // Original HORCRUX C software uses uint32_t t.
    // ----------------------------------------------------------------

    function automatic logic [31:0] montg_d_reference(

        input logic signed [63:0] x

    );

        logic signed [63:0] product;
        logic signed [63:0] t;
        logic signed [63:0] reduced;

        product =

            64'($signed(x[31:0])) * 64'sd58728449;

        t = $signed({32'b0, product[31:0]});

        reduced =

            (x - t * 64'sd8380417)
            >>> 32;

        return reduced[31:0];

    endfunction


    // ----------------------------------------------------------------
    // Barrett reduction: Kyber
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
    // Barrett reduction: Dilithium
    // ----------------------------------------------------------------

    function automatic logic [31:0] barrett_d_reference(

        input logic signed [31:0] x

    );

        logic signed [63:0] t;
        logic signed [63:0] numerator;
        logic signed [63:0] reduced;

        numerator = 64'(x) + 64'sd4194304;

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
    // CBD coefficient extraction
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

        shift_amount = 2 * eta * index;

        mask = (1 << eta) - 1;

        count_a =

            int'((data >> shift_amount) & mask);

        count_b =

            int'((data >> (shift_amount + eta)) & mask);

        return count_a - count_b;

    endfunction


    // ----------------------------------------------------------------
    // Generate packed population counts for CBD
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
    // Kyber compression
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
    // Uniform rejection candidate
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
    // Keccak rotation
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
    // BCOP32
    // ----------------------------------------------------------------

    task automatic test_bcop(

        input logic [31:0] x,
        input logic [31:0] y,
        input logic [31:0] z

    );

        execute_op(

            OpWidth'(bcop32),

            x, y, z,

            bcop_reference(x, y, z),

            "BCOP32"

        );

    endtask


    // ----------------------------------------------------------------
    // Complete four-instruction Karatsuba sequence
    //
    // Intermediate state must survive all intervening OBI transactions.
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

        execute_op(

            OpWidth'(karats_2),

            x[63:32],
            y[63:32],
            32'b0,

            expected_product[127:96],

            "KARATS_2"

        );

        execute_op(

            OpWidth'(karats_3),

            x[31:0],
            y[31:0],
            32'b0,

            expected_product[63:32],

            "KARATS_3"

        );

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
    // Montgomery reduction: Kyber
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
    // Montgomery reduction: Dilithium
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
    // Barrett reduction: Kyber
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
    // Barrett reduction: Dilithium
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
    // CBD3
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
    // CBD2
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
    // Compression
    // ----------------------------------------------------------------

    task automatic test_compression(

        input logic signed [31:0] value

    );

        execute_op(

            OpWidth'(compress1),

            value, 32'b0, 32'b0,

            compress_reference(value, 4),

            "COMPRESS1"

        );

        execute_op(

            OpWidth'(compress2),

            value, 32'b0, 32'b0,

            compress_reference(value, 5),

            "COMPRESS2"

        );

        execute_op(

            OpWidth'(compress3),

            value, 32'b0, 32'b0,

            compress_reference(value, 10),

            "COMPRESS3"

        );

        execute_op(

            OpWidth'(compress4),

            value, 32'b0, 32'b0,

            compress_reference(value, 11),

            "COMPRESS4"

        );

    endtask


    // ----------------------------------------------------------------
    // Uniform rejection sampling
    // ----------------------------------------------------------------

    task automatic test_rej_uniform(

        input logic [31:0] x,
        input logic [31:0] y,
        input logic [31:0] z

    );

        execute_op(

            OpWidth'(rej_uniform),

            x, y, z,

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

        logic signed [31:0] random_d1;
        logic signed [31:0] random_d2;

        logic signed [63:0] random_d;

        logic [31:0] saved_result;


        // ------------------------------------------------------------
        // Initialization
        // ------------------------------------------------------------

        pass_count = 0;
        fail_count = 0;

        numerical_tests = 0;
        numerical_failures = 0;

        obi_transactions = 0;

        covered_opcodes = 0;
        passing_opcodes = 0;
        failing_opcodes = 0;

        foreach (opcode_tests[i]) begin

            opcode_tests[i] = 0;
            opcode_fails[i] = 0;

        end

        rst_n = 1'b0;

        obi_req = '0;

        next_id = '0;


        $display("");
        $display("================================================");
        $display("HORCRUX TOP-LEVEL OBI VERIFICATION");
        $display("================================================");


        // ============================================================
        // TEST 1: Hardware reset
        // ============================================================

        $display("TEST 1: Hardware reset");

        hardware_reset();


        // ============================================================
        // TEST 2: Operand writes do not start execution
        // ============================================================

        $display("TEST 2: Operand register writes");

        obi_write(RS1_ADDR, 32'h12345678);
        obi_write(RS2_ADDR, 32'h87654321);
        obi_write(RS3_ADDR, 32'hABCDEF01);

        check_register(

            STATUS_ADDR,

            STATUS_DEFAULT,

            "Operand writes do not launch instruction"

        );

        check_register(

            RESULT_ADDR,

            RESULT_DEFAULT,

            "Operand writes do not modify RESULT"

        );


        // ============================================================
        // TEST 3: Opcode write without START
        // ============================================================

        $display("TEST 3: Opcode write without START");

        obi_write(

            CTRL_ADDR,

            ctrl_value(OpWidth'(rej_uniform), 1'b0)

        );

        check_register(

            CTRL_ADDR,

            ctrl_value(OpWidth'(rej_uniform), 1'b0),

            "Opcode retained"

        );

        check_register(

            STATUS_ADDR,

            STATUS_DEFAULT,

            "Opcode write does not launch instruction"

        );


        // ============================================================
        // TEST 4: Keccak rotation
        // ============================================================

        $display("TEST 4: Keccak rotation");

        for (int i = 0; i < 64; i++) begin

            test_rotation(

                64'h0123456789ABCDEF, i

            );

            test_rotation(

                64'h8000000000000001, i

            );

        end

        test_rotation('0, 0);
        test_rotation('1, 31);
        test_rotation('1, 63);

        test_rotation(

            64'h0123456789ABCDEF, 64

        );

        for (int i = 0; i < RANDOM_TESTS; i++) begin

            test_rotation(

                {$urandom, $urandom},

                $urandom_range(63, 0)

            );

        end


        // ============================================================
        // TEST 5: BCOP32
        // ============================================================

        $display("TEST 5: BCOP32");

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
        // TEST 6: Karatsuba
        // ============================================================

        $display("TEST 6: Karatsuba multiplication");

        software_reset();

        test_karatsuba('0, '1);

        test_karatsuba(

            64'h0000000000000001,

            64'h123456789ABCDEF0

        );

        test_karatsuba(64'd3, 64'd3);

        test_karatsuba(

            64'h123456789ABCDEF0,

            64'hFEDCBA9876543210

        );

        test_karatsuba('1, '1);

        test_karatsuba(

            64'hAAAAAAAAAAAAAAAA,

            64'h5555555555555555

        );

        for (int i = 0; i < RANDOM_TESTS; i++) begin

            test_karatsuba(

                {$urandom, $urandom},

                {$urandom, $urandom}

            );

        end


        // ============================================================
        // TEST 7: Montgomery Kyber
        // ============================================================

        $display("TEST 7: Montgomery Kyber");

        test_montg_k(0);
        test_montg_k(1);
        test_montg_k(-1);

        test_montg_k(Q_KYBER);
        test_montg_k(-Q_KYBER);

        test_montg_k(65535);
        test_montg_k(65536);
        test_montg_k(-65536);

        test_montg_k(Q_KYBER * Q_KYBER);

        test_montg_k(-(Q_KYBER * Q_KYBER));


        // Original HORCRUX software input vectors.

        test_montg_k(1854963);
        test_montg_k(-584496);
        test_montg_k(2053854);
        test_montg_k(-144771);
        test_montg_k(1178463);


        for (int i = 0; i < RANDOM_TESTS; i++) begin

            random_k =

                int'($urandom_range(2*Q_KYBER, 0))

                - Q_KYBER;

            random_k = random_k *

                int'($urandom_range(Q_KYBER-1, 0));

            test_montg_k(random_k);

        end


        // ============================================================
        // TEST 8: Montgomery Dilithium
        // ============================================================

        $display("TEST 8: Montgomery Dilithium");

        test_montg_d(64'sd0);
        test_montg_d(64'sd1);
        test_montg_d(-64'sd1);

        test_montg_d(64'sd8380417);
        test_montg_d(-64'sd8380417);

        test_montg_d(64'sd4294967296);
        test_montg_d(-64'sd4294967296);


        // Original HORCRUX software test vectors with known outputs.

        execute_op(

            OpWidth'(montg_d),

            32'hFFFF3612,
            32'hFFFFFFFF,
            32'b0,

            32'(-1235971),

            "MONTG_D original software vector -51694"

        );

        execute_op(

            OpWidth'(montg_d),

            32'd51694,
            32'b0,
            32'b0,

            32'(-7144446),

            "MONTG_D original software vector 51694"

        );

        execute_op(

            OpWidth'(montg_d),

            32'd25847,
            32'b0,
            32'b0,

            32'(-3572223),

            "MONTG_D original software vector 25847"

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
        // TEST 9: GF carryless multiplication
        // ============================================================

        $display("TEST 9: GF carryless multiplication");

        test_gf('0, '0);
        test_gf('1, '1);

        test_gf(32'hFF, 32'h7F);
        test_gf(32'h55, 32'h7F);
        test_gf(32'hAA, 32'h7F);
        test_gf(32'hFF, 32'h80);

        for (int i = 0; i < RANDOM_TESTS; i++) begin

            test_gf($urandom, $urandom);

        end


        // ============================================================
        // TEST 10: Barrett Kyber
        // ============================================================

        $display("TEST 10: Barrett Kyber");

        test_barrett_k(0);
        test_barrett_k(1);

        test_barrett_k(Q_KYBER-1);
        test_barrett_k(Q_KYBER);
        test_barrett_k(Q_KYBER+1);

        test_barrett_k(2*Q_KYBER);
        test_barrett_k(32767);

        for (int i = 0; i < RANDOM_TESTS; i++) begin

            test_barrett_k(

                int'($urandom_range(32767, 0))

            );

        end


        // ============================================================
        // TEST 11: Barrett Dilithium
        // ============================================================

        $display("TEST 11: Barrett Dilithium");

        test_barrett_d(0);
        test_barrett_d(1);
        test_barrett_d(-1);

        test_barrett_d(Q_DILITHIUM-1);
        test_barrett_d(Q_DILITHIUM);
        test_barrett_d(Q_DILITHIUM+1);

        test_barrett_d(-Q_DILITHIUM);

        test_barrett_d(4194303);
        test_barrett_d(4194304);
        test_barrett_d(-4194305);

        for (int i = 0; i < RANDOM_TESTS; i++) begin

            test_barrett_d($signed($urandom));

        end


        // ============================================================
        // TEST 12: CBD3
        // ============================================================

        $display("TEST 12: CBD3");

        test_cbd3('0);
        test_cbd3('1);

        test_cbd3(32'hAAAAAAAA);
        test_cbd3(32'h55555555);

        test_cbd3(cbd_preprocess(32'h00000007, 3));
        test_cbd3(cbd_preprocess(32'h00000038, 3));

        for (int i = 0; i < RANDOM_TESTS; i++) begin

            test_cbd3(

                cbd_preprocess($urandom, 3)

            );

        end


        // ============================================================
        // TEST 13: CBD2
        // ============================================================

        $display("TEST 13: CBD2");

        test_cbd2('0);
        test_cbd2('1);

        test_cbd2(32'hAAAAAAAA);
        test_cbd2(32'h55555555);

        test_cbd2(cbd_preprocess(32'h00000003, 2));
        test_cbd2(cbd_preprocess(32'h0000000C, 2));

        for (int i = 0; i < RANDOM_TESTS; i++) begin

            test_cbd2(

                cbd_preprocess($urandom, 2)

            );

        end


        // ============================================================
        // TEST 14: Compression
        //
        // Exhaustively verify all canonical Kyber coefficients.
        // ============================================================

        $display("TEST 14: Compression");

        for (int i = 0; i < Q_KYBER; i++) begin

            test_compression(i);

        end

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
        // TEST 15: Uniform rejection sampling
        // ============================================================

        $display("TEST 15: Uniform rejection sampling");

        test_rej_uniform('0, '0, '0);
        test_rej_uniform('1, '1, '1);

        test_rej_uniform(

            32'h11,
            32'h22,
            32'h33

        );

        test_rej_uniform(

            32'hFF,
            32'hFF,
            32'h80

        );

        for (int i = 0; i < RANDOM_TESTS; i++) begin

            test_rej_uniform(

                $urandom,
                $urandom,
                $urandom

            );

        end


        // ============================================================
        // TEST 16: Invalid opcodes
        // ============================================================

        $display("TEST 16: Invalid opcodes");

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
        // TEST 17: Result retention
        // ============================================================

        $display("TEST 17: Result retention");

        test_rej_uniform(

            32'h11,
            32'h22,
            32'h33

        );

        obi_read(RESULT_ADDR, saved_result);

        repeat (10) @(posedge clk);

        check_register(

            RESULT_ADDR,

            saved_result,

            "RESULT retained during idle cycles"

        );

        obi_write(RS1_ADDR, 32'hFFFFFFFF);
        obi_write(RS2_ADDR, 32'hFFFFFFFF);
        obi_write(RS3_ADDR, 32'hFFFFFFFF);

        check_register(

            RESULT_ADDR,

            saved_result,

            "Operand writes do not modify previous RESULT"

        );


        // ============================================================
        // TEST 18: Read-only register protection
        // ============================================================

        $display("TEST 18: Read-only register protection");

        obi_write(RESULT_ADDR, 32'hDEADBEEF);

        check_register(

            RESULT_ADDR,

            saved_result,

            "RESULT is read-only"

        );

        obi_write(STATUS_ADDR, 32'hFFFFFFFF);

        check_register(

            STATUS_ADDR,

            STATUS_DONE,

            "STATUS is read-only"

        );


        // ============================================================
        // TEST 19: Write-only operand registers
        // ============================================================

        $display("TEST 19: Write-only operand registers");

        check_register(

            RS1_ADDR, 32'b0,

            "RS1 reads as zero"

        );

        check_register(

            RS2_ADDR, 32'b0,

            "RS2 reads as zero"

        );

        check_register(

            RS3_ADDR, 32'b0,

            "RS3 reads as zero"

        );


        // ============================================================
        // TEST 20: Reserved register addresses
        // ============================================================

        $display("TEST 20: Reserved addresses");

        obi_write(32'h18, 32'hFFFFFFFF);
        obi_write(32'h1C, 32'hFFFFFFFF);

        check_register(

            32'h18, 32'b0,

            "Reserved address 0x18 reads zero"

        );

        check_register(

            32'h1C, 32'b0,

            "Reserved address 0x1C reads zero"

        );

        check_register(

            RESULT_ADDR,

            saved_result,

            "Reserved writes do not modify RESULT"

        );


        // ============================================================
        // TEST 21: Software reset
        // ============================================================

        $display("TEST 21: Software reset");

        software_reset();

        test_rej_uniform(

            32'h44,
            32'h55,
            32'h66

        );


        // ============================================================
        // TEST 22: Software reset priority over START
        // ============================================================

        $display("TEST 22: Reset priority over START");

        obi_write(

            CTRL_ADDR,

            ctrl_value(OpWidth'(rej_uniform), 1'b1)

            | SRST_MASK

        );

        repeat (5) @(posedge clk);

        check_register(

            STATUS_ADDR,

            STATUS_DEFAULT,

            "START cancelled by simultaneous software reset"

        );

        check_register(

            RESULT_ADDR,

            RESULT_DEFAULT,

            "Cancelled instruction produces no RESULT"

        );


        // ============================================================
        // TEST 23: Karatsuba persistent state reset
        // ============================================================

        $display("TEST 23: Karatsuba state reset");

        software_reset();


        // Populate intermediate state.

        execute_op(

            OpWidth'(karats_1),

            32'h80000000,
            32'h80000001,
            32'b0,

            32'h80000000,

            "Karatsuba state initialization 1"

        );

        execute_op(

            OpWidth'(karats_2),

            32'h00000003,
            32'h00000005,
            32'b0,

            32'b0,

            "Karatsuba state initialization 2"

        );


        // Verify that saved state is nonzero before reset.

        execute_op(

            OpWidth'(karats_4),

            32'b0,
            32'b0,
            32'b0,

            32'hC000000F,

            "Karatsuba intermediate state retained"

        );


        // Clear state through the OBI interface.

        software_reset();

        execute_op(

            OpWidth'(karats_4),

            32'b0,
            32'b0,
            32'b0,

            32'b0,

            "Karatsuba intermediate state cleared"

        );


        // ============================================================
        // TEST 24: Restart Karatsuba after reset
        // ============================================================

        $display("TEST 24: Karatsuba restart");

        test_karatsuba(

            64'h123456789ABCDEF0,

            64'hFEDCBA9876543210

        );


        // ============================================================
        // TEST 25: Final hardware reset
        // ============================================================

        $display("TEST 25: Final hardware reset");

        hardware_reset();

        execute_op(

            OpWidth'(karats_4),

            32'b0,
            32'b0,
            32'b0,

            32'b0,

            "Hardware reset clears Karatsuba state"

        );


        // ============================================================
        // FINAL PER-OPCODE VERIFICATION REPORT
        // ============================================================

        $display("");
        $display("==============================================================");
        $display("HORCRUX TOP PER-OPCODE NUMERICAL VERIFICATION");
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
        // FINAL SUMMARY
        // ============================================================

        $display("");
        $display("==============================================================");
        $display("HORCRUX TOP-LEVEL TEST SUMMARY");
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

            "OBI transactions           : %0d",

            obi_transactions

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
            $display("ALL HORCRUX TOP-LEVEL TESTS PASSED");
            $display("ALL 32 INSTRUCTIONS VERIFIED THROUGH OBI");
            $display("");

            $finish;

        end else begin

            $display("");
            $display("HORCRUX TOP-LEVEL VERIFICATION FAILED");
            $display("");

            $fatal(1, "One or more top-level tests failed");

        end

    end

endmodule
