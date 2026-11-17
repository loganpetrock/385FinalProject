`timescale 1ns / 1ps

module tb_video_top;
    logic       pixel_clk_i = 1'b0;
    logic       reset_i;
    logic       hsync_o;
    logic       vsync_o;
    logic       active_video_o;
    logic       frame_start_o;
    logic [3:0] red_o;
    logic [3:0] green_o;
    logic [3:0] blue_o;

    video_top dut (.*);

    always #5 pixel_clk_i = ~pixel_clk_i;

    task automatic expect_rgb(input logic [11:0] expected, input string label);
        #1;
        assert ({red_o, green_o, blue_o} === expected)
            else $fatal(1, "%s: got %03h expected %03h",
                        label, {red_o, green_o, blue_o}, expected);
    endtask

    initial begin
        reset_i = 1'b1;
        repeat (2) @(posedge pixel_clk_i);
        @(negedge pixel_clk_i);
        reset_i = 1'b0;
        expect_rgb(12'hFFF, "first active pixel");
        assert (frame_start_o && active_video_o)
            else $fatal(1, "video did not start at an active frame boundary");

        // Advance from x=0 to x=160, the first yellow pixel.
        repeat (160) @(posedge pixel_clk_i);
        @(negedge pixel_clk_i);
        expect_rgb(12'hFF0, "first yellow pixel");

        // Advance to x=1280, the first horizontal blanking pixel.
        repeat (1120) @(posedge pixel_clk_i);
        @(negedge pixel_clk_i);
        expect_rgb(12'h000, "horizontal blanking");
        assert (!active_video_o)
            else $fatal(1, "active_video stayed high in horizontal blanking");

        $display("PASS: video_top timing/pattern integration passed");
        $finish;
    end
endmodule
