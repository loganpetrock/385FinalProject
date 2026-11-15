`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 11/14/2026 07:51:32 PM
// Design Name: 
// Module Name: tb_gb_framebuffer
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


module tb_gb_framebuffer;

    logic        ppu_clk_i = 0;
    logic        ppu_we_i = 0;
    logic [14:0] ppu_addr_i = 0;
    logic [14:0] ppu_color_i = 0;

    logic        video_clk_i = 0;
    logic [14:0] video_addr_i = 0;
    logic [14:0] video_color_o;

    always #5 ppu_clk_i = ~ppu_clk_i;
    always #7 video_clk_i = ~video_clk_i;

    gb_framebuffer dut (.*);

    task automatic write_pixel(
        input logic [14:0] address,
        input logic [14:0] color
    );
        @(negedge ppu_clk_i);
        ppu_addr_i  = address;
        ppu_color_i = color;
        ppu_we_i    = 1;

        @(negedge ppu_clk_i);
        ppu_we_i = 0;
    endtask

    task automatic check_pixel(
        input logic [14:0] address,
        input logic [14:0] expected
    );
        video_addr_i = address;
        @(posedge video_clk_i);
        #1;

        assert (video_color_o == expected)
            else $fatal(
                1,
                "Address %0d: expected %h, received %h",
                address,
                expected,
                video_color_o
            );
    endtask

    initial begin
        write_pixel(15'd0,     15'b11111_00000_00000);
        write_pixel(15'd159,   15'b00000_11111_00000);
        write_pixel(15'd22880, 15'b00000_00000_11111);
        write_pixel(15'd23039, 15'b11111_11111_11111);

        check_pixel(15'd0,     15'b11111_00000_00000);
        check_pixel(15'd159,   15'b00000_11111_00000);
        check_pixel(15'd22880, 15'b00000_00000_11111);
        check_pixel(15'd23039, 15'b11111_11111_11111);

        $display("Framebuffer test passed");
        $finish;
    end

endmodule
