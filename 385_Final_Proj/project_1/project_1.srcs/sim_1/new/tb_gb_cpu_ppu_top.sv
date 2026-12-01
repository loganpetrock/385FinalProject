`timescale 1ns / 1ps

// Integration-level test for the real CPU and PPU wrappers. Hierarchical
// force/release is used only to create controlled CPU Port B transactions;
// the production wrapper and Memory_Wrapper remain unchanged.
module tb_gb_cpu_ppu_top;
    logic        cpu_clk_i = 1'b0;
    logic        ppu_clk_i = 1'b0;
    logic        rst_n_i = 1'b0;
    logic        ppu_start_i = 1'b0;
    logic        pixel_we_o;
    logic [14:0] pixel_addr_o;
    logic [14:0] pixel_color_o;
    logic        row_done_o;
    logic        frame_done_o;

    logic [15:0] forced_addr;
    logic [7:0]  forced_data;

    gb_cpu_ppu_top dut (
        .cpu_clk_i             (cpu_clk_i),
        .ppu_clk_i             (ppu_clk_i),
        .rst_n_i               (rst_n_i),
        .ppu_start_i           (ppu_start_i),
        .buttons_pressed_low_i (8'hFF),
        .pixel_we_o            (pixel_we_o),
        .pixel_addr_o          (pixel_addr_o),
        .pixel_color_o         (pixel_color_o),
        .row_done_o            (row_done_o),
        .frame_done_o          (frame_done_o)
    );

    always #5 cpu_clk_i = ~cpu_clk_i;
    always #7 ppu_clk_i = ~ppu_clk_i;

    task automatic cpu_port_write(
        input logic [15:0] address,
        input logic [7:0]  value
    );
        @(negedge cpu_clk_i);
        forced_addr = address;
        forced_data = value;
        force dut.cpu_subsystem.cpu_top.addr_o = forced_addr;
        force dut.cpu_subsystem.cpu_top.data_o = forced_data;
        force dut.cpu_subsystem.cpu_top.mreq_o = 1'b1;
        force dut.cpu_subsystem.cpu_top.rd_o   = 1'b0;
        force dut.cpu_subsystem.cpu_top.wr_o   = 1'b1;

        @(posedge cpu_clk_i);
        #1;

        @(negedge cpu_clk_i);
        release dut.cpu_subsystem.cpu_top.addr_o;
        release dut.cpu_subsystem.cpu_top.data_o;
        release dut.cpu_subsystem.cpu_top.mreq_o;
        release dut.cpu_subsystem.cpu_top.rd_o;
        release dut.cpu_subsystem.cpu_top.wr_o;
    endtask

    task automatic cpu_port_check(
        input logic [15:0] address,
        input logic [7:0]  expected
    );
        @(negedge cpu_clk_i);
        forced_addr = address;
        force dut.cpu_subsystem.cpu_top.addr_o = forced_addr;
        force dut.cpu_subsystem.cpu_top.mreq_o = 1'b1;
        force dut.cpu_subsystem.cpu_top.rd_o   = 1'b1;
        force dut.cpu_subsystem.cpu_top.wr_o   = 1'b0;

        @(posedge cpu_clk_i);
        #1;
        assert (dut.cpu_subsystem.cpu_top.data_i === expected)
            else $fatal(
                1,
                "Integrated CPU Port B read at %04h: expected %02h, got %02h",
                address,
                expected,
                dut.cpu_subsystem.cpu_top.data_i
            );

        @(negedge cpu_clk_i);
        release dut.cpu_subsystem.cpu_top.addr_o;
        release dut.cpu_subsystem.cpu_top.mreq_o;
        release dut.cpu_subsystem.cpu_top.rd_o;
        release dut.cpu_subsystem.cpu_top.wr_o;
    endtask

    task automatic expect_ppu_request(
        input logic [13:0] expected_offset,
        input logic [15:0] expected_full_address,
        input logic [7:0]  expected_data
    );
        while (!(dut.ppu_vram_rd && dut.ppu_vram_addr == expected_offset))
            @(negedge ppu_clk_i);
        assert (dut.cpu_subsystem.ppu_full_addr === expected_full_address)
            else $fatal(
                1,
                "PPU offset %04h mapped to %04h instead of %04h",
                expected_offset,
                dut.cpu_subsystem.ppu_full_addr,
                expected_full_address
            );

        @(posedge ppu_clk_i);
        #1;
        assert (dut.ppu_vram_rdata === expected_data)
            else $fatal(
                1,
                "Integrated PPU read at %04h: expected %02h, got %02h",
                expected_full_address,
                expected_data,
                dut.ppu_vram_rdata
            );
    endtask

    initial begin
        // Tile map entry zero selects tile zero. Its first row is color index 1
        // for every pixel: low plane FF, high plane 00.
        cpu_port_write(16'h9800, 8'h00);
        cpu_port_write(16'h8000, 8'hFF);
        cpu_port_write(16'h8001, 8'h00);
        cpu_port_write(16'h8002, 8'h11);

        repeat (2) @(posedge cpu_clk_i);
        rst_n_i = 1'b1;

        @(negedge ppu_clk_i);
        ppu_start_i = 1'b1;
        @(negedge ppu_clk_i);
        ppu_start_i = 1'b0;

        // While the PPU fetches the map entry through Port A, the CPU writes a
        // different address through Port B. No same-address collision occurs.
        fork
            expect_ppu_request(14'h1800, 16'h9800, 8'h00);
            cpu_port_write(16'h8002, 8'h5A);
        join

        // The next PPU fetch proves 0x0000 maps to 0x8000. At the same time,
        // the CPU reads back its independent Port B write.
        fork
            expect_ppu_request(14'h0000, 16'h8000, 8'hFF);
            cpu_port_check(16'h8002, 8'h5A);
        join

        expect_ppu_request(14'h0001, 16'h8001, 8'h00);

        wait (pixel_we_o);
        #1;
        assert (pixel_addr_o === 15'd0 && pixel_color_o === 15'h001F)
            else $fatal(
                1,
                "First integrated pixel: expected addr 0 color 001F, got addr %0d color %04h",
                pixel_addr_o,
                pixel_color_o
            );

        $display("PASS: CPU/PPU top mapping, Port A data, and concurrent Port B access");
        $finish;
    end

    initial begin
        #5000;
        $fatal(1, "CPU/PPU top integration test timed out");
    end
endmodule
