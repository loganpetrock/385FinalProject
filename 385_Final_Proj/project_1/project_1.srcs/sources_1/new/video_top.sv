`timescale 1ns / 1ps

// Video-pattern subsystem. Its RGB and timing outputs are intended to feed the
// course HDMI transmitter once that IP and the 74.25 MHz clock are integrated.
module video_top (
    input  logic       pixel_clk_i,
    input  logic       reset_i,
    output logic       hsync_o,
    output logic       vsync_o,
    output logic       active_video_o,
    output logic       frame_start_o,
    output logic [3:0] red_o,
    output logic [3:0] green_o,
    output logic [3:0] blue_o
);

    logic [10:0] pixel_x;
    logic [9:0]  pixel_y;

    video_timing_720p timing_inst (
        .pixel_clk_i   (pixel_clk_i),
        .reset_i       (reset_i),
        .pixel_x_o     (pixel_x),
        .pixel_y_o     (pixel_y),
        .hsync_o       (hsync_o),
        .vsync_o       (vsync_o),
        .active_video_o(active_video_o),
        .frame_start_o (frame_start_o)
    );

    test_pattern pattern_inst ( //test pattern 8 RGB colors 1280x720p
        .pixel_x_i     (pixel_x),
        .pixel_y_i     (pixel_y),
        .active_video_i(active_video_o),
        .red_o         (red_o),
        .green_o       (green_o),
        .blue_o        (blue_o)
    );

endmodule
