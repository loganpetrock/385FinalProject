`timescale 1ns / 1ps

// Final-system integration target: USB keyboard + DDR3 cartridge + CPU/PPU
// + HDMI. Kept in a separate source set so the hardware-proven BRAM target
// remains available for A/B testing.
module gb_usb_ddr3_top (
    input  logic       Clk,
    input  logic       reset_rtl_0,
    input  logic       sys_clk_p,
    input  logic       sys_clk_n,
    input  logic [1:0] audio_test_sw,
    output logic       audio_left_pwm,
    output logic       audio_right_pwm,

    inout  wire [15:0] ddr3_dq,
    inout  wire [1:0]  ddr3_dqs_n,
    inout  wire [1:0]  ddr3_dqs_p,
    output logic [12:0] ddr3_addr,
    output logic [2:0] ddr3_ba,
    output logic ddr3_ras_n, ddr3_cas_n, ddr3_we_n,
    output logic ddr3_reset_n, ddr3_ck_p, ddr3_ck_n, ddr3_cke,
    output logic [1:0] ddr3_dm,
    output logic ddr3_odt,

    output logic       hdmi_tmds_clk_n,
    output logic       hdmi_tmds_clk_p,
    output logic [2:0] hdmi_tmds_data_n,
    output logic [2:0] hdmi_tmds_data_p,

    input  logic [0:0] gpio_usb_int_tri_i,
    output logic       gpio_usb_rst_tri_o,
    input  logic       usb_spi_miso,
    output logic       usb_spi_mosi,
    output logic       usb_spi_sclk,
    output logic       usb_spi_ss,
    input  logic       uart_rtl_0_rxd,
    output logic       uart_rtl_0_txd,

    output logic [7:0] hex_segA,
    output logic [3:0] hex_gridA,
    output logic [7:0] hex_segB,
    output logic [3:0] hex_gridB,
    output logic [4:0] LED
);
    logic [31:0] keycode0_gpio, keycode1_gpio;
    logic [7:0] buttons_pressed_low;
    logic pixel_clk, pixel_clk_x5, clocks_locked, video_reset;
    logic [1:0] system_reset_sync;
    logic system_rst_n;
    logic ppu_start, ppu_render_started;
    logic ppu_pixel_we;
    logic [14:0] ppu_pixel_addr, ppu_pixel_color;
    logic ppu_row_done, ppu_frame_done;
    logic [10:0] pixel_x;
    logic [9:0] pixel_y;
    logic timing_hsync, timing_vsync, timing_active_video, frame_start;
    logic [14:0] video_addr, video_color;
    logic scaled_hsync, scaled_vsync, scaled_active_video;
    logic [3:0] red, green, blue;
    logic ddr_available, rom_load_done, rom_load_error;
    logic [7:0] audio_left_duty, audio_right_duty;

    assign video_reset = reset_rtl_0 || !clocks_locked;
    assign system_rst_n = system_reset_sync[1];
    assign LED[0] = ddr_available;
    assign LED[1] = rom_load_done;
    assign LED[2] = rom_load_error;
    assign LED[3] = clocks_locked;
    assign LED[4] = reset_rtl_0;

    gb_audio_test_tone audio_test (
        .clk_i(Clk), .rst_n_i(system_rst_n),
        .left_enable_i(audio_test_sw[0]), .right_enable_i(audio_test_sw[1]),
        .left_game_duty_i(audio_left_duty), .right_game_duty_i(audio_right_duty),
        .left_pwm_o(audio_left_pwm), .right_pwm_o(audio_right_pwm)
    );

    always_ff @(posedge Clk) begin
        if (reset_rtl_0 || !clocks_locked)
            system_reset_sync <= 2'b00;
        else
            system_reset_sync <= {system_reset_sync[0], 1'b1};
    end

    always_ff @(posedge Clk) begin
        if (!system_rst_n) begin
            ppu_start <= 1'b0;
            ppu_render_started <= 1'b0;
        end else begin
            ppu_start <= 1'b0;
            if (!ppu_render_started || ppu_frame_done) begin
                ppu_start <= 1'b1;
                ppu_render_started <= 1'b1;
            end
        end
    end

    usb_input_core usb_system (
        .Clk(Clk), .reset_rtl_0(reset_rtl_0),
        .gpio_usb_int_tri_i(gpio_usb_int_tri_i),
        .gpio_usb_rst_tri_o(gpio_usb_rst_tri_o),
        .usb_spi_miso(usb_spi_miso), .usb_spi_mosi(usb_spi_mosi),
        .usb_spi_sclk(usb_spi_sclk), .usb_spi_ss(usb_spi_ss),
        .uart_rtl_0_rxd(uart_rtl_0_rxd), .uart_rtl_0_txd(uart_rtl_0_txd),
        .hex_segA(hex_segA), .hex_gridA(hex_gridA),
        .hex_segB(hex_segB), .hex_gridB(hex_gridB),
        .keycode0_gpio_o(keycode0_gpio), .keycode1_gpio_o(keycode1_gpio)
    );

    gb_keyboard_mapper keyboard_mapper (
        .keycode0_i(keycode0_gpio), .keycode1_i(keycode1_gpio),
        .buttons_pressed_low_o(buttons_pressed_low)
    );

    clk_wiz_0 clock_generator (
        .clk_out1(pixel_clk), .clk_out2(pixel_clk_x5),
        .reset(reset_rtl_0), .locked(clocks_locked), .clk_in1(Clk)
    );

    gb_cpu_ppu_ddr3_core gameboy_core (
        .cpu_clk_i(Clk), .ppu_clk_i(Clk), .rst_n_i(system_rst_n),
        .ppu_start_i(ppu_start), .buttons_pressed_low_i(buttons_pressed_low),
        .pixel_we_o(ppu_pixel_we), .pixel_addr_o(ppu_pixel_addr),
        .pixel_color_o(ppu_pixel_color), .row_done_o(ppu_row_done),
        .frame_done_o(ppu_frame_done), .ddr_available_o(ddr_available),
        .audio_left_duty_o(audio_left_duty), .audio_right_duty_o(audio_right_duty),
        .rom_load_done_o(rom_load_done), .rom_load_error_o(rom_load_error),
        .uart_rx_i(uart_rtl_0_rxd),
        .sys_clk_p(sys_clk_p), .sys_clk_n(sys_clk_n), .clk_100_i(Clk),
        .sys_rst(reset_rtl_0), .ddr3_dq(ddr3_dq),
        .ddr3_dqs_n(ddr3_dqs_n), .ddr3_dqs_p(ddr3_dqs_p),
        .ddr3_addr(ddr3_addr), .ddr3_ba(ddr3_ba),
        .ddr3_ras_n(ddr3_ras_n), .ddr3_cas_n(ddr3_cas_n),
        .ddr3_we_n(ddr3_we_n), .ddr3_reset_n(ddr3_reset_n),
        .ddr3_ck_p(ddr3_ck_p), .ddr3_ck_n(ddr3_ck_n),
        .ddr3_cke(ddr3_cke), .ddr3_dm(ddr3_dm), .ddr3_odt(ddr3_odt)
    );

    gb_framebuffer framebuffer (
        .ppu_clk_i(Clk), .ppu_we_i(ppu_pixel_we),
        .ppu_addr_i(ppu_pixel_addr), .ppu_color_i(ppu_pixel_color),
        .video_clk_i(pixel_clk), .video_addr_i(video_addr),
        .video_color_o(video_color)
    );

    video_timing_720p timing (
        .pixel_clk_i(pixel_clk), .reset_i(video_reset),
        .pixel_x_o(pixel_x), .pixel_y_o(pixel_y),
        .hsync_o(timing_hsync), .vsync_o(timing_vsync),
        .active_video_o(timing_active_video), .frame_start_o(frame_start)
    );

    gb_video_scaler scaler (
        .pixel_clk_i(pixel_clk), .reset_i(video_reset),
        .pixel_x_i(pixel_x), .pixel_y_i(pixel_y),
        .hsync_i(timing_hsync), .vsync_i(timing_vsync),
        .active_video_i(timing_active_video), .video_addr_o(video_addr),
        .video_color_i(video_color), .hsync_o(scaled_hsync),
        .vsync_o(scaled_vsync), .active_video_o(scaled_active_video),
        .red_o(red), .green_o(green), .blue_o(blue)
    );

    hdmi_tx_0 hdmi_transmitter (
        .pix_clk(pixel_clk), .pix_clkx5(pixel_clk_x5),
        .pix_clk_locked(clocks_locked), .rst(video_reset),
        .red(red), .green(green), .blue(blue),
        .hsync(scaled_hsync), .vsync(scaled_vsync),
        .vde(scaled_active_video), .aux0_din(4'b0),
        .aux1_din(4'b0), .aux2_din(4'b0), .ade(1'b0),
        .TMDS_CLK_P(hdmi_tmds_clk_p), .TMDS_CLK_N(hdmi_tmds_clk_n),
        .TMDS_DATA_P(hdmi_tmds_data_p), .TMDS_DATA_N(hdmi_tmds_data_n)
    );
endmodule
