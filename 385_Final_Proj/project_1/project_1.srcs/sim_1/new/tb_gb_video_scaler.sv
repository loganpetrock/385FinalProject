`timescale 1ns / 1ps

module tb_gb_video_scaler;

    logic        pixel_clk_i = 1'b0;
    logic        reset_i = 1'b1;

    logic [10:0] pixel_x_i;
    logic [9:0]  pixel_y_i;
    logic        hsync_i;
    logic        vsync_i;
    logic        active_video_i;
    logic        frame_start;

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

    // Counter-based scaling depends on coordinates arriving in raster order,
    // so exercise it with the real 720p timing generator rather than jumping
    // directly between unrelated x/y positions.
    video_timing_720p timing (
        .pixel_clk_i    (pixel_clk_i),
        .reset_i        (reset_i),
        .pixel_x_o      (pixel_x_i),
        .pixel_y_o      (pixel_y_i),
        .hsync_o        (hsync_i),
        .vsync_o        (vsync_i),
        .active_video_o (active_video_i),
        .frame_start_o  (frame_start)
    );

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

    // Keep the real one-cycle framebuffer read latency in the regression.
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

    // Check the address before the active edge, then check RGB and delayed
    // controls after the framebuffer has completed its synchronous read.
    task automatic check_pixel(
        input logic [10:0] x,
        input logic [9:0]  y,
        input logic [14:0] expected_address,
        input logic [11:0] expected_rgb,
        input logic        expected_active,
        input string       test_name
    );
        while (!(pixel_x_i == x && pixel_y_i == y))
            @(negedge pixel_clk_i);

        #1;
        assert (video_addr_o === expected_address)
            else $fatal(
                1,
                "%s address failed at (%0d,%0d): expected %0d, received %0d",
                test_name, x, y, expected_address, video_addr_o
            );

        @(posedge pixel_clk_i);
        #1;

        assert ({red_o, green_o, blue_o} === expected_rgb)
            else $fatal(
                1,
                "%s color failed at (%0d,%0d): expected %03h, received %03h",
                test_name, x, y, expected_rgb, {red_o, green_o, blue_o}
            );

        assert (active_video_o === expected_active)
            else $fatal(
                1,
                "%s active-video alignment failed at (%0d,%0d)",
                test_name, x, y
            );

        tests_run++;
    endtask

    initial begin
        ppu_we_i    = 1'b0;
        ppu_addr_i  = '0;
        ppu_color_i = '0;

        // Preload representative locations while timing and scaler state are
        // held in reset.
        write_framebuffer_pixel(15'd0,     15'b11111_00000_00000);
        write_framebuffer_pixel(15'd1,     15'b00000_11111_00000);
        write_framebuffer_pixel(15'd160,   15'b00000_00000_11111);
        write_framebuffer_pixel(15'd23039, 15'b11111_11111_11111);

        @(negedge pixel_clk_i);
        reset_i = 1'b0;

        check_pixel(11'd239, 10'd0, 15'd0, 12'h000, 1'b1,
                    "left border");
        check_pixel(11'd240, 10'd0, 15'd0, 12'hF00, 1'b1,
                    "first pixel first copy");
        check_pixel(11'd244, 10'd0, 15'd0, 12'hF00, 1'b1,
                    "first pixel fifth copy");
        check_pixel(11'd245, 10'd0, 15'd1, 12'h0F0, 1'b1,
                    "second source pixel");
        check_pixel(11'd240, 10'd4, 15'd0, 12'hF00, 1'b1,
                    "first source row fifth copy");
        check_pixel(11'd240, 10'd5, 15'd160, 12'h00F, 1'b1,
                    "second source row");
        check_pixel(11'd1039, 10'd719, 15'd23039, 12'hFFF, 1'b1,
                    "bottom-right pixel");
        check_pixel(11'd1040, 10'd719, 15'd0, 12'h000, 1'b1,
                    "right border");
        check_pixel(11'd240, 10'd720, 15'd0, 12'h000, 1'b0,
                    "inactive video");

        $display(
            "PASS: all %0d sequential Game Boy scaler checks succeeded",
            tests_run
        );
        $finish;
    end

    initial begin
        // One 720p frame is 1,237,500 clocks. Allow enough time to reach the
        // first vertical-blanking line, with margin for setup and preloading.
        #15000000;
        $fatal(1, "Timeout waiting for sequential scaler checks to finish");
    end

endmodule
