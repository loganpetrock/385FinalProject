`timescale 1ns / 1ps

// Standard MBC1 wiring. Large ROM cartridges use the upper bank bits for
// ROM addressing, while smaller cartridges can use them to bank RAM.
module gb_mbc1_mapper (
    input logic clk_i, rst_n_i, wr_i, has_ram_i,
    input logic [2:0] rom_size_i, // Header codes 0 to 6 (32 KiB to 2 MiB)
    input logic [7:0] ram_size_i,
    input logic [15:0] addr_i,
    input logic [7:0] wdata_i,
    output logic [23:0] rom_addr_o,
    output logic [14:0] ram_addr_o,
    output logic ram_enabled_o
);
    logic ram_enable, banking_mode;
    logic [4:0] low_bank;
    logic [1:0] upper_bank;

    wire [4:0] switch_bank = low_bank == 0 ? 5'd1 : low_bank;
    wire [6:0] rom_mask = 7'h7F >> (3'd6 - rom_size_i);
    wire [6:0] rom_bank = (addr_i[14] ? {upper_bank, switch_bank} :
                          banking_mode ? {upper_bank, 5'd0} : 7'd0) & rom_mask;
    wire [1:0] ram_bank = banking_mode && rom_size_i < 3'd5 && ram_size_i == 8'h03 ?
                          upper_bank : 2'd0;
    wire [12:0] ram_offset = ram_size_i == 8'h01 ? {2'b00, addr_i[10:0]} : addr_i[12:0];

    assign rom_addr_o = {3'd0, rom_bank, addr_i[13:0]};
    assign ram_addr_o = {ram_bank, ram_offset};
    assign ram_enabled_o = ram_enable && has_ram_i && ram_size_i != 0;

    always_ff @(posedge clk_i) begin
        if (!rst_n_i) begin
            ram_enable <= 0;
            low_bank <= 0;
            upper_bank <= 0;
            banking_mode <= 0;
        end else if (wr_i && !addr_i[15]) begin
            case (addr_i[14:13])
                0: ram_enable <= wdata_i[3:0] == 4'hA;
                1: low_bank <= wdata_i[4:0];
                2: upper_bank <= wdata_i[1:0];
                3: banking_mode <= wdata_i[0];
            endcase
        end
    end
endmodule
