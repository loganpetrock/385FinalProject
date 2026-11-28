`timescale 1ns / 1ps

module tb_gb_ppu_vram;
    logic clk = 1'b0;
    logic read_en = 1'b0, write_en = 1'b0;
    logic [13:0] read_addr = '0, write_addr = '0;
    logic [7:0] read_data, write_data = '0;

    always #5 clk = ~clk;

    VRAM vram (
        .clka(clk), .ena(read_en), .wea(1'b0), .addra(read_addr),
        .dina(8'b0), .douta(read_data),
        .clkb(clk), .enb(write_en), .web(write_en), .addrb(write_addr),
        .dinb(write_data), .doutb()
    );

    task automatic write_byte(input logic [13:0] addr, input logic [7:0] data);
        @(negedge clk);
        write_en = 1'b1;
        write_addr = addr;
        write_data = data;
        @(negedge clk);
        write_en = 1'b0;
    endtask

    task automatic expect_byte(input logic [7:0] expected);
        if (read_data !== expected)
            $fatal(1, "VRAM: expected %02h, got %02h at time %0t", expected, read_data, $time);
    endtask

    initial begin
        write_byte(14'h1800, 8'hA4);
        write_byte(14'h0A40, 8'h55);
        write_byte(14'h0A41, 8'h33);

        read_addr = 14'h1800;
        read_en = 1'b1;
        @(posedge clk);
        #1;
        expect_byte(8'hA4);

        @(negedge clk);
        read_addr = 14'h0A40;
        #1;
        expect_byte(8'hA4); // The address alone must not change the output.
        @(posedge clk);
        #1;
        expect_byte(8'h55);

        @(negedge clk);
        read_en = 1'b0;
        read_addr = 14'h0A41;
        @(posedge clk);
        #1;
        expect_byte(8'h55); // A disabled port holds the previous output.

        @(negedge clk);
        read_en = 1'b1;
        @(posedge clk);
        #1;
        expect_byte(8'h33);

        $display("PASS: PPU VRAM port reads on the clock edge and holds when disabled");
        $finish;
    end

    initial begin
        #1000;
        $fatal(1, "VRAM test timed out");
    end
endmodule
