// usb keyboard subsystem for final proj
// operates as standalone USB target OR instantiated by gb_usb_top alongside hdmi datapath
// for a combined bitstream showing keyboard input and hdmi output

//Adapted from lab 6.2 (mb_usb_hdmi_top.sv)

module usb_input_core (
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
    output logic [3:0] hex_gridB,

    // Raw USB boot-keyboard report words for the Game Boy input mapper.
    output logic [31:0] keycode0_gpio_o,
    output logic [31:0] keycode1_gpio_o
);

    // shows eight hexadecimal digits written by the usb software to first keycode GPIO
    // provides physical output of keyboard vs just the uart terminal output
    hex_driver hex_upper (
        .clk      (Clk),
        .reset    (reset_rtl_0),
        .in       ({keycode0_gpio_o[31:28], keycode0_gpio_o[27:24],
                    keycode0_gpio_o[23:20], keycode0_gpio_o[19:16]}),
        .hex_seg  (hex_segA),
        .hex_grid (hex_gridA)
    );

    hex_driver hex_lower (
        .clk      (Clk),
        .reset    (reset_rtl_0),
        .in       ({keycode0_gpio_o[15:12], keycode0_gpio_o[11:8],
                    keycode0_gpio_o[7:4],   keycode0_gpio_o[3:0]}),
        .hex_seg  (hex_segB),
        .hex_grid (hex_gridB)
    );

    mb_block microblaze_usb (
        .clk_100MHz                  (Clk),
        .gpio_usb_int_tri_i          (gpio_usb_int_tri_i),
        .gpio_usb_keycode_0_tri_o    (keycode0_gpio_o),
        .gpio_usb_keycode_1_tri_o    (keycode1_gpio_o),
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

// Preserve the original standalone USB target without adding unconstrained
// key-report pins. The combined target instantiates usb_input_core directly.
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
    logic [31:0] unused_keycode0_gpio;
    logic [31:0] unused_keycode1_gpio;

    usb_input_core usb_core (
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
        .keycode0_gpio_o    (unused_keycode0_gpio),
        .keycode1_gpio_o    (unused_keycode1_gpio)
    );
endmodule
