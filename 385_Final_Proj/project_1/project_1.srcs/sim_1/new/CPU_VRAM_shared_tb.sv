`timescale 1ns / 1ps

// Strict shared-VRAM regression for the CPU/PPU integration contract.
// Port B is driven as the CPU bus and Port A is driven as the PPU read port.
module CPU_VRAM_shared_tb;
    logic        rst_n_i;
    logic        cpu_clk_i;
    logic        ppu_clk_i;
    logic [15:0] addr_o;
    logic [15:0] ppu_addr_o;
    logic        ppu_rd_i;
    logic [7:0]  data_i;
    logic [7:0]  data_o;
    logic [7:0]  ppu_data_o;
    logic        rd_o;
    logic        wr_o;
    logic        mreq_i;
    logic [7:0]  buttons_pressed_low;
    logic        ddr3_r_o;

    Memory_Wrapper dut (
        .rst_n_i             (rst_n_i),
        .cpu_clk_i           (cpu_clk_i),
        .ppu_clk_i           (ppu_clk_i),
        .addr_o              (addr_o),
        .ppu_addr_o          (ppu_addr_o),
        .ppu_rd_i            (ppu_rd_i),
        .data_i              (data_i),
        .data_o              (data_o),
        .ppu_data_o          (ppu_data_o),
        .rd_o                (rd_o),
        .wr_o                (wr_o),
        .mreq_i              (mreq_i),
        .buttons_pressed_low (buttons_pressed_low),
        .ddr3_r_o            (ddr3_r_o)
    );

    initial begin
        cpu_clk_i = 1'b0;
        forever #5 cpu_clk_i = ~cpu_clk_i;
    end

    // Deliberately asynchronous to the CPU clock.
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

    // Requires the configured one-clock Port A latency. This intentionally
    // does not poll or allow extra cycles.
    task automatic ppu_check_one_cycle(
        input logic [15:0] address,
        input logic [7:0]  expected
    );
        @(negedge ppu_clk_i);
        assert (ppu_data_o === 8'h00)
            else $fatal(1, "PPU data must be invalid before a read request");

        ppu_addr_o = address;
        ppu_rd_i   = 1'b1;

        @(posedge ppu_clk_i);
        #1;
        assert (ppu_data_o === expected)
            else $fatal(
                1,
                "One-cycle PPU read at %04h: expected %02h, got %02h",
                address,
                expected,
                ppu_data_o
            );

        @(negedge ppu_clk_i);
        ppu_rd_i   = 1'b0;
        ppu_addr_o = 16'h0000;

        @(posedge ppu_clk_i);
        #1;
        assert (ppu_data_o === 8'h00)
            else $fatal(1, "PPU data-valid window lasted longer than one clock");
    endtask

    task automatic ppu_check_rejected(input logic [15:0] address);
        @(negedge ppu_clk_i);
        ppu_addr_o = address;
        ppu_rd_i   = 1'b1;

        @(posedge ppu_clk_i);
        #1;
        assert (ppu_data_o === 8'h00)
            else $fatal(
                1,
                "Out-of-range PPU address %04h was not rejected; got %02h",
                address,
                ppu_data_o
            );

        @(negedge ppu_clk_i);
        ppu_rd_i   = 1'b0;
        ppu_addr_o = 16'h0000;
    endtask

    initial begin
        rst_n_i             = 1'b0;
        addr_o              = 16'h0000;
        ppu_addr_o          = 16'h0000;
        ppu_rd_i            = 1'b0;
        data_i              = 8'h00;
        rd_o                = 1'b0;
        wr_o                = 1'b0;
        mreq_i              = 1'b0;
        buttons_pressed_low = 8'hFF;

        repeat (3) @(posedge cpu_clk_i);
        @(negedge cpu_clk_i);
        rst_n_i = 1'b1;

        // Seed both boundaries and two independent interior locations.
        cpu_write_vram(16'h8000, 8'hA5);
        cpu_write_vram(16'h8001, 8'h11);
        cpu_write_vram(16'h9800, 8'h3C);
        cpu_write_vram(16'h9FFF, 8'hC3);

        // Exact one-cycle reads at both legal boundaries.
        ppu_check_one_cycle(16'h8000, 8'hA5);
        ppu_check_one_cycle(16'h9FFF, 8'hC3);

        // The adjacent addresses outside VRAM must never enable Port A.
        ppu_check_rejected(16'h7FFF);
        ppu_check_rejected(16'hA000);

        // Exercise a CPU write and PPU read concurrently at different
        // addresses. Same-address collisions are intentionally not requested.
        fork
            cpu_write_vram(16'h8001, 8'h5A);
            ppu_check_one_cycle(16'h9FFF, 8'hC3);
        join
        cpu_check_vram(16'h8001, 8'h5A);

        // Exercise a CPU read and PPU read concurrently at different
        // addresses and verify both ports return the expected bytes.
        fork
            cpu_check_vram(16'h8000, 8'hA5);
            ppu_check_one_cycle(16'h9800, 8'h3C);
        join

        $display("PASS: strict concurrent CPU/PPU shared-VRAM regression");
        $finish;
    end

    initial begin
        #3000;
        $fatal(1, "Timeout waiting for strict shared-VRAM test to finish");
    end
endmodule
