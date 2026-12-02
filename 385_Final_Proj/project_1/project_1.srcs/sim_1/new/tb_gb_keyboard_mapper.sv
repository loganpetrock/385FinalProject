`timescale 1ns / 1ps

module tb_gb_keyboard_mapper;
    logic [31:0] keycode0_i;
    logic [31:0] keycode1_i;
    logic [7:0]  buttons_pressed_low_o;
    integer      checks = 0;

    gb_keyboard_mapper dut (.*);

    task automatic expect_buttons(
        input logic [31:0] report0,
        input logic [31:0] report1,
        input logic [7:0] expected,
        input string      label
    );
        keycode0_i = report0;
        keycode1_i = report1;
        #1;
        checks++;
        if (buttons_pressed_low_o !== expected)
            $fatal(1, "%s: expected %02h, got %02h", label,
                   expected, buttons_pressed_low_o);
    endtask

    initial begin
        expect_buttons(32'h0000_0000, 32'h0000_0000, 8'hFF, "no keys");

        expect_buttons(32'h0000_001A, 32'h0000_0000, 8'hFB, "W is Up");
        expect_buttons(32'h0000_0052, 32'h0000_0000, 8'hFB, "Up arrow is Up");
        expect_buttons(32'h0000_0004, 32'h0000_0000, 8'hFD, "A is Left");
        expect_buttons(32'h0000_0050, 32'h0000_0000, 8'hFD, "Left arrow is Left");
        expect_buttons(32'h0000_0007, 32'h0000_0000, 8'hFE, "D is Right");
        expect_buttons(32'h0000_004F, 32'h0000_0000, 8'hFE, "Right arrow is Right");
        expect_buttons(32'h0000_0016, 32'h0000_0000, 8'hF7, "S is Down");
        expect_buttons(32'h0000_0051, 32'h0000_0000, 8'hF7, "Down arrow is Down");

        expect_buttons(32'h0000_0006, 32'h0000_0000, 8'hEF, "C is Game Boy A");
        expect_buttons(32'h0000_0019, 32'h0000_0000, 8'hDF, "V is Game Boy B");
        expect_buttons(32'h0000_0028, 32'h0000_0000, 8'h7F, "Enter is Start");
        expect_buttons(32'h0000_0000, 32'h0020_0000, 8'hBF, "right Shift is Select");

        // Keypad Enter and left Shift deliberately do not activate these buttons.
        expect_buttons(32'h0000_0058, 32'h0000_0000, 8'hFF, "keypad Enter ignored");
        expect_buttons(32'h0000_0000, 32'h0002_0000, 8'hFF, "left Shift ignored");

        // Keycodes in report slots four and five must be decoded too.
        expect_buttons(32'h0000_0000, 32'h0000_1A06, 8'hEB,
                       "slots four and five");

        // W + D + C + V + Enter + right Shift.
        expect_buttons(32'h2806_071A, 32'h0020_0019, 8'h0A,
                       "six-key chord plus modifier");
        expect_buttons(32'h0000_0065, 32'h0000_0000, 8'hFF, "unknown key ignored");

        $display("PASS: all %0d keyboard-to-Game-Boy mapping checks succeeded", checks);
        $finish;
    end
endmodule
