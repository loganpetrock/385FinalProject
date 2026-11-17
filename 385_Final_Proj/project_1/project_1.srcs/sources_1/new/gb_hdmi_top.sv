`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 11/16/2026 02:25:48 PM
// Design Name: 
// Module Name: gb_hdmi_top
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


module gb_hdmi_top (
    input  logic       Clk,
    input  logic       reset_rtl_0,

    output logic       hdmi_tmds_clk_n,
    output logic       hdmi_tmds_clk_p,
    output logic [2:0] hdmi_tmds_data_n,
    output logic [2:0] hdmi_tmds_data_p
);

    logic pixel_clk; //standard pixel clk
    logic pixel_clk_x5; //hdmi 5x serialization clk
    logic clocks_locked;
    logic video_reset;

    logic hsync; //horizontal sync
    logic vsync; //vertical sync
    logic active_video; //video on?
    logic frame_start;

    logic [3:0] red; //4-bit red
    logic [3:0] green; //4-bit green
    logic [3:0] blue; //4-bit blue

    // Hstay in reset until both clocks are stabilized
    assign video_reset = reset_rtl_0 || !clocks_locked;

    clk_wiz_0 clock_generator (
        .clk_out1(pixel_clk), //clks
        .clk_out2(pixel_clk_x5), //5x hdmi serialization clk
        .reset(reset_rtl_0), //reset
        .locked(clocks_locked),
        .clk_in1(Clk) //clks
    );

    video_top video_source ( //instantiate video_top module
        .pixel_clk_i(pixel_clk), //clk
        .reset_i(video_reset), //reset
        .hsync_o(hsync), //location statuses
        .vsync_o(vsync),
        .active_video_o(active_video), //is video active?
        .frame_start_o(frame_start),
        .red_o(red), //output colors
        .green_o(green),
        .blue_o(blue)
    );

    hdmi_tx_0 hdmi_transmitter ( //instantiate hdmi_tx_0 module (reusing lab 6 IP)
        .pix_clk(pixel_clk), //clks
        .pix_clkx5(pixel_clk_x5), //5x hdmi serialization clk
        .pix_clk_locked(clocks_locked),
        .rst(video_reset), //reset
        .red(red), //colors
        .green(green),
        .blue(blue),
        .hsync(hsync), //location statuses
        .vsync(vsync),
        .vde(active_video),
        .aux0_din(4'b0000), //data-in hardwired 0
        .aux1_din(4'b0000),
        .aux2_din(4'b0000),
        .ade(1'b0),
        .TMDS_CLK_P(hdmi_tmds_clk_p), //TMDS
        .TMDS_CLK_N(hdmi_tmds_clk_n),
        .TMDS_DATA_P(hdmi_tmds_data_p),
        .TMDS_DATA_N(hdmi_tmds_data_n)
    );

endmodule
