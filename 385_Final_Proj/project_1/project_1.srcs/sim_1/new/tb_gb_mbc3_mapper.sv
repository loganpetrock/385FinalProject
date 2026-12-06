`timescale 1ns / 1ps
module tb_gb_mbc3_mapper;
    logic clk = 0;
    always #5 clk = !clk;
    logic rst_n = 0, wr = 0, timer_present = 1, ram_present = 1;
    logic [15:0] addr = 0;
    logic [7:0] data = 0, rtc;
    logic [23:0] rom;
    logic [1:0] ram_bank;
    logic ram_enabled;

    gb_mbc3_mapper #(.CLK_HZ(16)) dut (
        .clk_i(clk), .rst_n_i(rst_n), .has_timer_i(timer_present),
        .has_ram_i(ram_present), .wr_i(wr), .addr_i(addr), .wdata_i(data),
        .rom_addr_o(rom), .ram_bank_o(ram_bank), .ram_enabled_o(ram_enabled),
        .rtc_data_o(rtc)
    );

    task automatic write_reg(input logic [15:0] a, input logic [7:0] d);
        @(negedge clk);
        addr = a;
        data = d;
        wr = 1;
        @(negedge clk);
        wr = 0;
    endtask

    task automatic write_clock(input logic [7:0] reg_id, input logic [7:0] d);
        write_reg(16'h4000, reg_id);
        write_reg(16'hA000, d);
    endtask

    task automatic check_clock(input logic [7:0] reg_id, input logic [7:0] expected);
        write_reg(16'h4000, reg_id);
        addr = 16'hBFFF;
        #1;
        if (rtc !== expected || ram_enabled)
            $fatal(1, "RTC register %h got %h, expected %h", reg_id, rtc, expected);
    endtask

    task automatic latch_clock;
        write_reg(16'h6000, 0);
        write_reg(16'h6000, 1);
    endtask

    initial begin
        repeat (2) @(negedge clk);
        rst_n = 1;
        write_reg(16'h2000, 8'h80);
        addr = 16'h4567;
        #1;
        if (rom !== 24'h004567 || ram_enabled) $fatal(1, "Default bank or RAM gating");
        write_reg(16'h3FFF, 8'hFF);
        addr = 16'h7FFF;
        #1;
        if (rom !== 24'h1FFFFF) $fatal(1, "Maximum bank");
        addr = 16'h3FFF;
        #1;
        if (rom !== 24'h003FFF) $fatal(1, "Fixed bank");
        write_reg(16'h1FFF, 8'h0A);
        for (int i = 0; i < 4; i++) begin
            write_reg(16'h4000, 8'(i));
            if (!ram_enabled || ram_bank !== 2'(i)) $fatal(1, "RAM bank %0d", i);
        end
        ram_present = 0;
        #1;
        if (ram_enabled) $fatal(1, "Cart without RAM exposed RAM");
        ram_present = 1;
        check_clock(8'h04, 8'hFF);
        write_clock(8'h0C, 8'h41);
        write_clock(8'h0B, 8'hFF);
        write_clock(8'h0A, 8'd23);
        write_clock(8'h09, 8'd59);
        write_clock(8'h08, 8'd59);
        latch_clock();
        repeat (32) @(negedge clk);
        latch_clock();
        check_clock(8'h08, 8'd59);
        check_clock(8'h0C, 8'h41);
        write_clock(8'h0C, 8'h01);
        repeat (16) @(negedge clk);
        write_reg(16'h6000, 1);
        check_clock(8'h08, 8'd59);
        write_clock(8'h0C, 8'hC0);
        latch_clock();
        check_clock(8'h08, 8'd0);
        check_clock(8'h09, 8'd0);
        check_clock(8'h0A, 8'd0);
        check_clock(8'h0B, 8'd0);
        check_clock(8'h0C, 8'hC0);
        timer_present = 0;
        check_clock(8'h08, 8'hFF);
        timer_present = 1;
        write_reg(16'h0000, 0);
        check_clock(8'h08, 8'hFF);
        $display("PASS: MBC3 ROM/RAM mapping and RTC latch, halt and rollover");
        $finish;
    end
endmodule
