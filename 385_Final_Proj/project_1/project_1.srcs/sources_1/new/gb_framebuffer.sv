`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 11/14/2026 07:44:31 PM
// Design Name: 
// Module Name: gb_framebuffer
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


module gb_framebuffer(

    //PPU ports for writing 
    input logic         ppu_clk_i, //ppu clock input
    input logic         ppu_we_i, //ppu write enable input
    input logic [14:0]  ppu_addr_i, //ppu address input
    input logic [14:0]  ppu_color_i, //ppu color input
    
    //HDMI/video read port
    input logic         video_clk_i, //video clock input
    input logic [14:0]  video_addr_i, //video address input
    output logic [14:0] video_color_o //video color output
    );
    
    localparam int FRAME_WIDTH = 160; //160 pixels across
    localparam int FRAME_HEIGHT = 144; //144 pixels tall
    localparam int FRAME_PIXELS = FRAME_WIDTH * FRAME_HEIGHT; //total pixels inside each frame
    
    (* ram_style = "block" *) //vivado use BRAM for ts plz!
    logic [14:0] framebuffer [0:FRAME_PIXELS-1];
    
    always_ff @(posedge ppu_clk_i) //on ppu clk
    begin
        if (ppu_we_i && ppu_addr_i < FRAME_PIXELS)
            begin
                framebuffer[ppu_addr_i] <= ppu_color_i;
            end
    end
    
    always_ff @(posedge video_clk_i) //on video clk
    begin
        if (video_addr_i < FRAME_PIXELS) //if video address < amount of pixels (i.e. if the pixel would have a color val associated with it)
            begin
                video_color_o <= framebuffer[video_addr_i]; //set to color @ that pixel from frame buffer if in-bounds
            end
        else
            begin
                video_color_o <= 15'h0000; //set to black if out of bounds
            end
    end
    
endmodule
