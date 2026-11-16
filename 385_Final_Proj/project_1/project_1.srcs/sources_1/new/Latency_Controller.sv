`timescale 1ns / 1ps

// Generates the active-low WAIT input for the T80/SM83 core.
//
// Contract: ddr_ready_i must describe the response for the current cartridge
// ROM read. The external DDR3 bridge is responsible for request generation,
// clock-domain crossing, and holding read data stable when ready is asserted.
module Latency_Controller (
    input  logic [15:0] addr_i,
    input  logic        rst_n_i,
    input  logic        mreq_i,
    input  logic        rd_i,
    input  logic        ddr_ready_i,
    output logic        wait_n_o
);

    logic cartridge_rom_read;

    always_comb begin
        // 0x0000-0x7FFF is the cartridge ROM window. Qualifying the address
        // with MREQ and RD prevents an idle address or an MBC control write
        // from unnecessarily freezing the CPU.
        cartridge_rom_read = mreq_i && rd_i && (addr_i <= 16'h7FFF);

        // WAIT_n must be valid before the edge on which T80 examines it.
        // Registering this result on that same edge would stall one cycle late.
        if (!rst_n_i)
            wait_n_o = 1'b1;
        else
            wait_n_o = !(cartridge_rom_read && !ddr_ready_i);
    end

endmodule
