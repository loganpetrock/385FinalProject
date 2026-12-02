`timescale 1ns / 1ps

// The focused regression runner defines this macro and deliberately omits the
// generated clock-wizard and HDMI simulation models. These lightweight stubs
// keep the test about the Game Boy pixel pipeline rather than TMDS encoding.
`ifdef GB_CPU_PPU_HDMI_SIM_STUBS
module clk_wiz_0 (
    output logic clk_out1,
    output logic clk_out2,
    input  logic reset,
    output logic locked,
    input  logic clk_in1
);
    assign clk_out1 = clk_in1;
    assign clk_out2 = clk_in1;
    assign locked   = !reset;
endmodule

module hdmi_tx_0 (
    input  logic       pix_clk,
    input  logic       pix_clkx5,
    input  logic       pix_clk_locked,
    input  logic       rst,
    input  logic [3:0] red,
    input  logic [3:0] green,
    input  logic [3:0] blue,
    input  logic       hsync,
    input  logic       vsync,
    input  logic       vde,
    input  logic [3:0] aux0_din,
    input  logic [3:0] aux1_din,
    input  logic [3:0] aux2_din,
    input  logic       ade,
    output logic       TMDS_CLK_P,
    output logic       TMDS_CLK_N,
    output logic [2:0] TMDS_DATA_P,
    output logic [2:0] TMDS_DATA_N
);
    assign TMDS_CLK_P  = 1'b0;
    assign TMDS_CLK_N  = 1'b0;
    assign TMDS_DATA_P = 3'b000;
    assign TMDS_DATA_N = 3'b000;
endmodule
`endif

module tb_gb_cpu_ppu_hdmi_top;

    logic       Clk = 1'b0;
    logic       reset_rtl_0 = 1'b1;
    logic       hdmi_tmds_clk_n;
    logic       hdmi_tmds_clk_p;
    logic [2:0] hdmi_tmds_data_n;
    logic [2:0] hdmi_tmds_data_p;

    logic [15:0] forced_addr;
    logic [7:0]  forced_data;

    integer tile_row;
    integer map_row;
    integer map_column;
    integer tests_run = 0;

    gb_cpu_ppu_hdmi_top dut (
        .Clk              (Clk),
        .reset_rtl_0      (reset_rtl_0),
        .hdmi_tmds_clk_n  (hdmi_tmds_clk_n),
        .hdmi_tmds_clk_p  (hdmi_tmds_clk_p),
        .hdmi_tmds_data_n (hdmi_tmds_data_n),
        .hdmi_tmds_data_p (hdmi_tmds_data_p)
    );

    always #5 Clk = ~Clk;

    // Drive controlled writes through the real CPU-facing Port B signals.
    // This is simulation-only setup; production RTL remains unchanged.
    task automatic cpu_port_write(
        input logic [15:0] address,
        input logic [7:0]  value
    );
        @(negedge Clk);
        forced_addr = address;
        forced_data = value;

        force dut.gameboy_core.cpu_subsystem.cpu_top.addr_o = forced_addr;
        force dut.gameboy_core.cpu_subsystem.cpu_top.data_o = forced_data;
        force dut.gameboy_core.cpu_subsystem.cpu_top.mreq_o = 1'b1;
        force dut.gameboy_core.cpu_subsystem.cpu_top.rd_o   = 1'b0;
        force dut.gameboy_core.cpu_subsystem.cpu_top.wr_o   = 1'b1;

        @(posedge Clk);
        #1;

        @(negedge Clk);
        release dut.gameboy_core.cpu_subsystem.cpu_top.addr_o;
        release dut.gameboy_core.cpu_subsystem.cpu_top.data_o;
        release dut.gameboy_core.cpu_subsystem.cpu_top.mreq_o;
        release dut.gameboy_core.cpu_subsystem.cpu_top.rd_o;
        release dut.gameboy_core.cpu_subsystem.cpu_top.wr_o;
    endtask

    task automatic check_scaled_pixel(
        input logic [10:0] x,
        input logic [9:0]  y,
        input logic [14:0] expected_address,
        input logic [11:0] expected_rgb,
        input string       test_name
    );
        while (!(dut.pixel_x == x && dut.pixel_y == y))
            @(negedge Clk);

        #1;
        assert (dut.video_addr === expected_address)
            else $fatal(
                1,
                "%s address at (%0d,%0d): expected %0d, got %0d",
                test_name,
                x,
                y,
                expected_address,
                dut.video_addr
            );

        @(posedge Clk);
        #1;
        assert ({dut.red, dut.green, dut.blue} === expected_rgb)
            else $fatal(
                1,
                "%s RGB at (%0d,%0d): expected %03h, got %03h",
                test_name,
                x,
                y,
                expected_rgb,
                {dut.red, dut.green, dut.blue}
            );

        tests_run = tests_run + 1;
    endtask

    initial begin
        // Tile zero contains one red pixel followed by seven black pixels in
        // every row: low bitplane 10000000, high bitplane 00000000.
        for (tile_row = 0; tile_row < 8; tile_row = tile_row + 1) begin
            cpu_port_write(16'h8000 + tile_row * 2, 8'h80);
            cpu_port_write(16'h8001 + tile_row * 2, 8'h00);
        end

        // Fill the visible 20x18 background map with tile zero. The map has a
        // 32-entry stride even though only the first 20 columns are visible.
        for (map_row = 0; map_row < 18; map_row = map_row + 1)
            for (map_column = 0; map_column < 20; map_column = map_column + 1)
                cpu_port_write(
                    16'h9800 + map_row * 32 + map_column,
                    8'h00
                );

        @(negedge Clk);
        reset_rtl_0 = 1'b0;

        // Verify the PPU consumes CPU Port B data through shared VRAM Port A.
        wait (dut.ppu_pixel_we);
        #1;
        assert (dut.ppu_pixel_addr === 15'd0)
            else $fatal(
                1,
                "First PPU write address: expected 0, got %0d",
                dut.ppu_pixel_addr
            );
        assert (dut.ppu_pixel_color === 15'h7C00)
            else $fatal(
                1,
                "First PPU color: expected RGB555 7C00, got %04h",
                dut.ppu_pixel_color
            );
        tests_run = tests_run + 1;

        @(posedge Clk);
        #1;
        assert (
            dut.ppu_pixel_we &&
            dut.ppu_pixel_addr === 15'd1 &&
            dut.ppu_pixel_color === 15'h0000
        ) else $fatal(
            1,
            "Second PPU pixel was not black at framebuffer address one"
        );
        tests_run = tests_run + 1;

        // Verify the rendered framebuffer reaches the scaler with exact 5x
        // repetition and black borders.
        check_scaled_pixel(11'd239, 10'd0, 15'd0, 12'h000,
                           "left border");
        check_scaled_pixel(11'd240, 10'd0, 15'd0, 12'hF00,
                           "red pixel first copy");
        check_scaled_pixel(11'd244, 10'd0, 15'd0, 12'hF00,
                           "red pixel fifth copy");
        check_scaled_pixel(11'd245, 10'd0, 15'd1, 12'h000,
                           "next source pixel");
        check_scaled_pixel(11'd240, 10'd5, 15'd160, 12'hF00,
                           "next source row");
        check_scaled_pixel(11'd1040, 10'd5, 15'd0, 12'h000,
                           "right border");

        // The hardware top must automatically request another render after a
        // complete 160x144 PPU frame.
        wait (dut.ppu_frame_done);
        @(posedge Clk);
        #1;
        assert (dut.ppu_start)
            else $fatal(1, "PPU did not restart after frame completion");
        tests_run = tests_run + 1;

        $display(
            "PASS: all %0d CPU/PPU/framebuffer/scaler integration checks succeeded",
            tests_run
        );
        $finish;
    end

    initial begin
        #1000000;
        $fatal(1, "CPU/PPU/HDMI integration regression timed out");
    end

endmodule
