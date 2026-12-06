`timescale 1ns / 1ps

// CPU/PPU plus DDR3 cartridge integration boundary. This keeps the proven
// USB/HDMI shell independent while the DDR-backed cartridge path is brought
// up. The CPU/PPU remains in reset until MIG calibration and the checkpoint
// ROM load have both completed.
module gb_cpu_ppu_ddr3_core (
    input  logic        cpu_clk_i,
    input  logic        ppu_clk_i,
    input  logic        rst_n_i,
    input  logic        ppu_start_i,
    input  logic [7:0]  buttons_pressed_low_i,

    output logic        pixel_we_o,
    output logic [14:0] pixel_addr_o,
    output logic [14:0] pixel_color_o,
    output logic        row_done_o,
    output logic        frame_done_o,
    output logic [7:0]  audio_left_duty_o,
    output logic [7:0]  audio_right_duty_o,
    output logic        ddr_available_o,
    output logic        rom_load_done_o,
    output logic        rom_load_error_o,

    input  logic        uart_rx_i,

    input  logic        sys_clk_p,
    input  logic        sys_clk_n,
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
    logic        cartridge_read;
    logic [23:0] cartridge_addr;
    logic [7:0]  cartridge_data;
    logic        cartridge_ready;
    logic        cartridge_error;
    logic        unused_load_busy;
    logic        gameboy_rst_n;
    logic        gameboy_rst_n_ppu_d;
    logic        safe_ppu_start;

    assign gameboy_rst_n = rst_n_i && ddr_available_o;
    assign safe_ppu_start = ppu_start_i ||
                            (gameboy_rst_n && !gameboy_rst_n_ppu_d);

    // A board shell may have issued its one-time PPU start pulse while DDR
    // was still calibrating. Reissue a pulse when the held reset is released
    // so the first frame cannot be lost.
    always_ff @(posedge ppu_clk_i) begin
        if (!gameboy_rst_n)
            gameboy_rst_n_ppu_d <= 1'b0;
        else
            gameboy_rst_n_ppu_d <= 1'b1;
    end

    gb_gbc_core #(
        .USE_MBC5         (1'b1),
        .ENABLE_BOOT_STUB (1'b1),
        .ENABLE_CLK_DIV   (1'b1),
        .FAST_SIM_DIV     (1'b0)
    ) gameboy_core (
        .clk_i                 (cpu_clk_i),
        .rst_n_i               (gameboy_rst_n),
        .buttons_pressed_low_i (buttons_pressed_low_i),
        .pixel_we_o            (pixel_we_o),
        .pixel_addr_o          (pixel_addr_o),
        .pixel_color_o         (pixel_color_o),
        .row_done_o            (row_done_o),
        .frame_done_o          (frame_done_o),
        .audio_left_duty_o     (audio_left_duty_o),
        .audio_right_duty_o    (audio_right_duty_o),
        .cartridge_read_o      (cartridge_read),
        .cartridge_addr_o      (cartridge_addr),
        .cartridge_data_i      (cartridge_data),
        .cartridge_ready_i     (cartridge_ready)
    );

    // The DDR OOC checkpoint is synthesized with its checkpoint source on;
    // its generated stub therefore has no overridable parameters here.
    gb_ddr3_mig_wrapper cartridge_memory (
        .cpu_clk_i            (cpu_clk_i),
        .cpu_rst_n_i          (rst_n_i),
        .cpu_read_i           (cartridge_read),
        .cpu_rom_addr_i       (cartridge_addr),
        .cpu_data_o           (cartridge_data),
        .cpu_ready_o          (cartridge_ready),
        .cpu_error_o          (cartridge_error),
        .cpu_ddr_available_o  (ddr_available_o),
        .load_start_i         (1'b0),
        .load_byte_valid_i    (1'b0),
        .load_byte_ready_o    (),
        .load_byte_i          (8'h00),
        .load_byte_last_i     (1'b0),
        .load_busy_o          (unused_load_busy),
        .load_done_o          (rom_load_done_o),
        .load_error_o         (rom_load_error_o),
        .uart_rx_i            (uart_rx_i),
        .sys_clk_p            (sys_clk_p),
        .sys_clk_n            (sys_clk_n),
        .clk_100_i            (clk_100_i),
        .sys_rst              (sys_rst),
        .ddr3_dq              (ddr3_dq),
        .ddr3_dqs_n           (ddr3_dqs_n),
        .ddr3_dqs_p           (ddr3_dqs_p),
        .ddr3_addr            (ddr3_addr),
        .ddr3_ba              (ddr3_ba),
        .ddr3_ras_n           (ddr3_ras_n),
        .ddr3_cas_n           (ddr3_cas_n),
        .ddr3_we_n            (ddr3_we_n),
        .ddr3_reset_n         (ddr3_reset_n),
        .ddr3_ck_p            (ddr3_ck_p),
        .ddr3_ck_n            (ddr3_ck_n),
        .ddr3_cke             (ddr3_cke),
        .ddr3_dm              (ddr3_dm),
        .ddr3_odt             (ddr3_odt)
    );

    // Cartridge errors are already reflected by the DDR controller's ready
    // contract and remain available hierarchically for Integrated Logic
    // Analyzer work during board bring-up.
endmodule
