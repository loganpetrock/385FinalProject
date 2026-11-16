`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 11/15/2026 07:34:59 PM
// Design Name: 
// Module Name: Latency_Controller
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


module Latency_Controller(
    input logic clk_i,
    input logic [15:0] addr_o,
    input  logic rst_n, //active low signal
    input logic DDR3_check, //Ready Signal from External DDR3
    output logic wait_n //active low signal
);
    always_ff @(posedge clk_i)
    begin
        if(rst_n == 1'b0)
            wait_n <= 1'b1; //active low
        else if(addr_o >= 16'h0000 && addr_o <= 16'h7FFF && DDR3_check == 1'b0)
        begin
            wait_n <= 1'b0;
        end
        else if(wait_n == 1'b0 && DDR3_check == 1'b1)
            wait_n <= 1'b1;
        else
            wait_n <= 1'b1;
    end 
endmodule
