`timescale 1ns / 1ps

// Converts the USB boot-keyboard report written by the MicroBlaze firmware
// into the active-low Game Boy button order used by Memory_Wrapper:
// {Start, Select, B, A, Down, Up, Left, Right}.
//
// keycode0_i contains keycodes 0..3, one byte each. keycode1_i contains
// keycodes 4..5 in bits 15:0 and the HID modifier byte in bits 23:16.
module gb_keyboard_mapper (
    input  logic [31:0] keycode0_i,
    input  logic [31:0] keycode1_i,
    output logic [7:0]  buttons_pressed_low_o
);
    localparam logic [7:0] HID_A            = 8'h04;
    localparam logic [7:0] HID_C            = 8'h06;
    localparam logic [7:0] HID_D            = 8'h07;
    localparam logic [7:0] HID_S            = 8'h16;
    localparam logic [7:0] HID_V            = 8'h19;
    localparam logic [7:0] HID_W            = 8'h1A;
    localparam logic [7:0] HID_X            = 8'h1B;
    localparam logic [7:0] HID_SPACE        = 8'h2C;
    localparam logic [7:0] HID_RIGHT_ARROW  = 8'h4F;
    localparam logic [7:0] HID_LEFT_ARROW   = 8'h50;
    localparam logic [7:0] HID_DOWN_ARROW   = 8'h51;
    localparam logic [7:0] HID_UP_ARROW     = 8'h52;
    localparam logic [7:0] HID_ENTER        = 8'h28;

    logic [7:0] modifier;

    function automatic logic key_pressed(input logic [7:0] usage);
        key_pressed =
            keycode0_i[7:0]   == usage ||
            keycode0_i[15:8]  == usage ||
            keycode0_i[23:16] == usage ||
            keycode0_i[31:24] == usage ||
            keycode1_i[7:0]   == usage ||
            keycode1_i[15:8]  == usage;
    endfunction

    always_comb begin
        modifier = keycode1_i[23:16];
        buttons_pressed_low_o = 8'hFF;

        // Action buttons.
        if (key_pressed(HID_ENTER))                              buttons_pressed_low_o[7] = 1'b0;
        if (modifier[5])                                         buttons_pressed_low_o[6] = 1'b0;
        if (key_pressed(HID_V) || key_pressed(HID_X))            buttons_pressed_low_o[5] = 1'b0;
        if (key_pressed(HID_C) || key_pressed(HID_SPACE))        buttons_pressed_low_o[4] = 1'b0;

        // Direction buttons, with WASD and arrow-key aliases.
        if (key_pressed(HID_S) || key_pressed(HID_DOWN_ARROW))
            buttons_pressed_low_o[3] = 1'b0;
        if (key_pressed(HID_W) || key_pressed(HID_UP_ARROW))
            buttons_pressed_low_o[2] = 1'b0;
        if (key_pressed(HID_A) || key_pressed(HID_LEFT_ARROW))
            buttons_pressed_low_o[1] = 1'b0;
        if (key_pressed(HID_D) || key_pressed(HID_RIGHT_ARROW))
            buttons_pressed_low_o[0] = 1'b0;
    end
endmodule
