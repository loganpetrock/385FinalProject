`timescale 1ns / 1ps

// MBC5 address translator used by 1 MiB Zelda/Mario test images and by
// cartridges up to the MBC5 limit of 8 MiB ROM and 128 KiB external RAM.
module gb_mbc5_mapper (
    input  logic        clk_i,
    input  logic        rst_n_i,
    input  logic        mreq_i,
    input  logic        rd_i,
    input  logic        wr_i,
    input  logic [15:0] cpu_addr_i,
    input  logic [7:0]  cpu_wdata_i,

    output logic        rom_read_o,
    output logic [23:0] rom_addr_o,
    output logic        ram_read_o,
    output logic        ram_write_o,
    output logic [16:0] ram_addr_o,
    output logic [7:0]  ram_wdata_o,
    output logic        ram_enabled_o,
    output logic [8:0]  rom_bank_o,
    output logic [3:0]  ram_bank_o
);
    logic [8:0] rom_bank;
    logic [3:0] ram_bank;
    logic ram_enabled;

    assign rom_read_o = rst_n_i && mreq_i && rd_i &&
                        (cpu_addr_i <= 16'h7FFF);
    assign rom_addr_o = (cpu_addr_i < 16'h4000)
                        ? {10'b0, cpu_addr_i[13:0]}
                        : {1'b0, rom_bank, cpu_addr_i[13:0]};

    assign ram_read_o = rst_n_i && ram_enabled && mreq_i && rd_i &&
                        (cpu_addr_i >= 16'hA000) &&
                        (cpu_addr_i <= 16'hBFFF);
    assign ram_write_o = rst_n_i && ram_enabled && mreq_i && wr_i &&
                         (cpu_addr_i >= 16'hA000) &&
                         (cpu_addr_i <= 16'hBFFF);
    assign ram_addr_o = {ram_bank, cpu_addr_i[12:0]};
    assign ram_wdata_o = cpu_wdata_i;
    assign ram_enabled_o = ram_enabled;
    assign rom_bank_o = rom_bank;
    assign ram_bank_o = ram_bank;

    always_ff @(posedge clk_i) begin
        if (!rst_n_i) begin
            rom_bank <= 9'd1;
            ram_bank <= 4'd0;
            ram_enabled <= 1'b0;
        end else if (mreq_i && wr_i) begin
            if (cpu_addr_i <= 16'h1FFF)
                ram_enabled <= (cpu_wdata_i[3:0] == 4'hA);
            else if (cpu_addr_i <= 16'h2FFF)
                rom_bank[7:0] <= cpu_wdata_i;
            else if (cpu_addr_i <= 16'h3FFF)
                rom_bank[8] <= cpu_wdata_i[0];
            else if (cpu_addr_i <= 16'h5FFF)
                ram_bank <= cpu_wdata_i[3:0];
        end
    end
endmodule
