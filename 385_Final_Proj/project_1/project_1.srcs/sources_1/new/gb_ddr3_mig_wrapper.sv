`timescale 1ns / 1ps

// Board-facing wrapper joining the verified cartridge read subsystem to the
// generated Urbana-board MIG. It is deliberately separate from the working
// HDMI top so DDR3 can be synthesized and tested as an independent checkpoint.
module gb_ddr3_mig_wrapper #(
    parameter bit USE_CHECKPOINT_ROM_SOURCE = 1'b1,
    parameter bit USE_UART_ROM_SOURCE = 1'b0
) (
    input  logic        cpu_clk_i,
    input  logic        cpu_rst_n_i,
    input  logic        cpu_read_i,
    input  logic [23:0] cpu_rom_addr_i,
    output logic [7:0]  cpu_data_o,
    output logic        cpu_ready_o,
    output logic        cpu_error_o,
    output logic        cpu_ddr_available_o,

    // Sequential cartridge byte stream. Assert load_start_i once after MIG
    // calibration, then present bytes from address zero through the final byte.
    input  logic        load_start_i,
    input  logic        load_byte_valid_i,
    output logic        load_byte_ready_o,
    input  logic [7:0]  load_byte_i,
    input  logic        load_byte_last_i,
    output logic        load_busy_o,
    output logic        load_done_o,
    output logic        load_error_o,

    // Receive-only PC upload path. The UART source is selected at synthesis
    // time for the digital-ROM target; the MicroBlaze may observe the same pin.
    input  logic        uart_rx_i,

    input  logic        sys_clk_p,
    input  logic        sys_clk_n,
    // N15 board clock. A dedicated clock wizard creates MIG's required
    // internally buffered 200 MHz IDELAY reference.
    input  logic        clk_100_i,
    input  logic        sys_rst,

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
    logic        ui_clk;
    logic        ui_clk_sync_rst;
    logic        init_calib_complete;
    logic        clk_ref_200;
    logic        clk_ref_locked;
    logic        mig_sys_rst;
    logic [26:0] app_addr;
    logic [2:0]  app_cmd;
    logic        app_en;
    logic        app_rdy;
    logic [63:0] app_rd_data;
    logic        app_rd_data_end;
    logic        app_rd_data_valid;
    logic [63:0] app_wdf_data;
    logic        app_wdf_end;
    logic [7:0]  app_wdf_mask;
    logic        app_wdf_wren;
    logic        app_wdf_rdy;
    logic        unused_app_sr_active;
    logic        unused_app_ref_ack;
    logic        unused_app_zq_ack;
    logic [11:0] unused_device_temp;
    logic        unused_ddr3_cs_n;
    logic        selected_load_start;
    logic        selected_load_byte_valid;
    logic        selected_load_byte_ready;
    logic [7:0]  selected_load_byte;
    logic        selected_load_byte_last;
    logic        checkpoint_load_start;
    logic        checkpoint_load_byte_valid;
    logic        checkpoint_load_byte_ready;
    logic [7:0]  checkpoint_load_byte;
    logic        checkpoint_load_byte_last;
    logic        unused_checkpoint_source_done;
    logic        uart_load_start;
    logic        uart_load_byte_valid;
    logic        uart_load_byte_ready;
    logic [7:0]  uart_load_byte;
    logic        uart_load_byte_last;
    logic        unused_uart_source_done;
    logic        uart_protocol_error;
    logic        controller_load_error;

    assign mig_sys_rst = sys_rst || !clk_ref_locked;
    assign load_error_o = controller_load_error || uart_protocol_error;

    generate
        if (USE_CHECKPOINT_ROM_SOURCE) begin : use_checkpoint_source
            assign selected_load_start       = checkpoint_load_start;
            assign selected_load_byte_valid  = checkpoint_load_byte_valid;
            assign selected_load_byte        = checkpoint_load_byte;
            assign selected_load_byte_last   = checkpoint_load_byte_last;
            assign checkpoint_load_byte_ready = selected_load_byte_ready;
            assign uart_load_byte_ready       = 1'b0;
            assign load_byte_ready_o          = 1'b0;
        end else if (USE_UART_ROM_SOURCE) begin : use_uart_source
            assign selected_load_start        = uart_load_start;
            assign selected_load_byte_valid   = uart_load_byte_valid;
            assign selected_load_byte         = uart_load_byte;
            assign selected_load_byte_last    = uart_load_byte_last;
            assign uart_load_byte_ready       = selected_load_byte_ready;
            assign checkpoint_load_byte_ready = 1'b0;
            assign load_byte_ready_o           = 1'b0;
        end else begin : use_external_source
            assign selected_load_start       = load_start_i;
            assign selected_load_byte_valid  = load_byte_valid_i;
            assign selected_load_byte        = load_byte_i;
            assign selected_load_byte_last   = load_byte_last_i;
            assign checkpoint_load_byte_ready = 1'b0;
            assign uart_load_byte_ready       = 1'b0;
            assign load_byte_ready_o          = selected_load_byte_ready;
        end
    endgenerate

    gb_checkpoint_rom_source checkpoint_source (
        .ui_clk_i                 (ui_clk),
        .ui_rst_i                 (ui_clk_sync_rst),
        .init_calib_complete_i    (init_calib_complete),
        .load_start_o             (checkpoint_load_start),
        .load_byte_valid_o        (checkpoint_load_byte_valid),
        .load_byte_ready_i        (checkpoint_load_byte_ready),
        .load_byte_o              (checkpoint_load_byte),
        .load_byte_last_o         (checkpoint_load_byte_last),
        .source_done_o            (unused_checkpoint_source_done)
    );

    gb_uart_rom_source #(
        .CLK_HZ        (162_500_000),
        .BAUD          (1_000_000),
        .MAX_ROM_BYTES (8_388_608)
    ) uart_source (
        .clk_i                    (ui_clk),
        .rst_i                    (ui_clk_sync_rst),
        .init_calib_complete_i    (init_calib_complete),
        .uart_rx_i                (uart_rx_i),
        .load_start_o             (uart_load_start),
        .load_byte_valid_o        (uart_load_byte_valid),
        .load_byte_ready_i        (uart_load_byte_ready),
        .load_byte_o              (uart_load_byte),
        .load_byte_last_o         (uart_load_byte_last),
        .source_done_o            (unused_uart_source_done),
        .protocol_error_o         (uart_protocol_error)
    );

    ddr_ref_clk_wiz reference_clock_generator (
        .clk_out1 (clk_ref_200),
        .reset    (sys_rst),
        .locked   (clk_ref_locked),
        .clk_in1  (clk_100_i)
    );

    mig_7series_0 mig (
        .ddr3_dq            (ddr3_dq),
        .ddr3_dqs_n         (ddr3_dqs_n),
        .ddr3_dqs_p         (ddr3_dqs_p),
        .ddr3_addr          (ddr3_addr),
        .ddr3_ba            (ddr3_ba),
        .ddr3_ras_n         (ddr3_ras_n),
        .ddr3_cas_n         (ddr3_cas_n),
        .ddr3_we_n          (ddr3_we_n),
        .ddr3_reset_n       (ddr3_reset_n),
        .ddr3_ck_p          (ddr3_ck_p),
        .ddr3_ck_n          (ddr3_ck_n),
        .ddr3_cke           (ddr3_cke),
        .ddr3_cs_n          (unused_ddr3_cs_n),
        .ddr3_dm            (ddr3_dm),
        .ddr3_odt           (ddr3_odt),
        .sys_clk_p          (sys_clk_p),
        .sys_clk_n          (sys_clk_n),
        .clk_ref_i          (clk_ref_200),
        .app_addr           (app_addr),
        .app_cmd            (app_cmd),
        .app_en             (app_en),
        .app_wdf_data       (app_wdf_data),
        .app_wdf_end        (app_wdf_end),
        .app_wdf_mask       (app_wdf_mask),
        .app_wdf_wren       (app_wdf_wren),
        .app_rd_data        (app_rd_data),
        .app_rd_data_end    (app_rd_data_end),
        .app_rd_data_valid  (app_rd_data_valid),
        .app_rdy            (app_rdy),
        .app_wdf_rdy        (app_wdf_rdy),
        .app_sr_req         (1'b0),
        .app_ref_req        (1'b0),
        .app_zq_req         (1'b0),
        .app_sr_active      (unused_app_sr_active),
        .app_ref_ack        (unused_app_ref_ack),
        .app_zq_ack         (unused_app_zq_ack),
        .ui_clk             (ui_clk),
        .ui_clk_sync_rst    (ui_clk_sync_rst),
        .init_calib_complete(init_calib_complete),
        .device_temp        (unused_device_temp),
        .sys_rst            (mig_sys_rst)
    );

    gb_ddr3_rom_image_controller rom_controller (
        .cpu_clk_i                 (cpu_clk_i),
        .cpu_rst_n_i               (cpu_rst_n_i),
        .cpu_read_i                (cpu_read_i),
        .cpu_rom_addr_i            (cpu_rom_addr_i),
        .cpu_data_o                (cpu_data_o),
        .cpu_ready_o               (cpu_ready_o),
        .cpu_error_o               (cpu_error_o),
        .cpu_ddr_available_o       (cpu_ddr_available_o),
        .ui_clk_i                  (ui_clk),
        .ui_clk_sync_rst_i         (ui_clk_sync_rst),
        .init_calib_complete_i     (init_calib_complete),
        .load_start_i              (selected_load_start),
        .load_byte_valid_i         (selected_load_byte_valid),
        .load_byte_ready_o         (selected_load_byte_ready),
        .load_byte_i               (selected_load_byte),
        .load_byte_last_i          (selected_load_byte_last),
        .load_busy_o               (load_busy_o),
        .load_done_o               (load_done_o),
        .load_error_o              (controller_load_error),
        .app_addr_o                (app_addr),
        .app_cmd_o                 (app_cmd),
        .app_en_o                  (app_en),
        .app_rdy_i                 (app_rdy),
        .app_wdf_data_o            (app_wdf_data),
        .app_wdf_end_o             (app_wdf_end),
        .app_wdf_mask_o            (app_wdf_mask),
        .app_wdf_wren_o            (app_wdf_wren),
        .app_wdf_rdy_i             (app_wdf_rdy),
        .app_rd_data_i             (app_rd_data),
        .app_rd_data_valid_i       (app_rd_data_valid),
        .app_rd_data_end_i         (app_rd_data_end)
    );
endmodule
