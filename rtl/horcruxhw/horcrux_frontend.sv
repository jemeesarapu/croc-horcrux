
module horcrux_frontend
  import horcrux_pkg::*;
#(
    parameter obi_pkg::obi_cfg_t ObiCfg = obi_pkg::ObiDefaultConfig,
    parameter type obi_req_t = logic,
    parameter type obi_rsp_t = logic
)(
    input logic clk_i,
    input logic rst_ni,

    // OBI subordinate interface
    input  obi_req_t obi_req_i,
    output obi_rsp_t obi_rsp_o,

    // Outputs to HORCRUX core
    output logic [OpWidth-1:0]  op_o,
    output logic [RegWidth-1:0] a_o,
    output logic [RegWidth-1:0] b_o,
    output logic [RegWidth-1:0] c_o,
    output logic                start_o,

    // NEW_JM: Soft reset output to core
    output logic                soft_rst_o,

    // Inputs from HORCRUX core
    input logic [RegWidth-1:0] result_i,
    input logic                done_i
);

    // ----------------------------------------------------------------
    // OBI configuration
    // ----------------------------------------------------------------

    localparam int unsigned IdW = ObiCfg.IdWidth;

    if (int'(ObiCfg.DataWidth) != RegWidth) begin : gen_cfg_check

        $fatal(
            1,
            "horcrux_frontend: ObiCfg.DataWidth must equal horcrux_pkg::RegWidth"
        );

    end


    // ----------------------------------------------------------------
    // Internal register storage
    // ----------------------------------------------------------------

    horcrux_reg_union_t regs_q;

    logic start_q;

    logic rvalid_q;

    logic [RegWidth-1:0] rdata_q;
    logic [RegWidth-1:0] rdata_d;

    logic [IdW-1:0] rid_q;


    // ----------------------------------------------------------------
    // Internal control signals
    // ----------------------------------------------------------------

    logic [AddressBits-1:0] reg_sel;
    logic [RegWidth-1:0]    wdata;

    logic req_acc;
    logic wr_en;
    logic busy;

    logic ctrl_wr;
    logic soft_rst;
    logic start_req;
    logic opnd_wr_ok;


    // ----------------------------------------------------------------
    // OBI address decoding
    //
    // Byte addresses:
    //
    // CTRL   = 0x00
    // STATUS = 0x04
    // RS1    = 0x08
    // RS2    = 0x0C
    // RS3    = 0x10
    // RESULT = 0x14
    // ----------------------------------------------------------------

    assign reg_sel = obi_req_i.a.addr[AddressBits+1:2];

    assign wdata = obi_req_i.a.wdata;


    // ----------------------------------------------------------------
    // OBI request handling
    // ----------------------------------------------------------------

    // The subordinate is always ready to accept requests.

    assign req_acc = obi_req_i.req;

    assign wr_en = req_acc & obi_req_i.a.we;


    // ----------------------------------------------------------------
    // Execution control
    // ----------------------------------------------------------------

    assign busy = regs_q.strct.status[STATUS_BUSY_BIT];

    assign ctrl_wr = wr_en & (reg_sel == CTRL_OFFSET);

    // Software reset is permitted even while BUSY.

    assign soft_rst = ctrl_wr & wdata[CTRL_SRST_BIT];

    // START is accepted only when the core is not BUSY
    // and software reset is not requested.

    assign start_req =
          ctrl_wr
        & wdata[CTRL_START_BIT]
        & ~wdata[CTRL_SRST_BIT]
        & ~busy;

    // Prevent operand and opcode modification during execution.

    assign opnd_wr_ok = wr_en & ~busy;


    // ----------------------------------------------------------------
    // NEW_JM: Soft reset synchronization
    //
    // Forward the accepted software reset request directly
    // to the core.
    //
    // Both modules sample this signal on the same clock edge.
    // ----------------------------------------------------------------

    assign soft_rst_o = soft_rst;


    // ----------------------------------------------------------------
    // Register write logic and execution state
    // ----------------------------------------------------------------

    always_ff @(posedge clk_i or negedge rst_ni) begin

        if (!rst_ni) begin

            regs_q.arr <= register_default;

            start_q <= 1'b0;

        end else begin

            // START is a one-clock-cycle pulse.

            start_q <= 1'b0;


            // --------------------------------------------------------
            // Writable registers
            // --------------------------------------------------------

            if (opnd_wr_ok) begin

                case (reg_sel)

                    CTRL_OFFSET: begin

                        // Preserve opcode during software reset.
                        // START and SRST bits are self-clearing.

                        if (!wdata[CTRL_SRST_BIT]) begin

                            regs_q.strct.ctrl <=
                                wdata & ~CTRL_SELFCLR_MASK;

                        end

                    end

                    RS1_OFFSET: begin

                        regs_q.strct.rs1 <= wdata;

                    end

                    RS2_OFFSET: begin

                        regs_q.strct.rs2 <= wdata;

                    end

                    RS3_OFFSET: begin

                        regs_q.strct.rs3 <= wdata;

                    end

                    default: begin

                        // STATUS and RESULT are read-only.

                    end

                endcase

            end


            // --------------------------------------------------------
            // Execution state control
            // --------------------------------------------------------

            if (soft_rst) begin

                // NEW_JM: Soft reset
                //
                // Clear execution status and result.
                // Preserve opcode and operand registers.
                //
                // Software reset has priority over START and DONE.

                regs_q.strct.status <= STATUS_DEFAULT;

                regs_q.strct.result <= RESULT_DEFAULT;

                start_q <= 1'b0;

            end else if (start_req) begin

                // Start a new operation.
                // BUSY = 1, DONE = 0.

                regs_q.strct.status <= STATUS_BUSY;

                start_q <= 1'b1;

            end else if (busy && done_i && !start_q) begin

                // Capture the completed result from the core.
                // BUSY = 0, DONE = 1.

                regs_q.strct.result <= result_i;

                regs_q.strct.status <= STATUS_DONE;

            end

        end

    end


    // ----------------------------------------------------------------
    // Outputs to HORCRUX core
    // ----------------------------------------------------------------

    assign start_o = start_q;

    assign op_o =
        regs_q.strct.ctrl[CTRL_OP_MSB:CTRL_OP_LSB];

    assign a_o = regs_q.strct.rs1;

    assign b_o = regs_q.strct.rs2;

    assign c_o = regs_q.strct.rs3;


    // ----------------------------------------------------------------
    // Register read multiplexer
    //
    // CTRL, STATUS and RESULT are readable.
    // RS1, RS2 and RS3 are write-only.
    // ----------------------------------------------------------------

    always_comb begin

        rdata_d = '0;

        case (reg_sel)

            CTRL_OFFSET: begin

                rdata_d = regs_q.strct.ctrl;

            end

            STATUS_OFFSET: begin

                rdata_d = regs_q.strct.status;

            end

            RESULT_OFFSET: begin

                rdata_d = regs_q.strct.result;

            end

            default: begin

                rdata_d = '0;

            end

        endcase

    end


    // ----------------------------------------------------------------
    // Registered OBI response
    // ----------------------------------------------------------------

    always_ff @(posedge clk_i or negedge rst_ni) begin

        if (!rst_ni) begin

            rvalid_q <= 1'b0;

            rdata_q <= '0;

            rid_q <= '0;

        end else begin

            rvalid_q <= req_acc;

            if (req_acc) begin

                rdata_q <= rdata_d;

                rid_q <= obi_req_i.a.aid;

            end

        end

    end


    // ----------------------------------------------------------------
    // OBI response output
    // ----------------------------------------------------------------

    always_comb begin

        obi_rsp_o = '0;

        // Always ready to accept an OBI request.

        obi_rsp_o.gnt = 1'b1;

        // Registered response.

        obi_rsp_o.rvalid = rvalid_q;

        obi_rsp_o.r.rdata = rdata_q;

        obi_rsp_o.r.rid = rid_q;

        obi_rsp_o.r.err = 1'b0;

    end


    // ----------------------------------------------------------------
    // Unused byte-enable signals
    //
    // Current implementation supports full-word MMIO accesses.
    // ----------------------------------------------------------------

    logic unused_be;

    assign unused_be = &obi_req_i.a.be;


endmodule
