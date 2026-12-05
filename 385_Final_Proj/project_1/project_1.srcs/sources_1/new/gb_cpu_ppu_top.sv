`timescale 1ns / 1ps

// CPU/PPU integration boundary. The CPU subsystem owns VRAM Port B and the
// PPU subsystem reads through Port A. The two ports may use independent clocks.
module gb_cpu_ppu_top #(
    parameter bit USE_EXTERNAL_CARTRIDGE = 1'b0,
    parameter bit USE_MBC5 = 1'b0
) (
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
    output logic        cartridge_read_o,
    output logic [23:0] cartridge_addr_o,
    input  logic [7:0]  cartridge_data_i,
    input  logic        cartridge_ready_i
);
    logic        ppu_vram_rd;
    logic [13:0] ppu_vram_addr;
    logic [7:0]  ppu_vram_rdata;

    gb_cpu_wrapper #(
        .USE_EXTERNAL_CARTRIDGE(USE_EXTERNAL_CARTRIDGE),
        .USE_MBC5(USE_MBC5)
    ) cpu_subsystem (
        .cpu_clk_i             (cpu_clk_i),
        .ppu_clk_i             (ppu_clk_i),
        .rst_n_i               (rst_n_i),
        .buttons_pressed_low_i (buttons_pressed_low_i),
        .ppu_vram_rd_i         (ppu_vram_rd),
        .ppu_vram_addr_i       (ppu_vram_addr),
        .ppu_vram_rdata_o      (ppu_vram_rdata),
        .cartridge_read_o      (cartridge_read_o),
        .cartridge_addr_o      (cartridge_addr_o),
        .cartridge_data_i      (cartridge_data_i),
        .cartridge_ready_i     (cartridge_ready_i)
    );

    gb_ppu_wrapper ppu_subsystem (
        .clk_i         (ppu_clk_i),
        .rst_n_i       (rst_n_i),
        .start_i       (ppu_start_i),
        .vram_rd_o     (ppu_vram_rd),
        .vram_addr_o   (ppu_vram_addr),
        .vram_rdata_i  (ppu_vram_rdata),
        .pixel_we_o    (pixel_we_o),
        .pixel_addr_o  (pixel_addr_o),
        .pixel_color_o (pixel_color_o),
        .row_done_o    (row_done_o),
        .frame_done_o  (frame_done_o)
    );
endmodule
