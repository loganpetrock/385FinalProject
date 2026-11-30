`timescale 1ns / 1ps

// Hardware checkpoint that fills the 160x144 Game Boy framebuffer with a
// deterministic RGB555 test pattern and displays it at 5x scale in 720p.
// The temporary writer will be replaced by gb_ppu once the video path has
// been verified on the FPGA.
module gb_ppu_hdmi_top (
    input  logic       Clk,
    input  logic       reset_rtl_0,

    output logic       hdmi_tmds_clk_n,
    output logic       hdmi_tmds_clk_p,
    output logic [2:0] hdmi_tmds_data_n,
    output logic [2:0] hdmi_tmds_data_p
);

    localparam logic [14:0] LAST_FRAMEBUFFER_ADDR = 15'd23039;

    logic pixel_clk;
    logic pixel_clk_x5;
    logic clocks_locked;
    logic video_reset;

    logic [10:0] pixel_x;
    logic [9:0]  pixel_y;
    logic        timing_hsync;
    logic        timing_vsync;
    logic        timing_active_video;
    logic        frame_start;

    logic        scaled_hsync;
    logic        scaled_vsync;
    logic        scaled_active_video;
    logic [3:0]  red;
    logic [3:0]  green;
    logic [3:0]  blue;

    logic [14:0] video_addr;
    logic [14:0] video_color;

    logic [14:0] init_addr;
    logic [14:0] init_color;
    logic        init_done;
    logic        init_we;

    assign video_reset = reset_rtl_0 || !clocks_locked;

    // one framebuffer pixel per 100 MHz cycle
    // WE signal is combinational so address zero (1x1-1) written on first rising
    // edge after reset and address 23039 (160x144-1) written on final edge
    assign init_we = !reset_rtl_0 && !init_done;

    // RGB555 gradient gives each channel variation
    // and makes scaling or addressing problems easier to debug
    assign init_color = {
        init_addr[4:0],
        init_addr[9:5],
        init_addr[14:10]
    };

    always_ff @(posedge Clk)
    begin
        if (reset_rtl_0)
        begin
            init_addr <= 15'd0;
            init_done <= 1'b0;
        end
        else if (!init_done)
        begin
            if (init_addr == LAST_FRAMEBUFFER_ADDR)
            begin
                init_done <= 1'b1;
            end
            else
            begin
                init_addr <= init_addr + 15'd1;
            end
        end
    end

    // module instantiations for new top level with (160x5=800) x (144x5=720) resolution

    clk_wiz_0 clock_generator (
        .clk_out1 (pixel_clk), //pixel clk
        .clk_out2 (pixel_clk_x5), //5x pixel serialization clk
        .reset    (reset_rtl_0), //reset
        .locked   (clocks_locked),
        .clk_in1  (Clk) //clk
    );

    video_timing_720p timing (
        .pixel_clk_i    (pixel_clk), //pixel clk
        .reset_i        (video_reset), //reset
        .pixel_x_o      (pixel_x), //x coord
        .pixel_y_o      (pixel_y), //y coord
        .hsync_o        (timing_hsync), //new row
        .vsync_o        (timing_vsync), //new frame
        .active_video_o (timing_active_video), //vde?
        .frame_start_o  (frame_start) //start location for each frame
    );

    gb_framebuffer framebuffer (
        .ppu_clk_i      (Clk), //clk
        .ppu_we_i       (init_we), //write enable
        .ppu_addr_i     (init_addr), //x,y coord pixel address
        .ppu_color_i    (init_color), //rgb444 color from rgb555 input
        .video_clk_i    (pixel_clk), //pixel clk
        .video_addr_i   (video_addr), //video output coord address
        .video_color_o  (video_color) //video output color
    );

    gb_video_scaler scaler (
        .pixel_clk_i     (pixel_clk), //pixel clk
        .reset_i         (video_reset), //reset
        .pixel_x_i       (pixel_x), //x
        .pixel_y_i       (pixel_y), //y
        .hsync_i         (timing_hsync), //new row
        .vsync_i         (timing_vsync), //new frame
        .active_video_i  (timing_active_video), //vde
        .video_addr_o    (video_addr), //output addr
        .video_color_i   (video_color), //output color
        .hsync_o         (scaled_hsync), //scaled new row
        .vsync_o         (scaled_vsync), //scaled new frame
        .active_video_o  (scaled_active_video), //scaled vde
        .red_o           (red), //4-bit red
        .green_o         (green), //4-bit green
        .blue_o          (blue) //4-bit blue
    );

    hdmi_tx_0 hdmi_transmitter (
        .pix_clk         (pixel_clk), //pixe lclk
        .pix_clkx5       (pixel_clk_x5), //5x serialization pixel clk
        .pix_clk_locked  (clocks_locked),
        .rst             (video_reset), //reset
        .red             (red), //4-bit red
        .green           (green), //4-bit green
        .blue            (blue), //4-bit blue
        .hsync           (scaled_hsync), //scaled new row
        .vsync           (scaled_vsync), //scaled new frame
        .vde             (scaled_active_video), //scaled vde
        .aux0_din        (4'b0000),
        .aux1_din        (4'b0000),
        .aux2_din        (4'b0000),
        .ade             (1'b0),
        .TMDS_CLK_P      (hdmi_tmds_clk_p), //tmds signals
        .TMDS_CLK_N      (hdmi_tmds_clk_n),
        .TMDS_DATA_P     (hdmi_tmds_data_p),
        .TMDS_DATA_N     (hdmi_tmds_data_n)
    );

endmodule
