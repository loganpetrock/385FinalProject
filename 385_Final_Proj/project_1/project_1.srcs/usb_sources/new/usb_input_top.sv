// usb keyboard subsystem for final proj
// operates as standalone USB target OR instantiated by gb_usb_top alongside hdmi datapath
// for a combined bitstream showing keyboard input and hdmi output

//Adapted from lab 6.2 (mb_usb_hdmi_top.sv)

module usb_input_top (
    input  logic       Clk,
    input  logic       reset_rtl_0,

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
    output logic [3:0] hex_gridB
);

    logic [31:0] keycode0_gpio;
    logic [31:0] keycode1_gpio;

    // shows eight hexadecimal digits written by the usb software to first keycode GPIO
    // provides physical output of keyboard vs just the uart terminal output
    hex_driver hex_upper (
        .clk      (Clk),
        .reset    (reset_rtl_0),
        .in       ({keycode0_gpio[31:28], keycode0_gpio[27:24],
                    keycode0_gpio[23:20], keycode0_gpio[19:16]}),
        .hex_seg  (hex_segA),
        .hex_grid (hex_gridA)
    );

    hex_driver hex_lower (
        .clk      (Clk),
        .reset    (reset_rtl_0),
        .in       ({keycode0_gpio[15:12], keycode0_gpio[11:8],
                    keycode0_gpio[7:4],   keycode0_gpio[3:0]}),
        .hex_seg  (hex_segB),
        .hex_grid (hex_gridB)
    );

    mb_block microblaze_usb (
        .clk_100MHz                  (Clk),
        .gpio_usb_int_tri_i          (gpio_usb_int_tri_i),
        .gpio_usb_keycode_0_tri_o    (keycode0_gpio),
        .gpio_usb_keycode_1_tri_o    (keycode1_gpio),
        .gpio_usb_rst_tri_o          (gpio_usb_rst_tri_o),
        // block design reset is active low -- the board button is active high
        .reset_rtl_0                 (~reset_rtl_0),
        .uart_rtl_0_rxd              (uart_rtl_0_rxd),
        .uart_rtl_0_txd              (uart_rtl_0_txd),
        .usb_spi_miso                (usb_spi_miso),
        .usb_spi_mosi                (usb_spi_mosi),
        .usb_spi_sclk                (usb_spi_sclk),
        .usb_spi_ss                  (usb_spi_ss)
    );

endmodule
