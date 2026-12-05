`timescale 1ns / 1ps

module tb_memory_wrapper_external_cartridge;
    logic clk;
    logic rst_n;
    logic [15:0] cpu_addr;
    logic [7:0] cpu_wdata;
    logic [7:0] cpu_rdata;
    logic cpu_rd;
    logic cpu_wr;
    logic cpu_mreq;
    logic [7:0] cartridge_data;
    logic cartridge_ready;
    logic cartridge_read;
    logic [23:0] cartridge_addr;
    logic cpu_rom_ready;

    Memory_Wrapper #(
        .USE_EXTERNAL_CARTRIDGE(1'b1),
        .USE_MBC5(1'b1)
    ) dut (
        .rst_n_i             (rst_n),
        .cpu_clk_i           (clk),
        .ppu_clk_i           (clk),
        .addr_o              (cpu_addr),
        .ppu_addr_o          (16'h0000),
        .ppu_rd_i            (1'b0),
        .data_i              (cpu_wdata),
        .data_o              (cpu_rdata),
        .ppu_data_o          (),
        .rd_o                (cpu_rd),
        .wr_o                (cpu_wr),
        .mreq_i              (cpu_mreq),
        .buttons_pressed_low (8'hff),
        .cartridge_data_i    (cartridge_data),
        .cartridge_ready_i   (cartridge_ready),
        .cartridge_read_o    (cartridge_read),
        .cartridge_addr_o    (cartridge_addr),
        .ddr3_r_o            (cpu_rom_ready)
    );

    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
    end

    initial begin
        rst_n = 1'b0;
        cpu_addr = 16'h1234;
        cpu_wdata = 8'h00;
        cpu_rd = 1'b1;
        cpu_wr = 1'b0;
        cpu_mreq = 1'b1;
        cartridge_data = 8'ha7;
        cartridge_ready = 1'b1;

        #1;
        assert (!cartridge_read && !cpu_rom_ready)
            else $fatal(1, "reset did not suppress the external cartridge cycle");

        repeat (2) @(posedge clk);
        rst_n = 1'b1;
        #1;
        assert (cartridge_read)
            else $fatal(1, "external cartridge read was not asserted");
        assert (cartridge_addr == 24'h001234)
            else $fatal(1, "external address was %06h", cartridge_addr);
        assert (cpu_rdata == 8'ha7 && cpu_rom_ready)
            else $fatal(1, "external response was not forwarded to the CPU");

        cartridge_ready = 1'b0;
        cartridge_data = 8'h5c;
        #1;
        assert (cartridge_read && !cpu_rom_ready && cpu_rdata == 8'h5c)
            else $fatal(1, "CPU did not remain waiting for the external response");

        cartridge_ready = 1'b1;
        #1;
        assert (cpu_rom_ready && cpu_rdata == 8'h5c)
            else $fatal(1, "completed external response was not forwarded");

        @(negedge clk);
        cpu_addr = 16'h2000;
        cpu_wdata = 8'h03;
        cpu_rd = 1'b0;
        cpu_wr = 1'b1;
        @(negedge clk);
        cpu_addr = 16'h4000;
        cpu_rd = 1'b1;
        cpu_wr = 1'b0;
        #1;
        assert (cartridge_read && cartridge_addr == 24'h00C000)
            else $fatal(1, "MBC5 bank 3 address was %06h", cartridge_addr);

        cpu_addr = 16'h8000;
        #1;
        assert (!cartridge_read && !cpu_rom_ready)
            else $fatal(1, "VRAM access incorrectly requested cartridge data");

        cpu_addr = 16'h4000;
        cpu_rd = 1'b0;
        cpu_wr = 1'b1;
        #1;
        assert (!cartridge_read && !cpu_rom_ready)
            else $fatal(1, "cartridge control write incorrectly became a ROM read");

        cpu_rd = 1'b1;
        cpu_wr = 1'b0;
        cpu_mreq = 1'b0;
        #1;
        assert (!cartridge_read && !cpu_rom_ready)
            else $fatal(1, "inactive MREQ incorrectly requested cartridge data");

        $display("PASS: Memory_Wrapper selects and handshakes the external cartridge path");
        $finish;
    end
endmodule
