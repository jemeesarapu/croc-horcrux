`timescale 1ns / 1ps

module keccak32 (
    input  logic        clk_i,
    input  logic        rst_ni,
    input  logic        soft_rst_i,    // NEW_JM: synchronous soft reset

    // Core control and status
    input  logic        start_i,
    output logic        busy_o,
    output logic        done_o,

    // Direct 32-bit state word interface
    input  logic        state_we_i,
    input  logic [5:0]  state_addr_i,
    input  logic [31:0] state_wdata_i,
    input  logic [5:0]  state_raddr_i,
    output logic [31:0] state_rdata_o
);

    localparam int STATE_WORDS = 50;
    localparam int NUM_ROUNDS  = 24;

    // Each logical 64-bit lane:
    // state[2*lane]     = lower 32 bits
    // state[2*lane + 1] = upper 32 bits

    logic [31:0] state [0:STATE_WORDS-1];

    logic       busy;
    logic       done;
    logic [4:0] round_counter;

    // Intermediate combinational signals

    logic [31:0] theta_state  [0:STATE_WORDS-1];
    logic [31:0] rho_pi_state [0:STATE_WORDS-1];
    logic [31:0] next_state   [0:STATE_WORDS-1];

    logic [31:0] c_lo [0:4];
    logic [31:0] c_hi [0:4];
    logic [31:0] d_lo [0:4];
    logic [31:0] d_hi [0:4];

    // ------------------------------------------------------------
    // Rho rotation offsets
    // ------------------------------------------------------------

    function automatic int rho_offset(input int lane);
        case (lane)
            0:  rho_offset = 0;
            1:  rho_offset = 1;
            2:  rho_offset = 62;
            3:  rho_offset = 28;
            4:  rho_offset = 27;

            5:  rho_offset = 36;
            6:  rho_offset = 44;
            7:  rho_offset = 6;
            8:  rho_offset = 55;
            9:  rho_offset = 20;

            10: rho_offset = 3;
            11: rho_offset = 10;
            12: rho_offset = 43;
            13: rho_offset = 25;
            14: rho_offset = 39;

            15: rho_offset = 41;
            16: rho_offset = 45;
            17: rho_offset = 15;
            18: rho_offset = 21;
            19: rho_offset = 8;

            20: rho_offset = 18;
            21: rho_offset = 2;
            22: rho_offset = 61;
            23: rho_offset = 56;
            24: rho_offset = 14;

            default: rho_offset = 0;
        endcase
    endfunction

    // ------------------------------------------------------------
    // Iota round constants: lower 32 bits
    // ------------------------------------------------------------

    function automatic logic [31:0] rc_lo(
        input logic [4:0] round
    );
        case (round)
            5'd0:  rc_lo = 32'h0000_0001;
            5'd1:  rc_lo = 32'h0000_8082;
            5'd2:  rc_lo = 32'h0000_808A;
            5'd3:  rc_lo = 32'h8000_8000;
            5'd4:  rc_lo = 32'h0000_808B;
            5'd5:  rc_lo = 32'h8000_0001;
            5'd6:  rc_lo = 32'h8000_8081;
            5'd7:  rc_lo = 32'h0000_8009;
            5'd8:  rc_lo = 32'h0000_008A;
            5'd9:  rc_lo = 32'h0000_0088;
            5'd10: rc_lo = 32'h8000_8009;
            5'd11: rc_lo = 32'h8000_000A;
            5'd12: rc_lo = 32'h8000_808B;
            5'd13: rc_lo = 32'h0000_008B;
            5'd14: rc_lo = 32'h0000_8089;
            5'd15: rc_lo = 32'h0000_8003;
            5'd16: rc_lo = 32'h0000_8002;
            5'd17: rc_lo = 32'h0000_0080;
            5'd18: rc_lo = 32'h0000_800A;
            5'd19: rc_lo = 32'h8000_000A;
            5'd20: rc_lo = 32'h8000_8081;
            5'd21: rc_lo = 32'h0000_8080;
            5'd22: rc_lo = 32'h8000_0001;
            5'd23: rc_lo = 32'h8000_8008;

            default: rc_lo = 32'h0000_0000;
        endcase
    endfunction

    // ------------------------------------------------------------
    // Iota round constants: upper 32 bits
    // ------------------------------------------------------------

    function automatic logic [31:0] rc_hi(
        input logic [4:0] round
    );
        case (round)
            5'd0:  rc_hi = 32'h0000_0000;
            5'd1:  rc_hi = 32'h0000_0000;
            5'd2:  rc_hi = 32'h8000_0000;
            5'd3:  rc_hi = 32'h8000_0000;
            5'd4:  rc_hi = 32'h0000_0000;
            5'd5:  rc_hi = 32'h0000_0000;
            5'd6:  rc_hi = 32'h8000_0000;
            5'd7:  rc_hi = 32'h8000_0000;
            5'd8:  rc_hi = 32'h0000_0000;
            5'd9:  rc_hi = 32'h0000_0000;
            5'd10: rc_hi = 32'h0000_0000;
            5'd11: rc_hi = 32'h0000_0000;
            5'd12: rc_hi = 32'h0000_0000;
            5'd13: rc_hi = 32'h8000_0000;
            5'd14: rc_hi = 32'h8000_0000;
            5'd15: rc_hi = 32'h8000_0000;
            5'd16: rc_hi = 32'h8000_0000;
            5'd17: rc_hi = 32'h8000_0000;
            5'd18: rc_hi = 32'h0000_0000;
            5'd19: rc_hi = 32'h8000_0000;
            5'd20: rc_hi = 32'h8000_0000;
            5'd21: rc_hi = 32'h8000_0000;
            5'd22: rc_hi = 32'h0000_0000;
            5'd23: rc_hi = 32'h8000_0000;

            default: rc_hi = 32'h0000_0000;
        endcase
    endfunction

    // ------------------------------------------------------------
    // 64-bit rotate-left: lower 32-bit result
    // ------------------------------------------------------------

    function automatic logic [31:0] rotate_lo(
        input logic [31:0] lo,
        input logic [31:0] hi,
        input int          n
    );
        int s;

        begin
            s = n % 64;

            if (s < 0)
                s = s + 64;

            if (s == 0) begin
                rotate_lo = lo;
            end else if (s < 32) begin
                rotate_lo = (lo << s) | (hi >> (32 - s));
            end else if (s == 32) begin
                rotate_lo = hi;
            end else begin
                s = s - 32;
                rotate_lo = (hi << s) | (lo >> (32 - s));
            end
        end
    endfunction

    // ------------------------------------------------------------
    // 64-bit rotate-left: upper 32-bit result
    // ------------------------------------------------------------

    function automatic logic [31:0] rotate_hi(
        input logic [31:0] lo,
        input logic [31:0] hi,
        input int          n
    );
        int s;

        begin
            s = n % 64;

            if (s < 0)
                s = s + 64;

            if (s == 0) begin
                rotate_hi = hi;
            end else if (s < 32) begin
                rotate_hi = (hi << s) | (lo >> (32 - s));
            end else if (s == 32) begin
                rotate_hi = lo;
            end else begin
                s = s - 32;
                rotate_hi = (lo << s) | (hi >> (32 - s));
            end
        end
    endfunction

    // ------------------------------------------------------------
    // Combinational Keccak round
    //
    // Theta -> Rho -> Pi -> Chi -> Iota
    // ------------------------------------------------------------

    always_comb begin
        int x, y, lane, dst, rot;
        int xp1, xm1, xp2;

        // Theta: column parity

        for (x = 0; x < 5; x = x + 1) begin

            c_lo[x] = state[2*(x + 0)]  ^
                      state[2*(x + 5)]  ^
                      state[2*(x + 10)] ^
                      state[2*(x + 15)] ^
                      state[2*(x + 20)];

            c_hi[x] = state[2*(x + 0)  + 1] ^
                      state[2*(x + 5)  + 1] ^
                      state[2*(x + 10) + 1] ^
                      state[2*(x + 15) + 1] ^
                      state[2*(x + 20) + 1];
        end

        // Theta: adjacent column mixing

        for (x = 0; x < 5; x = x + 1) begin

            xm1 = (x + 4) % 5;
            xp1 = (x + 1) % 5;

            d_lo[x] = c_lo[xm1] ^
                      ((c_lo[xp1] << 1) |
                       (c_hi[xp1] >> 31));

            d_hi[x] = c_hi[xm1] ^
                      ((c_hi[xp1] << 1) |
                       (c_lo[xp1] >> 31));
        end

        // Theta: update each lane

        for (lane = 0; lane < 25; lane = lane + 1) begin

            x = lane % 5;

            theta_state[2*lane] =
                state[2*lane] ^ d_lo[x];

            theta_state[2*lane + 1] =
                state[2*lane + 1] ^ d_hi[x];
        end

        // Rho and Pi: rotation and permutation

        for (lane = 0; lane < 25; lane = lane + 1) begin

            x   = lane % 5;
            y   = lane / 5;
            dst = y + 5 * ((2*x + 3*y) % 5);
            rot = rho_offset(lane);

            rho_pi_state[2*dst] = rotate_lo(
                theta_state[2*lane],
                theta_state[2*lane + 1],
                rot
            );

            rho_pi_state[2*dst + 1] = rotate_hi(
                theta_state[2*lane],
                theta_state[2*lane + 1],
                rot
            );
        end

        // Chi: nonlinear row mixing

        for (y = 0; y < 5; y = y + 1) begin
            for (x = 0; x < 5; x = x + 1) begin

                lane = x + 5*y;
                xp1  = ((x + 1) % 5) + 5*y;
                xp2  = ((x + 2) % 5) + 5*y;

                next_state[2*lane] =
                    rho_pi_state[2*lane] ^
                    ((~rho_pi_state[2*xp1]) &
                       rho_pi_state[2*xp2]);

                next_state[2*lane + 1] =
                    rho_pi_state[2*lane + 1] ^
                    ((~rho_pi_state[2*xp1 + 1]) &
                       rho_pi_state[2*xp2 + 1]);
            end
        end

        // Iota: round constant injection

        next_state[0] = next_state[0] ^ rc_lo(round_counter);
        next_state[1] = next_state[1] ^ rc_hi(round_counter);

    end

    // ------------------------------------------------------------
    // Direct state readback
    // ------------------------------------------------------------

    always_comb begin
        if (int'(state_raddr_i) < STATE_WORDS) begin
            state_rdata_o = state[state_raddr_i];
        end else begin
            state_rdata_o = 32'h0000_0000;
        end
    end

    assign busy_o = busy;
    assign done_o = done;

    // ------------------------------------------------------------
    // Sequential state machine and state writes
    // ------------------------------------------------------------

    always_ff @(posedge clk_i or negedge rst_ni) begin

        // Global asynchronous reset

        if (!rst_ni) begin

            busy          <= 1'b0;
            done          <= 1'b0;
            round_counter <= 5'd0;

            for (int i = 0; i < STATE_WORDS; i = i + 1) begin
                state[i] <= 32'h0000_0000;
            end

        // NEW_JM: synchronous soft reset
        // Clears state and aborts any active permutation.

        end else if (soft_rst_i) begin

            busy          <= 1'b0;
            done          <= 1'b0;
            round_counter <= 5'd0;

            for (int i = 0; i < STATE_WORDS; i = i + 1) begin
                state[i] <= 32'h0000_0000;
            end

        end else begin

            // Start a new permutation

            if (start_i && !busy) begin
                busy          <= 1'b1;
                done          <= 1'b0;
                round_counter <= 5'd0;
            end

            // Execute one complete round per clock cycle

            if (busy) begin

                for (int i = 0; i < STATE_WORDS; i = i + 1) begin
                    state[i] <= next_state[i];
                end

                // Complete permutation after round 23

                if (round_counter == 5'(NUM_ROUNDS - 1)) begin
                    busy <= 1'b0;
                    done <= 1'b1;
                end else begin
                    round_counter <= round_counter + 5'd1;
                end

            // State writes are permitted only when idle

            end else if (state_we_i &&
                        (int'(state_addr_i) < STATE_WORDS)) begin

                state[state_addr_i] <= state_wdata_i;

            end
        end
    end

endmodule
