`timescale 1ns / 1ps

// Minimal post-boot initialization stub mapped over 0x0000-0x00FF until
// the CPU writes a non-zero value to 0xFF50. Leaves the CPU at PC=0x0100 with
// CGB identification A=0x11, F=0x80 (Z=1), BC=0x0000, DE=0xFF56, HL=0x000D,
// SP=0xFFFE, LCDC=0x91, BGP=0xFC, OBP0=0xFF, OBP1=0xFF.
module gb_boot_stub (
    input  logic [7:0] addr_i,
    input  logic       cgb_mode_i,
    output logic [7:0] data_o
);
    always_comb begin
        case (addr_i)
            8'h00: data_o = 8'h31; // LD SP, 0xFFFE
            8'h01: data_o = 8'hFE;
            8'h02: data_o = 8'hFF;
            8'h03: data_o = 8'h3E; // LD A, 0x91 (LCDC)
            8'h04: data_o = 8'h91;
            8'h05: data_o = 8'hE0; // LDH (0x40), A
            8'h06: data_o = 8'h40;
            8'h07: data_o = 8'h3E; // LD A, 0xFC (BGP)
            8'h08: data_o = 8'hFC;
            8'h09: data_o = 8'hE0; // LDH (0x47), A
            8'h0A: data_o = 8'h47;
            8'h0B: data_o = 8'h3E; // LD A, 0xFF (OBP0/OBP1)
            8'h0C: data_o = 8'hFF;
            8'h0D: data_o = 8'hE0; // LDH (0x48), A
            8'h0E: data_o = 8'h48;
            8'h0F: data_o = 8'hE0; // LDH (0x49), A
            8'h10: data_o = 8'h49;
            8'h11: data_o = 8'h21; // LD HL, 0x000D
            8'h12: data_o = cgb_mode_i ? 8'h0D : 8'h4D;
            8'h13: data_o = cgb_mode_i ? 8'h00 : 8'h01;
            8'h14: data_o = 8'h11; // LD DE, 0xFF56
            8'h15: data_o = cgb_mode_i ? 8'h56 : 8'hD8;
            8'h16: data_o = cgb_mode_i ? 8'hFF : 8'h00;
            8'h17: data_o = 8'h01; // LD BC, 0x0000
            8'h18: data_o = cgb_mode_i ? 8'h00 : 8'h13;
            8'h19: data_o = 8'h00;
            // DMG: XOR A, SCF, INC A, BIT 0,B -> A=01, F=B0.
            // CGB: XOR A, LD A,0x11 -> A=11, F=80.
            8'h1A: data_o = 8'hAF;
            8'h1B: data_o = cgb_mode_i ? 8'h3E : 8'h37;
            8'h1C: data_o = cgb_mode_i ? 8'h11 : 8'h3C;
            8'h1D: data_o = 8'hC3; // JP 0x00FE
            8'h1E: data_o = cgb_mode_i ? 8'hFE : 8'h20;
            8'h1F: data_o = 8'h00;
            8'h20: data_o = 8'hCB; // BIT 0,B (B=0, preserves carry).
            8'h21: data_o = 8'h40;
            8'h22: data_o = 8'hC3; // JP 0x00FE
            8'h23: data_o = 8'hFE;
            8'h24: data_o = 8'h00;
            8'hFE: data_o = 8'hE0; // LDH (0x50), A -> disables boot ROM, next PC = 0x0100
            8'hFF: data_o = 8'h50;
            default: data_o = 8'h00; // NOP
        endcase
    end
endmodule
