`timescale 1ns / 1ps

// Standalone Urbana-board DDR3 checkpoint.
//
// LED[0] = MIG calibration complete
// LED[1] = 200 MHz reference clock locked
// LED[2] = write/read test finished
// LED[3] = test passed
// LED[4] = test/protocol error
module gb_ddr3_memory_test_top (
    input  logic        clk_100_i,
    input  logic        sys_clk_p,
    input  logic        sys_clk_n,
    input  logic        sys_rst,
    output logic [4:0]  LED,

    inout  wire [15:0]  ddr3_dq,
    inout  wire [1:0]   ddr3_dqs_n,
    inout  wire [1:0]   ddr3_dqs_p,
    output logic [12:0] ddr3_addr,
    output logic [2:0]  ddr3_ba,
    output logic        ddr3_ras_n,
    output logic        ddr3_cas_n,
    output logic        ddr3_we_n,
    output logic        ddr3_reset_n,
    output logic        ddr3_ck_p,
    output logic        ddr3_ck_n,
    output logic        ddr3_cke,
    output logic [1:0]  ddr3_dm,
    output logic        ddr3_odt
);
    localparam logic [127:0] TEST_PATTERN =
        128'h0011_2233_4455_6677_8899_AABB_CCDD_EEFF;

    typedef enum logic [2:0] {
        WAIT_CALIBRATION,
        WRITE_FIRST_BEAT,
        WRITE_SECOND_BEAT,
        SEND_READ_COMMAND,
        WAIT_READ_DATA,
        TEST_COMPLETE
    } test_state_t;

    test_state_t state;
    logic clk_ref_200;
    logic clk_ref_locked;
    logic mig_sys_rst;
    logic ui_clk;
    logic ui_clk_sync_rst;
    logic init_calib_complete;

    logic [26:0] app_addr;
    logic [2:0]  app_cmd;
    logic        app_en;
    logic        app_rdy;
    logic [63:0] app_wdf_data;
    logic        app_wdf_end;
    logic [7:0]  app_wdf_mask;
    logic        app_wdf_wren;
    logic        app_wdf_rdy;
    logic [63:0] app_rd_data;
    logic        app_rd_data_end;
    logic        app_rd_data_valid;

    logic [63:0] first_read_beat;
    logic        first_read_seen;
    logic        test_done;
    logic        test_pass;
    logic        test_error;
    logic        unused_ddr3_cs_n;
    logic [11:0] unused_device_temp;
    logic        unused_app_sr_active;
    logic        unused_app_ref_ack;
    logic        unused_app_zq_ack;

    assign mig_sys_rst = sys_rst || !clk_ref_locked;
    assign LED = {test_error, test_pass, test_done,
                  clk_ref_locked, init_calib_complete};

    ddr_ref_clk_wiz reference_clock_generator (
        .clk_out1 (clk_ref_200),
        .reset    (sys_rst),
        .locked   (clk_ref_locked),
        .clk_in1  (clk_100_i)
    );

    always_comb begin
        app_addr     = 27'h0000000;
        app_cmd      = 3'b000;
        app_en       = 1'b0;
        app_wdf_data = TEST_PATTERN[63:0];
        app_wdf_end  = 1'b0;
        app_wdf_mask = 8'h00;
        app_wdf_wren = 1'b0;

        case (state)
            WRITE_FIRST_BEAT: begin
                // Couple the command and first data handshakes so neither
                // FIFO can advance without the other.
                app_en       = app_rdy && app_wdf_rdy;
                app_wdf_wren = app_rdy && app_wdf_rdy;
            end

            WRITE_SECOND_BEAT: begin
                app_wdf_data = TEST_PATTERN[127:64];
                app_wdf_end  = 1'b1;
                app_wdf_wren = 1'b1;
            end

            SEND_READ_COMMAND: begin
                app_cmd = 3'b001;
                app_en  = 1'b1;
            end

            default: begin
            end
        endcase
    end

    always_ff @(posedge ui_clk) begin
        if (ui_clk_sync_rst || !init_calib_complete) begin
            state           <= WAIT_CALIBRATION;
            first_read_beat <= '0;
            first_read_seen <= 1'b0;
            test_done       <= 1'b0;
            test_pass       <= 1'b0;
            test_error      <= 1'b0;
        end else begin
            case (state)
                WAIT_CALIBRATION: begin
                    state <= WRITE_FIRST_BEAT;
                end

                WRITE_FIRST_BEAT: begin
                    if (app_rdy && app_wdf_rdy)
                        state <= WRITE_SECOND_BEAT;
                end

                WRITE_SECOND_BEAT: begin
                    if (app_wdf_rdy)
                        state <= SEND_READ_COMMAND;
                end

                SEND_READ_COMMAND: begin
                    if (app_rdy) begin
                        first_read_seen <= 1'b0;
                        state <= WAIT_READ_DATA;
                    end
                end

                WAIT_READ_DATA: begin
                    if (app_rd_data_valid) begin
                        if (!first_read_seen) begin
                            if (app_rd_data_end) begin
                                test_done  <= 1'b1;
                                test_error <= 1'b1;
                                state      <= TEST_COMPLETE;
                            end else begin
                                first_read_beat <= app_rd_data;
                                first_read_seen <= 1'b1;
                            end
                        end else if (app_rd_data_end) begin
                            test_done <= 1'b1;
                            if ({app_rd_data, first_read_beat} == TEST_PATTERN)
                                test_pass <= 1'b1;
                            else
                                test_error <= 1'b1;
                            state <= TEST_COMPLETE;
                        end else begin
                            test_done  <= 1'b1;
                            test_error <= 1'b1;
                            state      <= TEST_COMPLETE;
                        end
                    end
                end

                TEST_COMPLETE: begin
                    state <= TEST_COMPLETE;
                end

                default: begin
                    test_done  <= 1'b1;
                    test_error <= 1'b1;
                    state      <= TEST_COMPLETE;
                end
            endcase
        end
    end

    mig_7series_0 mig (
        .ddr3_dq             (ddr3_dq),
        .ddr3_dqs_n          (ddr3_dqs_n),
        .ddr3_dqs_p          (ddr3_dqs_p),
        .ddr3_addr           (ddr3_addr),
        .ddr3_ba             (ddr3_ba),
        .ddr3_ras_n          (ddr3_ras_n),
        .ddr3_cas_n          (ddr3_cas_n),
        .ddr3_we_n           (ddr3_we_n),
        .ddr3_reset_n        (ddr3_reset_n),
        .ddr3_ck_p           (ddr3_ck_p),
        .ddr3_ck_n           (ddr3_ck_n),
        .ddr3_cke            (ddr3_cke),
        .ddr3_cs_n           (unused_ddr3_cs_n),
        .ddr3_dm             (ddr3_dm),
        .ddr3_odt            (ddr3_odt),
        .sys_clk_p           (sys_clk_p),
        .sys_clk_n           (sys_clk_n),
        .clk_ref_i           (clk_ref_200),
        .app_addr            (app_addr),
        .app_cmd             (app_cmd),
        .app_en              (app_en),
        .app_wdf_data        (app_wdf_data),
        .app_wdf_end         (app_wdf_end),
        .app_wdf_mask        (app_wdf_mask),
        .app_wdf_wren        (app_wdf_wren),
        .app_rd_data         (app_rd_data),
        .app_rd_data_end     (app_rd_data_end),
        .app_rd_data_valid   (app_rd_data_valid),
        .app_rdy             (app_rdy),
        .app_wdf_rdy         (app_wdf_rdy),
        .app_sr_req          (1'b0),
        .app_ref_req         (1'b0),
        .app_zq_req          (1'b0),
        .app_sr_active       (unused_app_sr_active),
        .app_ref_ack         (unused_app_ref_ack),
        .app_zq_ack          (unused_app_zq_ack),
        .ui_clk              (ui_clk),
        .ui_clk_sync_rst     (ui_clk_sync_rst),
        .init_calib_complete (init_calib_complete),
        .device_temp         (unused_device_temp),
        .sys_rst             (mig_sys_rst)
    );
endmodule
