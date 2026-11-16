`timescale 1ns / 1ps

// 8 vertical color bars for verifying timing and HDMI output
module test_pattern (
    input  logic [10:0] pixel_x_i,
    input  logic [9:0]  pixel_y_i,
    input  logic        active_video_i,
    output logic [3:0]  red_o,
    output logic [3:0]  green_o,
    output logic [3:0]  blue_o
);

    always_comb begin
        red_o   = 4'h0;
        green_o = 4'h0;
        blue_o  = 4'h0;

        if (active_video_i) begin
            // 1280 pixels, 8 color bars --> 160 pixels/bar
            if (pixel_x_i < 11'd160) begin
                red_o = 4'hF; green_o = 4'hF; blue_o = 4'hF; // white bar (leftmost)
            end else if (pixel_x_i < 11'd320) begin
                red_o = 4'hF; green_o = 4'hF; blue_o = 4'h0; // yellow bar
            end else if (pixel_x_i < 11'd480) begin
                red_o = 4'h0; green_o = 4'hF; blue_o = 4'hF; // cyan bar
            end else if (pixel_x_i < 11'd640) begin
                red_o = 4'h0; green_o = 4'hF; blue_o = 4'h0; // green bar
            end else if (pixel_x_i < 11'd800) begin
                red_o = 4'hF; green_o = 4'h0; blue_o = 4'hF; // magenta bar
            end else if (pixel_x_i < 11'd960) begin
                red_o = 4'hF; green_o = 4'h0; blue_o = 4'h0; // red bar
            end else if (pixel_x_i < 11'd1120) begin
                red_o = 4'h0; green_o = 4'h0; blue_o = 4'hF; // blue bar
            end
            //black bar (rightmost)
            // black bar doesn't need to be initialized (since absence of color = black)
        end
    end

    // pixel_y_i is for future pattern creatiion (if necessary for future testing)
    logic unused_pixel_y;
    assign unused_pixel_y = ^pixel_y_i;

endmodule
