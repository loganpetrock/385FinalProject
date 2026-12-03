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
    integer init_index;

    // Block Memory Generator powers up unused locations at its configured
    // zero fill value. Mirror that behavior so tile 0 is a black background.
    initial begin
        for (init_index = 0; init_index < 16384; init_index = init_index + 1)
            mem[init_index] = 8'h00;
    end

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
`ifdef INTERACTIVE_TEST_ROM
    logic [7:0] interactive_rom [0:255];
    integer interactive_init_index;

    initial begin
        for (interactive_init_index = 0;
             interactive_init_index < 256;
             interactive_init_index = interactive_init_index + 1)
            interactive_rom[interactive_init_index] = 8'h00;
        $readmemh("interactive_test_rom.mem", interactive_rom, 0, 159);
    end
`endif

    function automatic logic [7:0] rom_byte(input logic [7:0] address);
`ifdef INTERACTIVE_TEST_ROM
        rom_byte = interactive_rom[address];
`elsif FOUR_BAR_TEST_ROM
        case (address)
            8'h00: rom_byte = 8'h21; 8'h01: rom_byte = 8'h00;
            8'h02: rom_byte = 8'h80; 8'h03: rom_byte = 8'h06;
            8'h04: rom_byte = 8'h08; 8'h05: rom_byte = 8'h3E;
            8'h06: rom_byte = 8'hFF; 8'h07: rom_byte = 8'h22;
            8'h08: rom_byte = 8'hAF; 8'h09: rom_byte = 8'h22;
            8'h0A: rom_byte = 8'h3E; 8'h0B: rom_byte = 8'hFF;
            8'h0C: rom_byte = 8'h05; 8'h0D: rom_byte = 8'h20;
            8'h0E: rom_byte = 8'hF8; 8'h0F: rom_byte = 8'h21;
            8'h10: rom_byte = 8'h10; 8'h11: rom_byte = 8'h80;
            8'h12: rom_byte = 8'h06; 8'h13: rom_byte = 8'h08;
            8'h14: rom_byte = 8'h3E; 8'h15: rom_byte = 8'h00;
            8'h16: rom_byte = 8'h22; 8'h17: rom_byte = 8'h3E;
            8'h18: rom_byte = 8'hFF; 8'h19: rom_byte = 8'h22;
            8'h1A: rom_byte = 8'hAF; 8'h1B: rom_byte = 8'h05;
            8'h1C: rom_byte = 8'h20; 8'h1D: rom_byte = 8'hF8;
            8'h1E: rom_byte = 8'h21; 8'h1F: rom_byte = 8'h20;
            8'h20: rom_byte = 8'h80; 8'h21: rom_byte = 8'h06;
            8'h22: rom_byte = 8'h08; 8'h23: rom_byte = 8'h3E;
            8'h24: rom_byte = 8'hFF; 8'h25: rom_byte = 8'h22;
            8'h26: rom_byte = 8'h22; 8'h27: rom_byte = 8'h05;
            8'h28: rom_byte = 8'h20; 8'h29: rom_byte = 8'hFB;
            8'h2A: rom_byte = 8'h21; 8'h2B: rom_byte = 8'h30;
            8'h2C: rom_byte = 8'h80; 8'h2D: rom_byte = 8'hAF;
            8'h2E: rom_byte = 8'h06; 8'h2F: rom_byte = 8'h10;
            8'h30: rom_byte = 8'h22; 8'h31: rom_byte = 8'h05;
            8'h32: rom_byte = 8'h20; 8'h33: rom_byte = 8'hFC;
            8'h34: rom_byte = 8'h21; 8'h35: rom_byte = 8'h00;
            8'h36: rom_byte = 8'h98; 8'h37: rom_byte = 8'h06;
            8'h38: rom_byte = 8'h12; 8'h39: rom_byte = 8'h3E;
            8'h3A: rom_byte = 8'h00; 8'h3B: rom_byte = 8'h22;
            8'h3C: rom_byte = 8'h22; 8'h3D: rom_byte = 8'h22;
            8'h3E: rom_byte = 8'h22; 8'h3F: rom_byte = 8'h22;
            8'h40: rom_byte = 8'h3E; 8'h41: rom_byte = 8'h01;
            8'h42: rom_byte = 8'h22; 8'h43: rom_byte = 8'h22;
            8'h44: rom_byte = 8'h22; 8'h45: rom_byte = 8'h22;
            8'h46: rom_byte = 8'h22; 8'h47: rom_byte = 8'h3E;
            8'h48: rom_byte = 8'h02; 8'h49: rom_byte = 8'h22;
            8'h4A: rom_byte = 8'h22; 8'h4B: rom_byte = 8'h22;
            8'h4C: rom_byte = 8'h22; 8'h4D: rom_byte = 8'h22;
            8'h4E: rom_byte = 8'h3E; 8'h4F: rom_byte = 8'h03;
            8'h50: rom_byte = 8'h22; 8'h51: rom_byte = 8'h22;
            8'h52: rom_byte = 8'h22; 8'h53: rom_byte = 8'h22;
            8'h54: rom_byte = 8'h22; 8'h55: rom_byte = 8'h23;
            8'h56: rom_byte = 8'h23; 8'h57: rom_byte = 8'h23;
            8'h58: rom_byte = 8'h23; 8'h59: rom_byte = 8'h23;
            8'h5A: rom_byte = 8'h23; 8'h5B: rom_byte = 8'h23;
            8'h5C: rom_byte = 8'h23; 8'h5D: rom_byte = 8'h23;
            8'h5E: rom_byte = 8'h23; 8'h5F: rom_byte = 8'h23;
            8'h60: rom_byte = 8'h23; 8'h61: rom_byte = 8'h05;
            8'h62: rom_byte = 8'h20; 8'h63: rom_byte = 8'hD5;
            8'h64: rom_byte = 8'h3E; 8'h65: rom_byte = 8'hA5;
            8'h66: rom_byte = 8'hEA; 8'h67: rom_byte = 8'h00;
            8'h68: rom_byte = 8'hC0; 8'h69: rom_byte = 8'h76;
            default: rom_byte = 8'h00;
        endcase
`else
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
`endif
    endfunction

    always_ff @(posedge clka) if (ena)
        douta <= rom_byte(addra);
    always_ff @(posedge clkb) if (enb)
        doutb <= rom_byte(addrb);
endmodule
