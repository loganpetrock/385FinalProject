`timescale 1ns / 1ps

// PPU subsystem wrapper. The VRAM interface uses physical offsets; the CPU
// wrapper is responsible for translating those offsets into 0x8000-0x9FFF.
module gb_ppu_wrapper (
    input  logic        clk_i,
    input  logic        rst_n_i,
    input  logic        start_i,
    output logic        vram_rd_o,
    output logic [13:0] vram_addr_o,
    input  logic [7:0]  vram_rdata_i,
    output logic        pixel_we_o,
    output logic [14:0] pixel_addr_o,
    output logic [14:0] pixel_color_o,
    output logic        row_done_o,
    output logic        frame_done_o
);
    gb_ppu ppu (
        .clk_i        (clk_i),
        .rst_n_i      (rst_n_i),
        .start_i      (start_i),
        .vram_rd_o    (vram_rd_o),
        .vram_addr_o  (vram_addr_o),
        .vram_rdata_i (vram_rdata_i),
        .ppu_we_o     (pixel_we_o),
        .ppu_addr_o   (pixel_addr_o),
        .ppu_color_o  (pixel_color_o),
        .row_done_o   (row_done_o),
        .frame_done_o (frame_done_o)
    );
endmodule
