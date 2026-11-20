`timescale 1ns / 1ps

// Lightweight behavioral replacements for the four block-memory IPs used by
// Memory_Wrapper. These keep the CPU regression independent of Vivado's large
// generated IP simulation libraries.

module OAM (
    input logic clka, ena, wea,
    input logic [7:0] addra,
    input logic [7:0] dina,
    output logic [7:0] douta,
    input logic clkb, enb, web,
    input logic [7:0] addrb,
    input logic [7:0] dinb,
    output logic [7:0] doutb
);
    logic [7:0] mem [0:255];
    always_ff @(posedge clka) if (ena) begin
        if (wea) mem[addra] <= dina;
        douta <= mem[addra];
    end
    always_ff @(posedge clkb) if (enb) begin
        if (web) mem[addrb] <= dinb;
        doutb <= web ? dinb : mem[addrb];
    end
endmodule

module VRAM (
    input logic clka, ena, wea,
    input logic [13:0] addra,
    input logic [7:0] dina,
    output logic [7:0] douta,
    input logic clkb, enb, web,
    input logic [13:0] addrb,
    input logic [7:0] dinb,
    output logic [7:0] doutb
);
    logic [7:0] mem [0:16383];
    always_ff @(posedge clka) if (ena) begin
        if (wea) mem[addra] <= dina;
        douta <= mem[addra];
    end
    always_ff @(posedge clkb) if (enb) begin
        if (web) mem[addrb] <= dinb;
        doutb <= web ? dinb : mem[addrb];
    end
endmodule

module WRAM (
    input logic clka, ena, wea,
    input logic [14:0] addra,
    input logic [7:0] dina,
    output logic [7:0] douta,
    input logic clkb, enb, web,
    input logic [14:0] addrb,
    input logic [7:0] dinb,
    output logic [7:0] doutb
);
    logic [7:0] mem [0:32767];
    always_ff @(posedge clka) if (ena) begin
        if (wea) mem[addra] <= dina;
        douta <= mem[addra];
    end
    always_ff @(posedge clkb) if (enb) begin
        if (web) mem[addrb] <= dinb;
        doutb <= web ? dinb : mem[addrb];
    end
endmodule

module Test_ROM (
    input logic clka, ena, wea,
    input logic [7:0] addra,
    input logic [7:0] dina,
    output logic [7:0] douta,
    input logic clkb, enb, web,
    input logic [7:0] addrb,
    input logic [7:0] dinb,
    output logic [7:0] doutb
);
    function automatic logic [7:0] rom_byte(input logic [7:0] address);
        case (address)
            8'h00: rom_byte = 8'h3E; // LD A,$42
            8'h01: rom_byte = 8'h42;
            8'h02: rom_byte = 8'hEA; // LD ($C000),A
            8'h03: rom_byte = 8'h00;
            8'h04: rom_byte = 8'hC0;
            8'h05: rom_byte = 8'hFA; // LD A,($C000)
            8'h06: rom_byte = 8'h00;
            8'h07: rom_byte = 8'hC0;
            8'h08: rom_byte = 8'h47; // LD B,A
            8'h09: rom_byte = 8'h18; // JR -2
            8'h0A: rom_byte = 8'hFE;
            default: rom_byte = 8'h00;
        endcase
    endfunction

    always_ff @(posedge clka) if (ena)
        douta <= rom_byte(addra);
    always_ff @(posedge clkb) if (enb)
        doutb <= rom_byte(addrb);
endmodule
