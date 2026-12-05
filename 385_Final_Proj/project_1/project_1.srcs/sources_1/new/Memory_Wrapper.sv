`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 11/14/2026 06:19:52 PM
// Design Name: 
// Module Name: Memory_Wrapper
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


module Memory_Wrapper #(
    parameter bit USE_EXTERNAL_CARTRIDGE = 1'b0,
    parameter bit USE_MBC5 = 1'b0
) (
    input logic rst_n_i,
    input logic cpu_clk_i,
    input logic ppu_clk_i,
    input logic [15:0] addr_o,
    input logic [15:0] ppu_addr_o,
    // CPU/PPU integration: explicit Port A read request from gb_ppu.
    input logic ppu_rd_i,
    input  logic [7:0]  data_i, //data_o from CPU
    output logic [7:0]  data_o, //Memory Wrapper Specific Databus, needs to be muxed in higher level to drive CPU bus
    output logic [7:0]  ppu_data_o, //Memory Wrapper Specific Databus, needs to be muxed in higher level to drive CPU bus
    input logic  rd_o,
    input logic  wr_o,
    input logic mreq_i,
    // Active-low Game Boy button bitmap supplied by the USB input path:
    // {Start, Select, B, A, Down, Up, Left, Right}.
    input logic [7:0] buttons_pressed_low,
    input logic [7:0] cartridge_data_i,
    input logic       cartridge_ready_i,
    output logic      cartridge_read_o,
    output logic [23:0] cartridge_addr_o,
    output logic ddr3_r_o
 );
 logic oam_ena, vram_ena, wram_ena, IO_ena, HRAM_ena, IE_ena, DDR3_ena, PPU_ena;
 logic [7:0] oam_out, vram_out, wram_out, DDR3_out, Test_ROM_out, PPU_o;
 logic ppu_data_valid;
 logic [7:0] HRAM [127];
 logic [7:0] IE;
 logic [7:0] IO [128];
 logic test_rom_ready;
 logic mbc5_rom_read;
 logic [23:0] mbc5_rom_addr;
 logic unused_mbc5_ram_read, unused_mbc5_ram_write;
 logic [16:0] unused_mbc5_ram_addr;
 logic [7:0] unused_mbc5_ram_wdata;
 logic unused_mbc5_ram_enabled;
 logic [8:0] unused_mbc5_rom_bank;
 logic [3:0] unused_mbc5_ram_bank;

 assign cartridge_read_o = USE_EXTERNAL_CARTRIDGE &&
                           (USE_MBC5 ? mbc5_rom_read
                                     : (rst_n_i && DDR3_ena && mreq_i && rd_o));
 assign cartridge_addr_o = USE_MBC5 ? mbc5_rom_addr : {8'h00, addr_o};
 assign ddr3_r_o = USE_EXTERNAL_CARTRIDGE
                   ? (cartridge_read_o && cartridge_ready_i)
                   : test_rom_ready;
 always_comb //CPU ADDR + Enable Signals
 begin
    oam_ena = 1'b0;
    vram_ena = 1'b0;
    wram_ena = 1'b0;
    IO_ena = 1'b0;
    HRAM_ena = 1'b0;
    IE_ena = 1'b0;
    data_o = 8'b0;
    DDR3_ena = 1'b0;
    if(16'h0000 <= addr_o && addr_o <= 16'h7FFF)
    begin
        //Put DDR3_ena high
        DDR3_ena = 1'b1;
        // A synchronous BRAM holds its output after the read edge. Keep that
        // byte on the CPU data bus through the following decode phase; the
        // T80 still consumes DInst after RD has deasserted.
        data_o = USE_EXTERNAL_CARTRIDGE ? cartridge_data_i : Test_ROM_out;
    end
    else if(16'h8000 <= addr_o && 16'h9FFF >= addr_o)
    begin
        vram_ena = 1'b1;
        data_o = vram_out;
    end
    else if(16'hC000 <= addr_o && 16'hDFFF >= addr_o)
    begin
        wram_ena = 1'b1;
        data_o = wram_out;
    end
    else if(16'hFE00 <= addr_o && 16'hFE9F >= addr_o)
    begin
        oam_ena = 1'b1;
        data_o = oam_out;
    end
    else if(16'hFF00 <= addr_o && 16'hFF7F >= addr_o)
    begin
        IO_ena = 1'b1;
        if(mreq_i && rd_o)
        begin
            if(addr_o == 16'hFF00)
            begin
                // P15/P14 are active-low row selects. The input rows are
                // active-low too, so AND combines them when both are selected.
                case (IO[7'h00][5:4])
                    2'b01: data_o = {4'b1101, buttons_pressed_low[7:4]};
                    2'b10: data_o = {4'b1110, buttons_pressed_low[3:0]};
                    2'b00: data_o = {4'b1100,
                                     buttons_pressed_low[7:4] &
                                     buttons_pressed_low[3:0]};
                    default: data_o = 8'hFF;
                endcase
            end
            else
            begin
                data_o = IO[addr_o[6:0]];
            end
        end
    end
    else if(16'hFF80 <= addr_o && 16'hFFFE >= addr_o)
    begin
        HRAM_ena = 1'b1;
        if(mreq_i && rd_o)
            data_o = HRAM[addr_o[6:0]];
    end
    else if(addr_o == 16'hFFFF)
    begin
        IE_ena = 1'b1; 
        if(mreq_i && rd_o)
            data_o = IE;
    end
 end
 
 always_comb //NON CPU addr + enable
 begin
    PPU_ena = 1'b0;
    ppu_data_o = ppu_data_valid ? PPU_o : 8'b0;
    if(ppu_rd_i && 16'h8000 <= ppu_addr_o && 16'h9FFF >= ppu_addr_o)
    begin
        PPU_ena = 1'b1;
    end
 end

 // CPU/PPU integration: align the data-valid window with the configured
 // one-clock Port A BRAM latency.
 always_ff @(posedge ppu_clk_i)
 begin
    if(~rst_n_i)
        ppu_data_valid <= 1'b0;
    else
        ppu_data_valid <= PPU_ena;
 end

 always_ff @(posedge cpu_clk_i)
 begin
    if(~rst_n_i)
    begin
    test_rom_ready <= 1'b0;
    IO[7'h00][5:4] <= 2'b11;
    end
    else
    begin
        // Test_ROM has READ_LATENCY_B=1. Its data and this registered ready
        // therefore become valid together after the request's rising edge.
        // Adding another ready stage makes the T80 leave some read phases
        // before it can accept the opcode.
        test_rom_ready <= DDR3_ena && mreq_i && rd_o;
        if(IO_ena)
        begin
            if(addr_o == 16'hFF00 && mreq_i && wr_o)
                begin
                    // Only the two row-select bits are writable in JOYP.
                    IO[7'h00][5:4] <= data_i[5:4];
                end
            else if(mreq_i && wr_o)
            begin
                IO[addr_o[6:0]] <= data_i;
            end
        end
        else if(HRAM_ena)
        begin
            if(mreq_i && wr_o)
            begin
                HRAM[addr_o[6:0]] <= data_i;
            end
        end
        else if(IE_ena)
        begin
            if(mreq_i && wr_o)
            begin
                IE <= data_i;
            end
        end
    end
 end

 gb_mbc5_mapper mbc5_mapper (
    .clk_i          (cpu_clk_i),
    .rst_n_i        (rst_n_i),
    .mreq_i         (mreq_i),
    .rd_i           (rd_o),
    .wr_i           (wr_o),
    .cpu_addr_i     (addr_o),
    .cpu_wdata_i    (data_i),
    .rom_read_o     (mbc5_rom_read),
    .rom_addr_o     (mbc5_rom_addr),
    .ram_read_o     (unused_mbc5_ram_read),
    .ram_write_o    (unused_mbc5_ram_write),
    .ram_addr_o     (unused_mbc5_ram_addr),
    .ram_wdata_o    (unused_mbc5_ram_wdata),
    .ram_enabled_o  (unused_mbc5_ram_enabled),
    .rom_bank_o     (unused_mbc5_rom_bank),
    .ram_bank_o     (unused_mbc5_ram_bank)
 );

OAM OAM_0 (
  .clka(1'b0/*tbd*/),    // input wire clka
  .ena(1'b0/*tbd*/),      // input wire ena
  .wea(1'b0/*tbd*/),      // input wire [0 : 0] wea
  .addra(8'b0/*tbd*/),  // input wire [7 : 0] addra
  .dina(8'b0/*tbd*/),    // input wire [7 : 0] dina
  .douta(/*tbd*/),  // output wire [7 : 0] douta
  .clkb(cpu_clk_i),    // input wire clkb
  .enb(oam_ena && (mreq_i && (rd_o | wr_o))),      // input wire enb
  .web(oam_ena && (mreq_i && wr_o)),      // input wire [0 : 0] web
  .addrb(addr_o[7:0]),  // input wire [7 : 0] addrb
  .dinb(data_i),    // input wire [7 : 0] dinb
  .doutb(oam_out)  // output wire [7 : 0] doutb
);

VRAM VRAM_0 (
  .clka(ppu_clk_i),    // input wire clka
  .ena(PPU_ena),      // input wire ena
  .wea(1'b0/*tbd*/),      // input wire [0 : 0] wea
  .addra(ppu_addr_o[13:0]),  // input wire [13 : 0] addra
  .dina(8'b0/*tbd*/),    // input wire [7 : 0] dina
  .douta(PPU_o),  // output wire [7 : 0] douta
  .clkb(cpu_clk_i),    // input wire clkb
  .enb(vram_ena && (mreq_i && (rd_o | wr_o))),      // input wire enb
  .web(vram_ena && (mreq_i && wr_o)),      // input wire [0 : 0] web
  .addrb(addr_o[13:0]),  // input wire [13 : 0] addrb
  .dinb(data_i),    // input wire [7 : 0] dinb
  .doutb(vram_out)  // output wire [7 : 0] doutb
);

WRAM WRAM_0 (
  .clka(1'b0/*tbd*/),    // input wire clka
  .ena(1'b0/*tbd*/),      // input wire ena
  .wea(1'b0/*tbd*/),      // input wire [0 : 0] wea
  .addra(15'b0/*tbd*/),  // input wire [14 : 0] addra
  .dina(8'b0/*tbd*/),    // input wire [7 : 0] dina
  .douta(/*tbd*/),  // output wire [7 : 0] douta
  .clkb(cpu_clk_i),    // input wire clkb
  .enb(wram_ena && (mreq_i && (rd_o | wr_o))),      // input wire enb
  .web(wram_ena && (mreq_i && wr_o)),      // input wire [0 : 0] web
  .addrb(addr_o[14:0]),  // input wire [14 : 0] addrb
  .dinb(data_i),    // input wire [7 : 0] dinb
  .doutb(wram_out)  // output wire [7 : 0] doutb
);

Test_ROM Test_ROM_0 (
  .clka(1'b0/*tbd*/),    // input wire clka
  .ena(1'b0/*tbd*/),      // input wire ena
  .wea(1'b0/*tbd*/),      // input wire [0 : 0] wea
  .addra(8'b0/*tbd*/),  // input wire [7 : 0] addra
  .dina(8'b0/*tbd*/),    // input wire [7 : 0] dina
  .douta(/*tbd*/),  // output wire [7 : 0] douta
  .clkb(cpu_clk_i),    // input wire clkb
  .enb(!USE_EXTERNAL_CARTRIDGE && DDR3_ena && (mreq_i && (rd_o))),      // input wire enb
  .web(1'b0),      // input wire [0 : 0] web
  .addrb(addr_o[7:0]),  // input wire [7 : 0] addrb
  .dinb(data_i),    // input wire [7 : 0] dinb
  .doutb(Test_ROM_out)  // output wire [7 : 0] doutb
);

endmodule
