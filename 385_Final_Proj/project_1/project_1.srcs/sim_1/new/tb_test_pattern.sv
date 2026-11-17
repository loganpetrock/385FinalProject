`timescale 1ns / 1ps

module tb_test_pattern;
    logic [10:0] pixel_x_i;
    logic [9:0]  pixel_y_i;
    logic        active_video_i;
    logic [3:0]  red_o;
    logic [3:0]  green_o;
    logic [3:0]  blue_o;
    int          tests_run = 0;

    test_pattern dut (.*);

    task automatic check_color(
        input logic [10:0] x,
        input logic        active,
        input logic [11:0] expected,
        input string       label
    );
        pixel_x_i = x;
        pixel_y_i = 10'd100;
        active_video_i = active;
        #1;
        tests_run++;
        assert ({red_o, green_o, blue_o} === expected)
            else $fatal(1, "%s at x=%0d: got %03h expected %03h",
                        label, x, {red_o, green_o, blue_o}, expected);
    endtask

    initial begin
        check_color(11'd0,    1'b1, 12'hFFF, "white");
        check_color(11'd159,  1'b1, 12'hFFF, "white boundary");
        check_color(11'd160,  1'b1, 12'hFF0, "yellow");
        check_color(11'd320,  1'b1, 12'h0FF, "cyan");
        check_color(11'd480,  1'b1, 12'h0F0, "green");
        check_color(11'd640,  1'b1, 12'hF0F, "magenta");
        check_color(11'd800,  1'b1, 12'hF00, "red");
        check_color(11'd960,  1'b1, 12'h00F, "blue");
        check_color(11'd1120, 1'b1, 12'h000, "black");
        check_color(11'd1279, 1'b1, 12'h000, "black boundary");
        check_color(11'd0,    1'b0, 12'h000, "blanking");

        $display("PASS: test_pattern passed %0d checks", tests_run);
        $finish;
    end
endmodule
