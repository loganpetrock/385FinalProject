`timescale 1ns / 1ps

module tb_gb_mbc1_mapper;
    logic clk = 0;
    always #5 clk = !clk;

    logic rst_n = 0, wr = 0, has_ram = 1;
    logic [2:0] rom_size = 6;
    logic [7:0] ram_size = 2, wdata = 0;
    logic [15:0] addr = 0;
    logic [23:0] rom_addr;
    logic [14:0] ram_addr;
    logic ram_enabled;

    gb_mbc1_mapper dut (
        .clk_i(clk), .rst_n_i(rst_n), .wr_i(wr), .has_ram_i(has_ram),
        .rom_size_i(rom_size), .ram_size_i(ram_size),
        .addr_i(addr), .wdata_i(wdata),
        .rom_addr_o(rom_addr), .ram_addr_o(ram_addr), .ram_enabled_o(ram_enabled)
    );

    task automatic write_reg(input logic [15:0] address, input logic [7:0] value);
        addr = address;
        wdata = value;
        wr = 1;
        @(negedge clk);
        wr = 0;
    endtask

    task automatic check_rom(input logic [15:0] address, input logic [6:0] bank);
        addr = address;
        #1;
        if (rom_addr !== {3'd0, bank, address[13:0]})
            $fatal(1, "ROM address %h mapped to %h, expected bank %h", address, rom_addr, bank);
    endtask

    task automatic check_ram(input logic [15:0] address, input logic enabled,
                             input logic [14:0] offset);
        addr = address;
        #1;
        if (ram_enabled !== enabled || ram_addr !== offset)
            $fatal(1, "RAM address %h mapped to %h (enabled %b)", address, ram_addr, ram_enabled);
    endtask

    initial begin
        repeat (2) @(negedge clk);
        rst_n = 1;
        check_rom(16'h0123, 0);
        check_rom(16'h4123, 1);
        check_ram(16'hA123, 0, 15'h0123);
        write_reg(16'h1FFF, 8'hFA);
        write_reg(16'h5FFF, 8'h02);
        check_rom(16'h0123, 0);
        check_rom(16'h4123, 7'h41);
        write_reg(16'h3FFF, 8'h1F);
        write_reg(16'h7FFF, 8'h01);
        check_rom(16'h0123, 7'h40);
        check_rom(16'h4123, 7'h5F);
        check_ram(16'hA123, 1, 15'h0123); // 2 MiB ROM uses fixed RAM.

        rom_size = 3; // 16 ROM banks and 32 KiB banked RAM.
        ram_size = 3;
        write_reg(16'h2000, 8'h10);
        check_rom(16'h4000, 0); // Zero remap comes before masking.
        check_ram(16'hA123, 1, 15'h4123);
        write_reg(16'h6000, 0);
        check_ram(16'hA123, 1, 15'h0123);
        ram_size = 1;
        check_ram(16'hA923, 1, 15'h0123);
        write_reg(16'h0000, 0);
        check_ram(16'hA923, 0, 15'h0123);
        write_reg(16'h0000, 8'h0A);
        has_ram = 0;
        check_ram(16'hA923, 0, 15'h0123);
        $display("PASS: MBC1 banking modes, ROM masking, RAM gating and mirroring");
        $finish;
    end
endmodule
