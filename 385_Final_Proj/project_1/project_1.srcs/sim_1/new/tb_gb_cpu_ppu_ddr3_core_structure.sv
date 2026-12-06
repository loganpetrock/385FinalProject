`timescale 1ns / 1ps

module gb_gbc_core #(
    parameter bit USE_MBC5         = 1'b1,
    parameter bit ENABLE_BOOT_STUB = 1'b1,
    parameter bit ENABLE_CLK_DIV   = 1'b1,
    parameter bit FAST_SIM_DIV     = 1'b0
) (
    input logic clk_i, rst_n_i,
    input logic [7:0] buttons_pressed_low_i,
    output logic pixel_we_o,
    output logic [14:0] pixel_addr_o, pixel_color_o,
    output logic row_done_o, frame_done_o,
    output logic [7:0] audio_left_duty_o, audio_right_duty_o,
    output logic cartridge_read_o,
    output logic [23:0] cartridge_addr_o,
    input logic [7:0] cartridge_data_i,
    input logic cartridge_ready_i
);
    assign pixel_we_o = 1'b0;
    assign pixel_addr_o = 15'h0000;
    assign pixel_color_o = 15'h0000;
    assign row_done_o = 1'b0;
    assign frame_done_o = 1'b0;
    assign audio_left_duty_o = 8'd128;
    assign audio_right_duty_o = 8'd128;
    assign cartridge_read_o = rst_n_i;
    assign cartridge_addr_o = 24'h000042;
endmodule

module gb_ddr3_mig_wrapper #(
    parameter bit USE_CHECKPOINT_ROM_SOURCE = 1'b0,
    parameter bit USE_UART_ROM_SOURCE = 1'b0
) (
    input logic cpu_clk_i, cpu_rst_n_i, cpu_read_i,
    input logic [23:0] cpu_rom_addr_i,
    output logic [7:0] cpu_data_o,
    output logic cpu_ready_o, cpu_error_o, cpu_ddr_available_o,
    input logic load_start_i, load_byte_valid_i,
    output logic load_byte_ready_o,
    input logic [7:0] load_byte_i,
    input logic load_byte_last_i,
    output logic load_busy_o, load_done_o, load_error_o,
    input logic uart_rx_i,
    input logic sys_clk_p, sys_clk_n, clk_100_i, sys_rst,
    inout wire [15:0] ddr3_dq,
    inout wire [1:0] ddr3_dqs_n, ddr3_dqs_p,
    output logic [12:0] ddr3_addr,
    output logic [2:0] ddr3_ba,
    output logic ddr3_ras_n, ddr3_cas_n, ddr3_we_n, ddr3_reset_n,
    output logic ddr3_ck_p, ddr3_ck_n, ddr3_cke,
    output logic [1:0] ddr3_dm,
    output logic ddr3_odt
);
    int cycles;
    always_ff @(posedge cpu_clk_i) begin
        if (!cpu_rst_n_i || sys_rst) begin
            cycles <= 0;
            cpu_ddr_available_o <= 1'b0;
            load_done_o <= 1'b0;
        end else if (cycles == 5) begin
            cpu_ddr_available_o <= 1'b1;
            load_done_o <= 1'b1;
        end else begin
            cycles <= cycles + 1;
        end
    end
    assign cpu_data_o = 8'h42;
    assign cpu_ready_o = cpu_read_i && cpu_ddr_available_o;
    assign cpu_error_o = 1'b0;
    assign load_byte_ready_o = 1'b0;
    assign load_busy_o = !load_done_o;
    assign load_error_o = 1'b0;
endmodule

module tb_gb_cpu_ppu_ddr3_core_structure;
    logic clk;
    logic rst_n;
    logic sys_rst;
    logic ddr_available;
    logic load_done;
    logic load_error;
    wire [15:0] ddr3_dq;
    wire [1:0] ddr3_dqs_n;
    wire [1:0] ddr3_dqs_p;

    gb_cpu_ppu_ddr3_core dut (
        .cpu_clk_i(clk), .ppu_clk_i(clk), .rst_n_i(rst_n),
        .ppu_start_i(1'b0), .buttons_pressed_low_i(8'hff),
        .pixel_we_o(), .pixel_addr_o(), .pixel_color_o(),
        .row_done_o(), .frame_done_o(),
        .ddr_available_o(ddr_available),
        .rom_load_done_o(load_done), .rom_load_error_o(load_error),
        .uart_rx_i(1'b1),
        .sys_clk_p(clk), .sys_clk_n(!clk), .clk_100_i(clk),
        .sys_rst(sys_rst), .ddr3_dq(ddr3_dq),
        .ddr3_dqs_n(ddr3_dqs_n), .ddr3_dqs_p(ddr3_dqs_p),
        .ddr3_addr(), .ddr3_ba(), .ddr3_ras_n(), .ddr3_cas_n(),
        .ddr3_we_n(), .ddr3_reset_n(), .ddr3_ck_p(), .ddr3_ck_n(),
        .ddr3_cke(), .ddr3_dm(), .ddr3_odt()
    );

    initial begin clk = 1'b0; forever #5 clk = ~clk; end

    initial begin
        rst_n = 1'b0;
        sys_rst = 1'b1;
        repeat (2) @(posedge clk);
        assert (!dut.gameboy_rst_n)
            else $fatal(1, "Game Boy reset released during system reset");

        rst_n = 1'b1;
        sys_rst = 1'b0;
        repeat (3) @(posedge clk);
        #1;
        assert (!dut.gameboy_rst_n)
            else $fatal(1, "Game Boy reset released before the ROM was ready");

        wait (ddr_available && load_done);
        #1;
        assert (dut.gameboy_rst_n && !load_error)
            else $fatal(1, "Game Boy reset did not release after the ROM load");
        assert (dut.safe_ppu_start)
            else $fatal(1, "PPU start was not reissued after the ROM load");
        assert (dut.cartridge_read && dut.cartridge_addr == 24'h000042)
            else $fatal(1, "CPU cartridge request was not connected to DDR");
        assert (dut.cartridge_ready && dut.cartridge_data == 8'h42)
            else $fatal(1, "DDR response was not connected to the CPU");

        $display("PASS: DDR3 core holds CPU/PPU reset until the checkpoint ROM is available");
        $finish;
    end
endmodule
