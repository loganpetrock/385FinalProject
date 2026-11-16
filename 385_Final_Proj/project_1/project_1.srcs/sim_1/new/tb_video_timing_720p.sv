`timescale 1ns / 1ps

module tb_video_timing_720p;

    localparam int H_ACTIVE = 1280;
    localparam int H_FRONT  = 110;
    localparam int H_SYNC   = 40;
    localparam int H_TOTAL  = 1650;
    localparam int V_ACTIVE = 720;
    localparam int V_FRONT  = 5;
    localparam int V_SYNC   = 5;
    localparam int V_TOTAL  = 750;
    localparam int FRAME_CYCLES = H_TOTAL * V_TOTAL;

    logic        pixel_clk_i = 1'b0;
    logic        reset_i;
    logic [10:0] pixel_x_o;
    logic [9:0]  pixel_y_o;
    logic        hsync_o;
    logic        vsync_o;
    logic        active_video_o;
    logic        frame_start_o;

    int active_count;
    int hsync_count;
    int vsync_count;
    int frame_start_count;
    int expected_x;
    int expected_y;

    video_timing_720p dut (
        .pixel_clk_i   (pixel_clk_i),
        .reset_i       (reset_i),
        .pixel_x_o     (pixel_x_o),
        .pixel_y_o     (pixel_y_o),
        .hsync_o       (hsync_o),
        .vsync_o       (vsync_o),
        .active_video_o(active_video_o),
        .frame_start_o (frame_start_o)
    );

    // The behavioral test uses a convenient 100 MHz clock. Counter geometry
    // is independent of frequency; hardware must supply 74.25 MHz for 720p60.
    always #5 pixel_clk_i = ~pixel_clk_i;

    initial begin
        reset_i = 1'b1;
        active_count = 0;
        hsync_count = 0;
        vsync_count = 0;
        frame_start_count = 0;

        repeat (2) @(posedge pixel_clk_i);
        @(negedge pixel_clk_i);
        reset_i = 1'b0;
        #1;

        for (int cycle = 0; cycle < FRAME_CYCLES; cycle++) begin
            expected_x = cycle % H_TOTAL;
            expected_y = cycle / H_TOTAL;

            assert (pixel_x_o === expected_x[10:0])
                else $fatal(1, "X counter mismatch at cycle %0d: got %0d expected %0d",
                            cycle, pixel_x_o, expected_x);
            assert (pixel_y_o === expected_y[9:0])
                else $fatal(1, "Y counter mismatch at cycle %0d: got %0d expected %0d",
                            cycle, pixel_y_o, expected_y);

            assert (active_video_o ===
                    ((expected_x < H_ACTIVE) && (expected_y < V_ACTIVE)))
                else $fatal(1, "active_video mismatch at (%0d,%0d)",
                            expected_x, expected_y);
            assert (hsync_o ===
                    ((expected_x >= H_ACTIVE + H_FRONT) &&
                     (expected_x < H_ACTIVE + H_FRONT + H_SYNC)))
                else $fatal(1, "hsync mismatch at (%0d,%0d)",
                            expected_x, expected_y);
            assert (vsync_o ===
                    ((expected_y >= V_ACTIVE + V_FRONT) &&
                     (expected_y < V_ACTIVE + V_FRONT + V_SYNC)))
                else $fatal(1, "vsync mismatch at (%0d,%0d)",
                            expected_x, expected_y);
            assert (frame_start_o === ((expected_x == 0) && (expected_y == 0)))
                else $fatal(1, "frame_start mismatch at (%0d,%0d)",
                            expected_x, expected_y);

            if (active_video_o) active_count++;
            if (hsync_o) hsync_count++;
            if (vsync_o) vsync_count++;
            if (frame_start_o) frame_start_count++;

            if (cycle != FRAME_CYCLES - 1)
                @(negedge pixel_clk_i);
        end

        assert (active_count == H_ACTIVE * V_ACTIVE)
            else $fatal(1, "active pixel count was %0d, expected %0d",
                        active_count, H_ACTIVE * V_ACTIVE);
        assert (hsync_count == H_SYNC * V_TOTAL)
            else $fatal(1, "hsync count was %0d, expected %0d",
                        hsync_count, H_SYNC * V_TOTAL);
        assert (vsync_count == V_SYNC * H_TOTAL)
            else $fatal(1, "vsync count was %0d, expected %0d",
                        vsync_count, V_SYNC * H_TOTAL);
        assert (frame_start_count == 1)
            else $fatal(1, "frame_start occurred %0d times", frame_start_count);

        // Verify the next cycle wraps to the first pixel of the next frame.
        @(negedge pixel_clk_i);
        assert ((pixel_x_o == 0) && (pixel_y_o == 0) && frame_start_o)
            else $fatal(1, "frame did not wrap to (0,0)");

        $display("PASS: verified one 1650x750 frame with a 1280x720 active region");
        $finish;
    end

endmodule
