`timescale 1ns / 1ps

module tb_gb_ppu_scanline;
    logic clk = 0;
    always #5 clk = !clk;

    logic rst_n = 0, reg_wr = 0;
    logic [1:0] clock_div = 0;
    always @(posedge clk) clock_div <= clock_div + 1'b1;

    logic [6:0] reg_addr = 0;
    logic [7:0] reg_wdata = 0, reg_rdata;
    logic vram_rd, vram_blocked, oam_blocked, pixel_we;
    logic [13:0] vram_addr;
    logic [7:0] vram_data = 0;
    logic [14:0] pixel_addr, pixel_color;

    gb_ppu_gbc dut (
        .clk_i(clk), .rst_n_i(rst_n), .ppu_ce_i(&clock_div), .cpu_ce_i(1'b1), .cgb_mode_i(1'b1),
        .reg_wr_i(reg_wr), .reg_addr_i(reg_addr), .reg_wdata_i(reg_wdata),
        .reg_rdata_o(reg_rdata), .vram_rd_o(vram_rd), .vram_addr_o(vram_addr),
        .vram_rdata_i(vram_data), .oam_rd_o(), .oam_addr_o(), .oam_rdata_i(8'b0),
        .ppu_we_o(pixel_we), .ppu_addr_o(pixel_addr), .ppu_color_o(pixel_color),
        .row_done_o(), .frame_done_o(), .vblank_irq_o(), .stat_irq_o(),
        .hblank_pulse_o(), .in_hblank_o(), .cpu_vram_blocked_o(vram_blocked),
        .cpu_oam_blocked_o(oam_blocked)
    );

    // All tiles in column zero are white. Other columns are black.
    always @(posedge clk) begin
        if (vram_rd) begin
            if (vram_addr[13])
                vram_data <= 8'd0;
            else if (vram_addr >= 14'h1800)
                vram_data <= (vram_addr[4:0] == 0) ? 8'd0 : 8'd1;
            else
                vram_data <= vram_addr[4] ? 8'hFF : 8'h00;
        end
    end

    task automatic write_reg(input logic [6:0] addr, input logic [7:0] data);
        @(negedge clk);
        reg_addr = addr;
        reg_wdata = data;
        reg_wr = 1;
        @(negedge clk);
        reg_wr = 0;
    endtask

    int pixels = 0;
    always @(negedge clk) begin
        if (pixel_we && pixel_addr < 320) begin
            if (pixel_addr !== 15'(pixels))
                $fatal(1, "Expected pixel address %0d, got %0d", pixels, pixel_addr);
            if (pixel_color !== (pixels < 8 ? 15'h7FFF : 15'h0000))
                $fatal(1, "Unexpected color at pixel %0d: %h", pixels, pixel_color);
            pixels++;
        end
    end

    initial begin
        repeat (4) @(negedge clk);
        rst_n = 1;
        #1;
        if (vram_blocked || !oam_blocked)
            $fatal(1, "Mode 2 must block CPU OAM only");
        wait (pixel_we && pixel_addr == 15'd3);
        if (!vram_blocked || !oam_blocked)
            $fatal(1, "Mode 3 must block CPU VRAM and OAM");
        // The current line keeps SCX=0. The next starts at column 1.
        write_reg(7'h43, 8'd8);
        write_reg(7'h68, 8'h80);
        write_reg(7'h69, 8'h00);
        if (reg_rdata !== 8'hFF)
            $fatal(1, "Mode 3 palette reads must return FF");
        wait (!vram_blocked);
        if (oam_blocked)
            $fatal(1, "HBlank must allow CPU OAM");
        reg_addr = 7'h68;
        #1;
        if (reg_rdata !== 8'hC1)
            $fatal(1, "Blocked palette write must still advance BGPI");
        reg_addr = 7'h69;
        #1;
        if (dut.bg_cram[0] !== 8'hFF)
            $fatal(1, "Blocked palette write must not change CRAM");
        wait (pixels == 320);
        $display("PASS: scanline scroll stays coherent and LCD access restrictions apply");
        $finish;
    end

    initial begin
        #30000;
        $fatal(1, "Timed out after %0d pixels", pixels);
    end
endmodule
