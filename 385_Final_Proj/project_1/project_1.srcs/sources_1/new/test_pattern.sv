`timescale 1ns / 1ps

// Eight vertical color bars for validating the timing and HDMI output path.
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
            // 1280 active pixels / 8 bars = 160 pixels per bar.
            if (pixel_x_i < 11'd160) begin
                red_o = 4'hF; green_o = 4'hF; blue_o = 4'hF; // white
            end else if (pixel_x_i < 11'd320) begin
                red_o = 4'hF; green_o = 4'hF; blue_o = 4'h0; // yellow
            end else if (pixel_x_i < 11'd480) begin
                red_o = 4'h0; green_o = 4'hF; blue_o = 4'hF; // cyan
            end else if (pixel_x_i < 11'd640) begin
                red_o = 4'h0; green_o = 4'hF; blue_o = 4'h0; // green
            end else if (pixel_x_i < 11'd800) begin
                red_o = 4'hF; green_o = 4'h0; blue_o = 4'hF; // magenta
            end else if (pixel_x_i < 11'd960) begin
                red_o = 4'hF; green_o = 4'h0; blue_o = 4'h0; // red
            end else if (pixel_x_i < 11'd1120) begin
                red_o = 4'h0; green_o = 4'h0; blue_o = 4'hF; // blue
            end
            // The final bar remains black through the defaults above.
        end
    end

    // pixel_y_i is intentionally part of the interface for future patterns.
    logic unused_pixel_y;
    assign unused_pixel_y = ^pixel_y_i;

endmodule
