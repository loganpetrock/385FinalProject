// Combined hardware top: USB keyboard -> Game Boy JOYP -> CPU/PPU -> HDMI.

module gb_usb_top (
    input  logic       Clk, //clk
    input  logic       reset_rtl_0, //reset

    output logic       hdmi_tmds_clk_n, //tmds signals
    output logic       hdmi_tmds_clk_p,
    output logic [2:0] hdmi_tmds_data_n,
    output logic [2:0] hdmi_tmds_data_p,

    input  logic [0:0] gpio_usb_int_tri_i, //tri in
    output logic       gpio_usb_rst_tri_o, //tri out
    input  logic       usb_spi_miso, //spi control signals
    output logic       usb_spi_mosi,
    output logic       usb_spi_sclk,
    output logic       usb_spi_ss,

    input  logic       uart_rtl_0_rxd,
    output logic       uart_rtl_0_txd,

    output logic [7:0] hex_segA, //hex segments
    output logic [3:0] hex_gridA,
    output logic [7:0] hex_segB,
    output logic [3:0] hex_gridB
);

    logic [31:0] keycode0_gpio;
    logic [31:0] keycode1_gpio;
    logic [7:0]  buttons_pressed_low;

    logic pixel_clk;
    logic pixel_clk_x5;
    logic clocks_locked;
    logic video_reset;
    logic [1:0] system_reset_sync;
    logic system_rst_n;

    logic ppu_start;
    logic ppu_render_started;
    logic ppu_pixel_we;
    logic [14:0] ppu_pixel_addr;
    logic [14:0] ppu_pixel_color;
    logic ppu_row_done;
    logic ppu_frame_done;

    logic [10:0] pixel_x;
    logic [9:0] pixel_y;
    logic timing_hsync;
    logic timing_vsync;
    logic timing_active_video;
    logic frame_start;
    logic [14:0] video_addr;
    logic [14:0] video_color;
    logic scaled_hsync;
    logic scaled_vsync;
    logic scaled_active_video;
    logic [3:0] red;
    logic [3:0] green;
    logic [3:0] blue;

    assign video_reset = reset_rtl_0 || !clocks_locked;
    assign system_rst_n = system_reset_sync[1];

    always_ff @(posedge Clk) begin
        if (reset_rtl_0 || !clocks_locked)
            system_reset_sync <= 2'b00;
        else
            system_reset_sync <= {system_reset_sync[0], 1'b1};
    end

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

    usb_input_core usb_system (
        .Clk                (Clk),
        .reset_rtl_0        (reset_rtl_0),
        .gpio_usb_int_tri_i (gpio_usb_int_tri_i),
        .gpio_usb_rst_tri_o (gpio_usb_rst_tri_o),
        .usb_spi_miso       (usb_spi_miso),
        .usb_spi_mosi       (usb_spi_mosi),
        .usb_spi_sclk       (usb_spi_sclk),
        .usb_spi_ss         (usb_spi_ss),
        .uart_rtl_0_rxd     (uart_rtl_0_rxd),
        .uart_rtl_0_txd     (uart_rtl_0_txd),
        .hex_segA           (hex_segA),
        .hex_gridA          (hex_gridA),
        .hex_segB           (hex_segB),
        .hex_gridB          (hex_gridB),
        .keycode0_gpio_o    (keycode0_gpio),
        .keycode1_gpio_o    (keycode1_gpio)
    );

    gb_keyboard_mapper keyboard_mapper (
        .keycode0_i           (keycode0_gpio),
        .keycode1_i           (keycode1_gpio),
        .buttons_pressed_low_o (buttons_pressed_low)
    );

    clk_wiz_0 clock_generator (
        .clk_out1 (pixel_clk),
        .clk_out2 (pixel_clk_x5),
        .reset    (reset_rtl_0),
        .locked   (clocks_locked),
        .clk_in1  (Clk)
    );

    gb_cpu_ppu_top gameboy_core (
        .cpu_clk_i             (Clk),
        .ppu_clk_i             (Clk),
        .rst_n_i               (system_rst_n),
        .ppu_start_i           (ppu_start),
        .buttons_pressed_low_i (buttons_pressed_low),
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
