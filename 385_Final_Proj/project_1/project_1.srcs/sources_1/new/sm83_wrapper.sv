`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 11/14/2026 12:37:18 AM
// Design Name: 
// Module Name: sm83_wrapper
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

module sm83_wrapper (
    input  logic        clk_i,
    input  logic        rst_n_i,
    input  logic        clken_i,
    input  logic        wait_n_i,
    input  logic        int_n_i,
    
    // Clean GBC Bus Interface for Partner 1's Decoder
    output logic [15:0] addr_o,
    input  logic [7:0]  data_i,
    output logic [7:0]  data_o,
    output logic        rd_o,
    output logic        wr_o,
    output logic        mreq_o,
    output logic        iorq_o,
    output logic        m1_o,
    output logic        halt_o,
    output logic        stop_o
);

    // Internal VHDL signal types
    logic        gb_rd_n;
    logic        gb_wr_n;
    logic        gb_mreq_n;
    logic        gb_iorq_n;
    logic        gb_m1_n;
    logic        gb_halt_n;
    logic        gb_stop;
    logic [15:0] gb_addr;
    logic [7:0]  gb_dout;

    // Instantiate pre-configured Game Boy VHDL wrapper (GBse)
    GBse #(
        .T2Write(1),
        .IOWait(1)
    ) cpu_inst (
        .RESET_n  (rst_n_i),
        .CLK_n    (clk_i),
        .CLKEN    (clken_i),
        .WAIT_n   (wait_n_i),
        .INT_n    (int_n_i),
        .NMI_n    (1'b1),
        .BUSRQ_n  (1'b1),
        .M1_n     (gb_m1_n),
        .MREQ_n   (gb_mreq_n),
        .IORQ_n   (gb_iorq_n),
        .RD_n     (gb_rd_n),
        .WR_n     (gb_wr_n),
        .HALT_n   (gb_halt_n),
        .STOP     (gb_stop),
        .A        (gb_addr),
        .DI       (data_i),
        .DO       (gb_dout)
    );

    // Translate active-low VHDL strobes to active-high system bus signals
    assign addr_o = gb_addr;
    assign data_o = gb_dout;
    assign rd_o   = ~gb_rd_n;
    assign wr_o   = ~gb_wr_n;
    assign mreq_o = ~gb_mreq_n;
    assign iorq_o = ~gb_iorq_n;
    assign m1_o   = ~gb_m1_n;
    assign halt_o = ~gb_halt_n;
    assign stop_o = gb_stop;

endmodule
