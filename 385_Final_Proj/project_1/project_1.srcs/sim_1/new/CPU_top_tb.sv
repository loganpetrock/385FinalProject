`timescale 1ns / 1ps

// Integration test for CPU_top and the small ROM image in test_program.coe.
// This uses the hierarchical internal bus signals already present in CPU_top.
// Run with the Vivado-generated Test_ROM simulation model and the GBse sources.
module CPU_top_tb;
    logic clk_i = 1'b0;
    logic rst_n_i = 1'b0;
    logic [7:0] ppu_data_o;

    CPU_top dut (
        .clk_i               (clk_i),
        .rst_n_i             (rst_n_i),
        .buttons_pressed_low (8'hFF),
        .ppu_clk_i           (clk_i),
        // CPU/PPU integration: this CPU-only regression leaves Port A idle.
        .ppu_rd_i            (1'b0),
        .ppu_addr_o          (16'h8000),
        .ppu_data_o          (ppu_data_o)
    );

    always #5 clk_i = ~clk_i;

    logic [10:0] rom_bytes_seen = '0;
    logic        wram_write_seen = 1'b0;
    logic        wram_readback_seen = 1'b0;
    logic        stall_seen = 1'b0;
    logic        resume_seen = 1'b0;
    logic        loop_seen = 1'b0;
    logic        stall_active = 1'b0;

    logic [15:0] stalled_addr;
    logic [7:0]  stalled_cpu_data;
    logic        stalled_mreq;
    logic        stalled_rd;
    logic        stalled_wr;
    logic        stalled_iorq;

    logic        previous_rom_read_valid = 1'b0;
    logic [15:0] previous_rom_address;
    logic [15:0] expected_next_rom_address = 16'h0000;
    logic        current_fetch_stalled = 1'b0;
    integer     cycles = 0;

    function automatic logic [7:0] expected_rom_byte(input logic [15:0] address);
        case (address)
            16'h0000: expected_rom_byte = 8'h3E; // LD A,$42
            16'h0001: expected_rom_byte = 8'h42;
            16'h0002: expected_rom_byte = 8'hEA; // LD ($C000),A
            16'h0003: expected_rom_byte = 8'h00;
            16'h0004: expected_rom_byte = 8'hC0;
            16'h0005: expected_rom_byte = 8'hFA; // LD A,($C000)
            16'h0006: expected_rom_byte = 8'h00;
            16'h0007: expected_rom_byte = 8'hC0;
            16'h0008: expected_rom_byte = 8'h47; // LD B,A
            16'h0009: expected_rom_byte = 8'h18; // JR -2, loop at $0009
            16'h000A: expected_rom_byte = 8'hFE;
            default: expected_rom_byte = 8'h00; // NOP padding
        endcase
    endfunction

    // Check data presented to the CPU at the active clock edge. WAIT_n must
    // already be high for the core to accept this read cycle.
    always @(posedge clk_i) begin
        cycles = cycles + 1;
        if (rst_n_i) begin
            if (dut.mreq_o === 1'b1 && dut.rd_o === 1'b1 &&
                dut.addr_o <= 16'h7FFF && dut.wait_n_i === 1'b0) begin
                current_fetch_stalled = 1'b1;
            end

            if (dut.mreq_o === 1'b1 && dut.rd_o === 1'b1 &&
                dut.addr_o <= 16'h7FFF && dut.wait_n_i === 1'b1) begin
                if (dut.data_i !== expected_rom_byte(dut.addr_o)) begin
                    $fatal(1, "ROM data mismatch at CPU address %04h: got %02h expected %02h",
                           dut.addr_o, dut.data_i,
                           expected_rom_byte(dut.addr_o));
                end

                if (dut.addr_o[7:0] <= 8'h0A)
                    rom_bytes_seen[dut.addr_o[3:0]] = 1'b1;

                // Ignore repeated samples of the same held bus cycle, but
                // check every new accepted ROM address in program order.
                if (!previous_rom_read_valid ||
                    previous_rom_address != dut.addr_o) begin
                    if (!current_fetch_stalled) begin
                        $fatal(1, "ROM fetch at %04h was accepted without a WAIT_n stall",
                               dut.addr_o);
                    end
                    if (dut.addr_o !== expected_next_rom_address) begin
                        $fatal(1, "Unexpected ROM fetch address %04h; expected %04h",
                               dut.addr_o, expected_next_rom_address);
                    end
                    if (previous_rom_read_valid &&
                        previous_rom_address == 16'h000A &&
                        dut.addr_o == 16'h0009)
                        loop_seen = 1'b1;

                    previous_rom_address = dut.addr_o;
                    previous_rom_read_valid = 1'b1;
                    current_fetch_stalled = 1'b0;
                    if (dut.addr_o == 16'h000A)
                        expected_next_rom_address = 16'h0009;
                    else
                        expected_next_rom_address = dut.addr_o + 16'h0001;
                end
                if (dut.ddr3_r_o === 1'b1)
                    resume_seen = 1'b1;
            end

            // Internal WRAM must not assert WAIT_n low.
            if ((dut.mreq_o === 1'b1) &&
                (dut.addr_o >= 16'hC000) && (dut.addr_o <= 16'hDFFF) &&
                (dut.wait_n_i !== 1'b1)) begin
                $fatal(1, "Unexpected WAIT_n stall on internal WRAM at %04h",
                       dut.addr_o);
            end

            if (dut.mreq_o === 1'b1 && dut.wr_o === 1'b1 &&
                dut.addr_o == 16'hC000) begin
                if (dut.data_o !== 8'h42)
                    $fatal(1, "WRAM write data was %02h, expected 42", dut.data_o);
                wram_write_seen = 1'b1;
            end

            if (dut.mreq_o === 1'b1 && dut.rd_o === 1'b1 &&
                dut.addr_o == 16'hC000 && dut.data_i === 8'h42)
                wram_readback_seen = 1'b1;
        end
    end

    // While WAIT_n is low, the CPU must hold its address/control/write-data
    // bus steady. The memory's read-data input is intentionally excluded:
    // it may change as the ROM response arrives.
    always @(negedge clk_i) begin
        if (rst_n_i && dut.wait_n_i === 1'b0 && dut.mreq_o === 1'b1 &&
            dut.rd_o === 1'b1 && dut.addr_o <= 16'h7FFF) begin
            stall_seen = 1'b1;
            if (!stall_active) begin
                stalled_addr      = dut.addr_o;
                stalled_cpu_data  = dut.data_o;
                stalled_mreq      = dut.mreq_o;
                stalled_rd         = dut.rd_o;
                stalled_wr         = dut.wr_o;
                stalled_iorq       = dut.iorq_o;
                stall_active       = 1'b1;
            end else if (dut.addr_o !== stalled_addr ||
                         dut.data_o !== stalled_cpu_data ||
                         dut.mreq_o !== stalled_mreq ||
                         dut.rd_o !== stalled_rd ||
                         dut.wr_o !== stalled_wr ||
                         dut.iorq_o !== stalled_iorq) begin
                $fatal(1, "CPU address/control/write-data changed during WAIT_n stall");
            end
        end else begin
            stall_active = 1'b0;
        end
    end

    initial begin
        repeat (5) @(posedge clk_i);
        #1;
        if (dut.ddr3_r_o !== 1'b0)
            $fatal(1, "ROM-ready signal was not cleared during reset");
        if (dut.wait_n_i !== 1'b1)
            $fatal(1, "WAIT_n was not inactive during reset");
        @(negedge clk_i);
        rst_n_i = 1'b1;

        // Wait for program execution through the loop, with a hard timeout.
        repeat (2000) begin
            @(posedge clk_i);
            if (wram_write_seen && wram_readback_seen && loop_seen && stall_seen)
                break;
        end

        if (!wram_write_seen)
            $fatal(1, "Timeout: CPU never wrote 42 to WRAM address C000");
        if (!wram_readback_seen)
            $fatal(1, "Timeout: CPU did not read 42 back from WRAM address C000");
        if (rom_bytes_seen !== 11'h7FF)
            $fatal(1, "Not all 11 program bytes were fetched; seen mask=%03h",
                   rom_bytes_seen);
        if (!stall_seen)
            $fatal(1, "No ROM WAIT_n stall was observed");
        if (!resume_seen)
            $fatal(1, "No ROM read was accepted after ready asserted");
        if (!loop_seen)
            $fatal(1, "CPU did not fetch the loop instruction again");

        $display("PASS: ROM bytes, ROM stall/resume, WRAM write/readback, and loop observed (%0d cycles)", cycles);
        $finish;
    end
endmodule
