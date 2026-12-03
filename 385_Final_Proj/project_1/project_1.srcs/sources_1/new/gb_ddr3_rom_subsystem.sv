`timescale 1ns / 1ps

// Complete controller-facing cartridge ROM path. This module intentionally
// stops at the native MIG UI so it can be simulated without a DDR3 model and
// later connected directly to the generated Urbana-board MIG instance.
module gb_ddr3_rom_subsystem (
    input  logic        cpu_clk_i,
    input  logic        cpu_rst_n_i,
    input  logic        cpu_read_i,
    input  logic [23:0] cpu_rom_addr_i,
    output logic [7:0]  cpu_data_o,
    output logic        cpu_ready_o,
    output logic        cpu_error_o,
    output logic        cpu_ddr_available_o,

    input  logic        ui_clk_i,
    input  logic        ui_clk_sync_rst_i,
    input  logic        init_calib_complete_i,
    input  logic        rom_ready_i,
    output logic [26:0] app_addr_o,
    output logic [2:0]  app_cmd_o,
    output logic        app_en_o,
    input  logic        app_rdy_i,
    input  logic [63:0] app_rd_data_i,
    input  logic        app_rd_data_valid_i,
    input  logic        app_rd_data_end_i
);
    (* ASYNC_REG = "TRUE" *) logic [1:0] calib_cpu_sync;
    logic cpu_path_rst_n;
    logic ui_path_rst_n;
    logic memory_ready_ui;

    logic        cpu_req_valid;
    logic        cpu_req_ready;
    logic [23:0] cpu_req_addr;
    logic        cpu_rsp_valid;
    logic [7:0]  cpu_rsp_data;
    logic        cpu_rsp_error;

    logic        ui_req_valid;
    logic        ui_req_ready;
    logic [23:0] ui_req_addr;
    logic        ui_rsp_valid;
    logic        ui_rsp_ready;
    logic [7:0]  ui_rsp_data;
    logic        ui_rsp_error;

    assign cpu_ddr_available_o = calib_cpu_sync[1];
    assign cpu_path_rst_n      = cpu_rst_n_i && calib_cpu_sync[1];
    assign ui_path_rst_n       = !ui_clk_sync_rst_i &&
                                 memory_ready_ui;

    // Form the availability flag in the UI clock domain before it enters the
    // CPU synchronizer. This avoids combinational logic on a CDC input and
    // also guarantees synchronous assertion/deassertion for the UI path.
    always_ff @(posedge ui_clk_i) begin
        if (ui_clk_sync_rst_i || !init_calib_complete_i || !rom_ready_i)
            memory_ready_ui <= 1'b0;
        else
            memory_ready_ui <= 1'b1;
    end

    always_ff @(posedge cpu_clk_i or negedge cpu_rst_n_i) begin
        if (!cpu_rst_n_i)
            calib_cpu_sync <= 2'b00;
        else
            calib_cpu_sync <= {calib_cpu_sync[0], memory_ready_ui};
    end

    gb_cartridge_rom_bridge cpu_frontend (
        .clk_i          (cpu_clk_i),
        .rst_n_i        (cpu_path_rst_n),
        .cpu_read_i     (cpu_read_i),
        .cpu_rom_addr_i (cpu_rom_addr_i),
        .cpu_data_o     (cpu_data_o),
        .cpu_ready_o    (cpu_ready_o),
        .cpu_error_o    (cpu_error_o),
        .req_valid_o    (cpu_req_valid),
        .req_ready_i    (cpu_req_ready),
        .req_addr_o     (cpu_req_addr),
        .rsp_valid_i    (cpu_rsp_valid),
        .rsp_data_i     (cpu_rsp_data),
        .rsp_error_i    (cpu_rsp_error)
    );

    gb_async_req_rsp_bridge cdc_mailbox (
        .s_clk_i        (cpu_clk_i),
        .s_rst_n_i      (cpu_path_rst_n),
        .s_req_valid_i  (cpu_req_valid),
        .s_req_ready_o  (cpu_req_ready),
        .s_req_addr_i   (cpu_req_addr),
        .s_rsp_valid_o  (cpu_rsp_valid),
        .s_rsp_ready_i  (1'b1),
        .s_rsp_data_o   (cpu_rsp_data),
        .s_rsp_error_o  (cpu_rsp_error),
        .m_clk_i        (ui_clk_i),
        .m_rst_n_i      (ui_path_rst_n),
        .m_req_valid_o  (ui_req_valid),
        .m_req_ready_i  (ui_req_ready),
        .m_req_addr_o   (ui_req_addr),
        .m_rsp_valid_i  (ui_rsp_valid),
        .m_rsp_ready_o  (ui_rsp_ready),
        .m_rsp_data_i   (ui_rsp_data),
        .m_rsp_error_i  (ui_rsp_error)
    );

    gb_mig_rom_reader mig_reader (
        .ui_clk_i                 (ui_clk_i),
        .ui_rst_n_i               (ui_path_rst_n),
        .init_calib_complete_i    (init_calib_complete_i),
        .req_valid_i              (ui_req_valid),
        .req_ready_o              (ui_req_ready),
        .req_byte_addr_i          (ui_req_addr),
        .rsp_valid_o              (ui_rsp_valid),
        .rsp_ready_i              (ui_rsp_ready),
        .rsp_data_o               (ui_rsp_data),
        .rsp_error_o              (ui_rsp_error),
        .app_addr_o               (app_addr_o),
        .app_cmd_o                (app_cmd_o),
        .app_en_o                 (app_en_o),
        .app_rdy_i                (app_rdy_i),
        .app_rd_data_i            (app_rd_data_i),
        .app_rd_data_valid_i      (app_rd_data_valid_i),
        .app_rd_data_end_i        (app_rd_data_end_i)
    );
endmodule
