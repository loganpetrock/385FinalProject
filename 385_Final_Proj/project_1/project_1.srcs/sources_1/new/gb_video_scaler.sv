`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 11/30/2026 02:53:47 PM
// Design Name: 
// Module Name: gb_video_scaler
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

//hdmi coordinate location (x,y) --> gameboy coordinate location (x2,y2) --> address in framebuffer
//framebuffer RGB555 --> HDMI RGB444

module gb_video_scaler (
    input  logic        pixel_clk_i,
    input  logic        reset_i,

    input  logic [10:0] pixel_x_i,
    input  logic [9:0]  pixel_y_i,
    input  logic        hsync_i,
    input  logic        vsync_i,
    input  logic        active_video_i,

    output logic [14:0] video_addr_o,
    input  logic [14:0] video_color_i,

    output logic        hsync_o,
    output logic        vsync_o,
    output logic        active_video_o,
    output logic [3:0]  red_o,
    output logic [3:0]  green_o,
    output logic [3:0]  blue_o
);

    localparam int SCREEN_LEFT = 240;
    localparam int SCREEN_RIGHT = 1040;
    localparam int SCALE = 5;
    localparam int GB_WIDTH = 160;

    logic inside_gameboy;
    logic inside_gameboy_d;

    always_comb begin
        inside_gameboy =
            active_video_i &&
            pixel_x_i >= SCREEN_LEFT &&
            pixel_x_i < SCREEN_RIGHT &&
            pixel_y_i < 720;

        if (inside_gameboy) begin
            video_addr_o =
                (pixel_y_i / SCALE) * GB_WIDTH +
                ((pixel_x_i - SCREEN_LEFT) / SCALE);
        end else begin
            video_addr_o = 15'd0;
        end
    end

    // gb_framebuffer has one pixel clock read delay 
    // delay video control signals so still 
    // in sync with video_color_i
    always_ff @(posedge pixel_clk_i) begin
        if (reset_i) begin
            inside_gameboy_d <= 1'b0;
            hsync_o           <= 1'b0;
            vsync_o           <= 1'b0;
            active_video_o    <= 1'b0;
        end else begin
            inside_gameboy_d <= inside_gameboy;
            hsync_o           <= hsync_i;
            vsync_o           <= vsync_i;
            active_video_o    <= active_video_i;
        end
    end

    always_comb begin
        red_o   = 4'h0;
        green_o = 4'h0;
        blue_o  = 4'h0;

        if (active_video_o && inside_gameboy_d) begin
            red_o   = video_color_i[14:11];
            green_o = video_color_i[9:6];
            blue_o  = video_color_i[4:1];
        end
    end

endmodule
