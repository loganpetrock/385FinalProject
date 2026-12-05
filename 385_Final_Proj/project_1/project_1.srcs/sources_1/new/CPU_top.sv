`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 11/16/2026 07:22:57 PM
// Design Name: 
// Module Name: CPU_top
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


module CPU_top #(
    parameter bit USE_EXTERNAL_CARTRIDGE = 1'b0,
    parameter bit USE_MBC5 = 1'b0
) (
    input  logic        clk_i,
    input  logic        rst_n_i,
    input  logic [7:0]  buttons_pressed_low,
    input  logic        ppu_clk_i,
    // CPU/PPU integration: forwarded to VRAM Port A by Memory_Wrapper.
    input  logic        ppu_rd_i,
    input  logic [15:0] ppu_addr_o,
    output logic [7:0]  ppu_data_o,
    output logic        cartridge_read_o,
    output logic [23:0] cartridge_addr_o,
    input  logic [7:0]  cartridge_data_i,
    input  logic        cartridge_ready_i
    );
    logic [15:0] addr_o;
    logic [7:0] data_i;
    logic clken_i;
    logic wait_n_i;
    logic int_n_i;
    logic [7:0]  data_o;
    logic rd_o;
    logic wr_o;
    logic mreq_o;
    logic iorq_o;
    logic m1_o;
    logic halt_o;
    logic stop_o;
    logic ddr3_r_o;
    assign clken_i = 1'b1;
    assign int_n_i = 1'b1;
    sm83_wrapper CPU(.*);
    Memory_Wrapper #(
        .USE_EXTERNAL_CARTRIDGE(USE_EXTERNAL_CARTRIDGE),
        .USE_MBC5(USE_MBC5)
    ) BRAM_Unit (
        .rst_n_i             (rst_n_i),
        .cpu_clk_i           (clk_i),
        .ppu_clk_i           (ppu_clk_i),
        .addr_o              (addr_o),
        .ppu_addr_o          (ppu_addr_o),
        .ppu_rd_i            (ppu_rd_i),
        .data_i              (data_o),
        .data_o              (data_i),
        .ppu_data_o          (ppu_data_o),
        .rd_o                (rd_o),
        .wr_o                (wr_o),
        .mreq_i              (mreq_o),
        .buttons_pressed_low (buttons_pressed_low),
        .cartridge_data_i    (cartridge_data_i),
        .cartridge_ready_i   (cartridge_ready_i),
        .cartridge_read_o    (cartridge_read_o),
        .cartridge_addr_o    (cartridge_addr_o),
        .ddr3_r_o            (ddr3_r_o)
    );
    Latency_Controller Latency(.addr_i(addr_o), .rst_n_i(rst_n_i), .mreq_i(mreq_o), .rd_i(rd_o), .wait_n_o(wait_n_i), .ddr_ready_i(ddr3_r_o));//.ddr_ready() signal not available yet
endmodule
