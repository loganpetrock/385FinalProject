`timescale 1ns / 1ps

// Owns the native MIG UI during cartridge initialization, then hands it to
// the read-only CPU cartridge subsystem. Loading and CPU reads cannot overlap.
// The byte source can later be an SD-card, UART, USB, or testbench stream.
module gb_ddr3_rom_image_controller (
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
    input  logic        load_start_i,
    input  logic        load_byte_valid_i,
    output logic        load_byte_ready_o,
    input  logic [7:0]  load_byte_i,
    input  logic        load_byte_last_i,
    output logic        load_busy_o,
    output logic        load_done_o,
    output logic        load_error_o,

    output logic [26:0] app_addr_o,
    output logic [2:0]  app_cmd_o,
    output logic        app_en_o,
    input  logic        app_rdy_i,
    output logic [63:0] app_wdf_data_o,
    output logic        app_wdf_end_o,
    output logic [7:0]  app_wdf_mask_o,
    output logic        app_wdf_wren_o,
    input  logic        app_wdf_rdy_i,
    input  logic [63:0] app_rd_data_i,
    input  logic        app_rd_data_valid_i,
    input  logic        app_rd_data_end_i
);
    logic ui_path_rst_n;
    logic rom_ready;

    logic [26:0] loader_app_addr;
    logic [2:0]  loader_app_cmd;
    logic        loader_app_en;
    logic [63:0] loader_app_wdf_data;
    logic        loader_app_wdf_end;
    logic [7:0]  loader_app_wdf_mask;
    logic        loader_app_wdf_wren;

    logic [26:0] reader_app_addr;
    logic [2:0]  reader_app_cmd;
    logic        reader_app_en;

    assign ui_path_rst_n = !ui_clk_sync_rst_i && init_calib_complete_i;

    // Register the loader-to-reader ownership handoff in the UI clock domain.
    // Besides making the mux switch atomic, this prevents combinational state
    // decode from feeding the CPU-domain availability synchronizer.
    always_ff @(posedge ui_clk_i) begin
        if (ui_clk_sync_rst_i || !init_calib_complete_i)
            rom_ready <= 1'b0;
        else if (load_done_o && !load_error_o)
            rom_ready <= 1'b1;
    end

    always_comb begin
        if (rom_ready) begin
            app_addr_o     = reader_app_addr;
            app_cmd_o      = reader_app_cmd;
            app_en_o       = reader_app_en;
            app_wdf_data_o = '0;
            app_wdf_end_o  = 1'b0;
            app_wdf_mask_o = 8'hFF;
            app_wdf_wren_o = 1'b0;
        end else begin
            app_addr_o     = loader_app_addr;
            app_cmd_o      = loader_app_cmd;
            app_en_o       = loader_app_en;
            app_wdf_data_o = loader_app_wdf_data;
            app_wdf_end_o  = loader_app_wdf_end;
            app_wdf_mask_o = loader_app_wdf_mask;
            app_wdf_wren_o = loader_app_wdf_wren;
        end
    end

    gb_mig_rom_loader loader (
        .ui_clk_i                 (ui_clk_i),
        .ui_rst_n_i               (ui_path_rst_n),
        .init_calib_complete_i    (init_calib_complete_i),
        .load_start_i             (load_start_i),
        .load_byte_valid_i        (load_byte_valid_i),
        .load_byte_ready_o        (load_byte_ready_o),
        .load_byte_i              (load_byte_i),
        .load_byte_last_i         (load_byte_last_i),
        .load_busy_o              (load_busy_o),
        .load_done_o              (load_done_o),
        .load_error_o             (load_error_o),
        .app_addr_o               (loader_app_addr),
        .app_cmd_o                (loader_app_cmd),
        .app_en_o                 (loader_app_en),
        .app_rdy_i                (app_rdy_i),
        .app_wdf_data_o           (loader_app_wdf_data),
        .app_wdf_end_o            (loader_app_wdf_end),
        .app_wdf_mask_o           (loader_app_wdf_mask),
        .app_wdf_wren_o           (loader_app_wdf_wren),
        .app_wdf_rdy_i            (app_wdf_rdy_i)
    );

    gb_ddr3_rom_subsystem reader (
        .cpu_clk_i                 (cpu_clk_i),
        .cpu_rst_n_i               (cpu_rst_n_i),
        .cpu_read_i                (cpu_read_i),
        .cpu_rom_addr_i            (cpu_rom_addr_i),
        .cpu_data_o                (cpu_data_o),
        .cpu_ready_o               (cpu_ready_o),
        .cpu_error_o               (cpu_error_o),
        .cpu_ddr_available_o       (cpu_ddr_available_o),
        .ui_clk_i                  (ui_clk_i),
        .ui_clk_sync_rst_i         (ui_clk_sync_rst_i),
        .init_calib_complete_i     (init_calib_complete_i),
        .rom_ready_i               (rom_ready),
        .app_addr_o                (reader_app_addr),
        .app_cmd_o                 (reader_app_cmd),
        .app_en_o                  (reader_app_en),
        .app_rdy_i                 (app_rdy_i && rom_ready),
        .app_rd_data_i             (app_rd_data_i),
        .app_rd_data_valid_i       (app_rd_data_valid_i && rom_ready),
        .app_rd_data_end_i         (app_rd_data_end_i)
    );
endmodule
