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


module CPU_top(
    input  logic        clk_i,
    input  logic        rst_n_i,
    input  logic [7:0]  buttons_pressed_low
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
    Memory_Wrapper BRAM_Unit(.rst_n_i(rst_n_i), .clk_i(clk_i), .addr_o(addr_o), .data_i(data_o), .data_o(data_i), .rd_o(rd_o), .wr_o(wr_o), .mreq_i(mreq_o), .buttons_pressed_low(buttons_pressed_low), .ddr3_r_o(ddr3_r_o));
    Latency_Controller Latency(.addr_i(addr_o), .rst_n_i(rst_n_i), .mreq_i(mreq_o), .rd_i(rd_o), .wait_n_o(wait_n_i), .ddr_ready_i(ddr3_r_o));//.ddr_ready() signal not available yet
endmodule
