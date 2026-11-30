`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 11/30/2026 02:53:31 PM
// Design Name: 
// Module Name: tb_gb_video_scaler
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

module tb_gb_video_scaler;

    logic        pixel_clk_i = 1'b0;
    logic        reset_i = 1'b1;

    logic [10:0] pixel_x_i;
    logic [9:0]  pixel_y_i;
    logic        hsync_i;
    logic        vsync_i;
    logic        active_video_i;

    logic [14:0] video_addr_o;
    logic [14:0] video_color_i;

    logic        ppu_we_i;
    logic [14:0] ppu_addr_i;
    logic [14:0] ppu_color_i;

    logic        hsync_o;
    logic        vsync_o;
    logic        active_video_o;
    logic [3:0]  red_o;
    logic [3:0]  green_o;
    logic [3:0]  blue_o;

    int tests_run = 0;

    gb_video_scaler dut (
        .pixel_clk_i     (pixel_clk_i),
        .reset_i         (reset_i),
        .pixel_x_i       (pixel_x_i),
        .pixel_y_i       (pixel_y_i),
        .hsync_i         (hsync_i),
        .vsync_i         (vsync_i),
        .active_video_i  (active_video_i),
        .video_addr_o    (video_addr_o),
        .video_color_i   (video_color_i),
        .hsync_o         (hsync_o),
        .vsync_o         (vsync_o),
        .active_video_o  (active_video_o),
        .red_o           (red_o),
        .green_o         (green_o),
        .blue_o          (blue_o)
    );

    // Exercise the real framebuffer module rather than a testbench-only
    // memory model. Both ports share a clock in this regression; the final
    // design may write and read on different clocks.
    gb_framebuffer framebuffer (
        .ppu_clk_i     (pixel_clk_i),
        .ppu_we_i      (ppu_we_i),
        .ppu_addr_i    (ppu_addr_i),
        .ppu_color_i   (ppu_color_i),
        .video_clk_i   (pixel_clk_i),
        .video_addr_i  (video_addr_o),
        .video_color_o (video_color_i)
    );

    always #5 pixel_clk_i = ~pixel_clk_i;

    // Drive writes on the falling edge so the framebuffer samples stable
    // address, data, and write-enable signals on the following rising edge.
    task automatic write_framebuffer_pixel(
        input logic [14:0] address,
        input logic [14:0] color
    );
        @(negedge pixel_clk_i);
        ppu_addr_i  = address;
        ppu_color_i = color;
        ppu_we_i    = 1'b1;

        @(posedge pixel_clk_i);
        #1;

        @(negedge pixel_clk_i);
        ppu_we_i = 1'b0;
    endtask

    task automatic check_pixel(
        input logic [10:0] x,
        input logic [9:0]  y,
        input logic        active,
        input logic [14:0] expected_address,
        input logic [11:0] expected_rgb,
        input string       test_name
    );
        @(negedge pixel_clk_i);
        pixel_x_i      = x;
        pixel_y_i      = y;
        active_video_i = active;

        #1;
        assert (video_addr_o === expected_address)
            else $fatal(
                1,
                "%s address failed: expected %0d, received %0d",
                test_name,
                expected_address,
                video_addr_o
            );

        @(posedge pixel_clk_i);
        #1;

        assert ({red_o, green_o, blue_o} === expected_rgb)
            else $fatal(
                1,
                "%s color failed: expected %03h, received %03h",
                test_name,
                expected_rgb,
                {red_o, green_o, blue_o}
            );

        assert (active_video_o === active)
            else $fatal(1, "%s active-video alignment failed", test_name);

        tests_run++;
    endtask

    initial begin
        pixel_x_i      = '0;
        pixel_y_i      = '0;
        hsync_i        = 1'b0;
        vsync_i        = 1'b0;
        active_video_i = 1'b0;
        ppu_we_i        = 1'b0;
        ppu_addr_i      = '0;
        ppu_color_i     = '0;

        repeat (2) @(posedge pixel_clk_i);
        @(negedge pixel_clk_i);
        reset_i = 1'b0;

        // Preload four source pixels through the real framebuffer write port.
        write_framebuffer_pixel(15'd0,     15'b11111_00000_00000);
        write_framebuffer_pixel(15'd1,     15'b00000_11111_00000);
        write_framebuffer_pixel(15'd160,   15'b00000_00000_11111);
        write_framebuffer_pixel(15'd23039, 15'b11111_11111_11111);

        // Left border.
        check_pixel(11'd239, 10'd0, 1'b1, 15'd0, 12'h000,
                    "left border");

        // First Game Boy pixel repeated five times horizontally.
        check_pixel(11'd240, 10'd0, 1'b1, 15'd0, 12'hF00,
                    "first pixel");
        check_pixel(11'd244, 10'd0, 1'b1, 15'd0, 12'hF00,
                    "first pixel fifth copy");

        // Next source pixel.
        check_pixel(11'd245, 10'd0, 1'b1, 15'd1, 12'h0F0,
                    "second pixel");

        // First pixel of Game Boy row 1.
        check_pixel(11'd240, 10'd5, 1'b1, 15'd160, 12'h00F,
                    "second source row");

        // Last displayed Game Boy pixel.
        check_pixel(11'd1039, 10'd719, 1'b1, 15'd23039, 12'hFFF,
                    "bottom-right pixel");

        // Right border.
        check_pixel(11'd1040, 10'd0, 1'b1, 15'd0, 12'h000,
                    "right border");

        // Inactive video must be black.
        check_pixel(11'd240, 10'd0, 1'b0, 15'd0, 12'h000,
                    "inactive video");

        $display(
            "PASS: all %0d Game Boy scaler checks succeeded",
            tests_run
        );
        $finish;
    end

endmodule
