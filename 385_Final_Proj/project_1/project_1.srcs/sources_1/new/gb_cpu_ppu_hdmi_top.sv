`timescale 1ns / 1ps

// cpu uses port b of VRAM and gb_ppu reads port a and writes RGB555 pixels into 160x144 framebuffer
// video path reads framebuffer with 74.25 MHz clock, does 1-->5 integer scaling on each pixel
// and delivers 800x720 image to HDMI (so it can later be displayed on the monitor)
//
// ppu rerenders continuously; allowing cpu VRAM updates to instantaneously become
// visible without a fixed delay or a completion signal

module gb_cpu_ppu_hdmi_top (
    input  logic       Clk,
    input  logic       reset_rtl_0,

    output logic       hdmi_tmds_clk_n,
    output logic       hdmi_tmds_clk_p,
    output logic [2:0] hdmi_tmds_data_n,
    output logic [2:0] hdmi_tmds_data_p
);

    logic pixel_clk;
    logic pixel_clk_x5;
    logic clocks_locked;
    logic video_reset;

    // deassert active-low cpu//ppu reset synchronously in the 100 MHz
    // system clock domain after video clock generator is locked
    logic [1:0] system_reset_sync;
    logic       system_rst_n;

    logic        ppu_start;
    logic        ppu_render_started;
    logic        ppu_pixel_we;
    logic [14:0] ppu_pixel_addr;
    logic [14:0] ppu_pixel_color;
    logic        ppu_row_done;
    logic        ppu_frame_done;

    logic [10:0] pixel_x;
    logic [9:0]  pixel_y;
    logic        timing_hsync;
    logic        timing_vsync;
    logic        timing_active_video;
    logic        frame_start;

    logic [14:0] video_addr;
    logic [14:0] video_color;

    logic        scaled_hsync;
    logic        scaled_vsync;
    logic        scaled_active_video;
    logic [3:0]  red;
    logic [3:0]  green;
    logic [3:0]  blue;

    assign video_reset = reset_rtl_0 || !clocks_locked;
    assign system_rst_n = system_reset_sync[1];

    always_ff @(posedge Clk) begin
        if (reset_rtl_0 || !clocks_locked)
            system_reset_sync <= 2'b00;
        else
            system_reset_sync <= {system_reset_sync[0], 1'b1};
    end

    // produces start pulse after reset and again after each completed frame
    // gb_ppu ignores start_i while it is busy
    always_ff @(posedge Clk) begin
        if (!system_rst_n) begin
            ppu_start          <= 1'b0;
            ppu_render_started <= 1'b0;
        end else begin
            ppu_start <= 1'b0;

            if (!ppu_render_started || ppu_frame_done) begin
                ppu_start          <= 1'b1;
                ppu_render_started <= 1'b1;
            end
        end
    end

    clk_wiz_0 clock_generator (
        .clk_out1 (pixel_clk),
        .clk_out2 (pixel_clk_x5),
        .reset    (reset_rtl_0),
        .locked   (clocks_locked),
        .clk_in1  (Clk)
    );

    gb_cpu_ppu_top gameboy_core ( //instantiates cpu core
        .cpu_clk_i             (Clk),
        .ppu_clk_i             (Clk),
        .rst_n_i               (system_rst_n),
        .ppu_start_i           (ppu_start),
        .buttons_pressed_low_i (8'hFF),
        .pixel_we_o            (ppu_pixel_we),
        .pixel_addr_o          (ppu_pixel_addr),
        .pixel_color_o         (ppu_pixel_color),
        .row_done_o            (ppu_row_done),
        .frame_done_o          (ppu_frame_done)
    );

    gb_framebuffer framebuffer (
        .ppu_clk_i     (Clk),
        .ppu_we_i      (ppu_pixel_we),
        .ppu_addr_i    (ppu_pixel_addr),
        .ppu_color_i   (ppu_pixel_color),
        .video_clk_i   (pixel_clk),
        .video_addr_i  (video_addr),
        .video_color_o (video_color)
    );

    video_timing_720p timing (
        .pixel_clk_i    (pixel_clk),
        .reset_i        (video_reset),
        .pixel_x_o      (pixel_x),
        .pixel_y_o      (pixel_y),
        .hsync_o        (timing_hsync),
        .vsync_o        (timing_vsync),
        .active_video_o (timing_active_video),
        .frame_start_o  (frame_start)
    );

    gb_video_scaler scaler (
        .pixel_clk_i     (pixel_clk),
        .reset_i         (video_reset),
        .pixel_x_i       (pixel_x),
        .pixel_y_i       (pixel_y),
        .hsync_i         (timing_hsync),
        .vsync_i         (timing_vsync),
        .active_video_i  (timing_active_video),
        .video_addr_o    (video_addr),
        .video_color_i   (video_color),
        .hsync_o         (scaled_hsync),
        .vsync_o         (scaled_vsync),
        .active_video_o  (scaled_active_video),
        .red_o           (red),
        .green_o         (green),
        .blue_o          (blue)
    );

    hdmi_tx_0 hdmi_transmitter (
        .pix_clk        (pixel_clk),
        .pix_clkx5      (pixel_clk_x5),
        .pix_clk_locked (clocks_locked),
        .rst            (video_reset),
        .red            (red),
        .green          (green),
        .blue           (blue),
        .hsync          (scaled_hsync),
        .vsync          (scaled_vsync),
        .vde            (scaled_active_video),
        .aux0_din       (4'b0000),
        .aux1_din       (4'b0000),
        .aux2_din       (4'b0000),
        .ade            (1'b0),
        .TMDS_CLK_P     (hdmi_tmds_clk_p),
        .TMDS_CLK_N     (hdmi_tmds_clk_n),
        .TMDS_DATA_P    (hdmi_tmds_data_p),
        .TMDS_DATA_N    (hdmi_tmds_data_n)
    );

endmodule
