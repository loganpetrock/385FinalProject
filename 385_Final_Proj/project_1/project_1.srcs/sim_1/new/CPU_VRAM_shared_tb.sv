`timescale 1ns / 1ps

// Shared VRAM test for Memory_Wrapper.
// CPU Port B writes and reads VRAM; PPU Port A reads the same bytes.
module CPU_VRAM_shared_tb;

    logic        rst_n_i;
    logic        cpu_clk_i;
    logic        ppu_clk_i;
    logic [15:0] addr_o;
    logic [15:0] ppu_addr_o;
    logic [7:0]  data_i;
    logic [7:0]  data_o;
    logic [7:0]  ppu_data_o;
    logic        rd_o;
    logic        wr_o;
    logic        mreq_i;
    logic [7:0]  buttons_pressed_low;
    logic        ddr3_r_o;

    localparam logic [15:0] TILE_ADDR = 16'h8000;
    localparam logic [15:0] MAP_ADDR  = 16'h9800;
    localparam logic [7:0]  TILE_DATA = 8'hA5;
    localparam logic [7:0]  MAP_DATA  = 8'h3C;

    Memory_Wrapper dut (
        .rst_n_i            (rst_n_i),
        .cpu_clk_i          (cpu_clk_i),
        .ppu_clk_i          (ppu_clk_i),
        .addr_o             (addr_o),
        .ppu_addr_o         (ppu_addr_o),
        .data_i             (data_i),
        .data_o             (data_o),
        .ppu_data_o         (ppu_data_o),
        .rd_o               (rd_o),
        .wr_o               (wr_o),
        .mreq_i             (mreq_i),
        .buttons_pressed_low(buttons_pressed_low),
        .ddr3_r_o           (ddr3_r_o)
    );

    initial begin
        cpu_clk_i = 1'b0;
        forever #5 cpu_clk_i = ~cpu_clk_i;
    end

    initial begin
        ppu_clk_i = 1'b0;
        forever #7 ppu_clk_i = ~ppu_clk_i;
    end

    task automatic cpu_write_vram(
        input logic [15:0] address,
        input logic [7:0]  value
    );
        @(negedge cpu_clk_i);
        addr_o = address;
        data_i = value;
        mreq_i = 1'b1;
        wr_o   = 1'b1;
        rd_o   = 1'b0;

        @(posedge cpu_clk_i);
        #1;

        @(negedge cpu_clk_i);
        mreq_i = 1'b0;
        wr_o   = 1'b0;
        addr_o = 16'h0000;
    endtask

    task automatic cpu_check_vram(
        input logic [15:0] address,
        input logic [7:0]  expected
    );
        @(negedge cpu_clk_i);
        addr_o = address;
        mreq_i = 1'b1;
        rd_o   = 1'b1;
        wr_o   = 1'b0;

        @(posedge cpu_clk_i);
        #1;
        assert (data_o === expected)
            else $fatal(
                1,
                "CPU VRAM read at %04h: expected %02h, got %02h",
                address,
                expected,
                data_o
            );

        @(negedge cpu_clk_i);
        mreq_i = 1'b0;
        rd_o   = 1'b0;
        addr_o = 16'h0000;
    endtask

    task automatic ppu_check_vram(
        input logic [15:0] address,
        input logic [7:0]  expected
    );
        integer cycle;
        logic found;

        // Allow up to three PPU edges for synchronous BRAM read latency.
        @(negedge ppu_clk_i);
        ppu_addr_o = address;
        found = 1'b0;

        for (cycle = 0; cycle < 3; cycle = cycle + 1) begin
            @(posedge ppu_clk_i);
            #1;
            if (ppu_data_o === expected)
                found = 1'b1;
        end

        assert (found)
            else $fatal(
                1,
                "PPU VRAM read at %04h: expected %02h, got %02h",
                address,
                expected,
                ppu_data_o
            );

        $display(
            "PASS: PPU read %02h from VRAM address %04h",
            ppu_data_o,
            address
        );
    endtask

    initial begin
        rst_n_i             = 1'b0;
        addr_o              = 16'h0000;
        ppu_addr_o          = 16'h0000;
        data_i              = 8'h00;
        rd_o                = 1'b0;
        wr_o                = 1'b0;
        mreq_i              = 1'b0;
        buttons_pressed_low = 8'hFF;

        repeat (3) @(posedge cpu_clk_i);
        @(negedge cpu_clk_i);
        rst_n_i = 1'b1;

        cpu_write_vram(TILE_ADDR, TILE_DATA);
        cpu_write_vram(MAP_ADDR, MAP_DATA);

        cpu_check_vram(TILE_ADDR, TILE_DATA);
        cpu_check_vram(MAP_ADDR, MAP_DATA);

        ppu_check_vram(TILE_ADDR, TILE_DATA);
        ppu_check_vram(MAP_ADDR, MAP_DATA);

        $display("PASS: shared CPU/PPU VRAM test completed");
        $finish;
    end

    initial begin
        #2000;
        $fatal(1, "Timeout waiting for shared-VRAM test to finish");
    end

endmodule
