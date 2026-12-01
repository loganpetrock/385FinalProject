`timescale 1ns / 1ps

// CPU subsystem wrapper. CPU_top owns the CPU-facing Port B of VRAM; this
// wrapper translates the PPU's physical VRAM offset into the Game Boy memory
// map used by Memory_Wrapper.
module gb_cpu_wrapper (
    input  logic        cpu_clk_i,
    input  logic        ppu_clk_i,
    input  logic        rst_n_i,
    input  logic [7:0]  buttons_pressed_low_i,
    input  logic        ppu_vram_rd_i,
    input  logic [13:0] ppu_vram_addr_i,
    output logic [7:0]  ppu_vram_rdata_o
);
    logic [15:0] ppu_full_addr;

    assign ppu_full_addr = 16'h8000 + {2'b00, ppu_vram_addr_i};

    CPU_top cpu_top (
        .clk_i               (cpu_clk_i),
        .rst_n_i             (rst_n_i),
        .buttons_pressed_low (buttons_pressed_low_i),
        .ppu_clk_i           (ppu_clk_i),
        .ppu_rd_i            (ppu_vram_rd_i),
        .ppu_addr_o          (ppu_full_addr),
        .ppu_data_o          (ppu_vram_rdata_o)
    );
endmodule
