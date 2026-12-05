`timescale 1ns / 1ps

module tb_gb_mbc5_mapper;
    logic clk = 0;
    logic rst_n = 0;
    logic mreq = 0, rd = 0, wr = 0;
    logic [15:0] cpu_addr = 0;
    logic [7:0] cpu_wdata = 0;
    logic rom_read, ram_read, ram_write, ram_enabled;
    logic [23:0] rom_addr;
    logic [16:0] ram_addr;
    logic [7:0] ram_wdata;
    logic [8:0] rom_bank;
    logic [3:0] ram_bank;

    always #5 clk = ~clk;

    gb_mbc5_mapper dut (
        .clk_i(clk), .rst_n_i(rst_n), .mreq_i(mreq), .rd_i(rd), .wr_i(wr),
        .cpu_addr_i(cpu_addr), .cpu_wdata_i(cpu_wdata),
        .rom_read_o(rom_read), .rom_addr_o(rom_addr),
        .ram_read_o(ram_read), .ram_write_o(ram_write),
        .ram_addr_o(ram_addr), .ram_wdata_o(ram_wdata),
        .ram_enabled_o(ram_enabled), .rom_bank_o(rom_bank),
        .ram_bank_o(ram_bank)
    );

    task automatic write_reg(input logic [15:0] address,
                             input logic [7:0] value);
        begin
            @(negedge clk);
            cpu_addr = address; cpu_wdata = value; mreq = 1; wr = 1;
            @(negedge clk);
            mreq = 0; wr = 0;
        end
    endtask

    initial begin
        repeat (2) @(negedge clk);
        rst_n = 1;
        #1;
        assert (rom_bank == 1 && ram_bank == 0 && !ram_enabled)
            else $fatal(1, "Bad reset state");

        cpu_addr = 16'h0123; mreq = 1; rd = 1; #1;
        assert (rom_read && rom_addr == 24'h000123)
            else $fatal(1, "Fixed bank mapping failed: %06h", rom_addr);
        cpu_addr = 16'h4123; #1;
        assert (rom_addr == 24'h004123)
            else $fatal(1, "Initial switch bank mapping failed: %06h", rom_addr);
        mreq = 0; rd = 0;

        write_reg(16'h2000, 8'h34);
        write_reg(16'h3000, 8'h01);
        cpu_addr = 16'h4123; mreq = 1; rd = 1; #1;
        assert (rom_bank == 9'h134 && rom_addr == 24'h4D0123)
            else $fatal(1, "9-bit ROM bank mapping failed: bank=%03h addr=%06h",
                        rom_bank, rom_addr);
        mreq = 0; rd = 0;

        // Unlike MBC1, MBC5 permits bank zero in the switchable window.
        write_reg(16'h2000, 8'h00);
        write_reg(16'h3000, 8'h00);
        cpu_addr = 16'h4000; mreq = 1; rd = 1; #1;
        assert (rom_addr == 24'h000000)
            else $fatal(1, "MBC5 bank zero was remapped");
        mreq = 0; rd = 0;

        write_reg(16'h0000, 8'h0A);
        write_reg(16'h4000, 8'h0F);
        cpu_addr = 16'hA123; cpu_wdata = 8'h5A; mreq = 1; wr = 1; #1;
        assert (ram_enabled && ram_write && ram_addr == 17'h1E123 &&
                ram_wdata == 8'h5A)
            else $fatal(1, "Cartridge RAM write mapping failed");
        wr = 0; rd = 1; #1;
        assert (ram_read && !ram_write)
            else $fatal(1, "Cartridge RAM read qualification failed");
        mreq = 0; rd = 0;

        write_reg(16'h0000, 8'h00);
        cpu_addr = 16'hA000; mreq = 1; rd = 1; #1;
        assert (!ram_enabled && !ram_read)
            else $fatal(1, "RAM disable failed");

        $display("PASS: MBC5 ROM/RAM banking and access controls");
        $finish;
    end
endmodule
