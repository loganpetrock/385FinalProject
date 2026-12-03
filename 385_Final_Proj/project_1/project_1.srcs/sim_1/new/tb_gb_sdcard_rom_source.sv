`timescale 1ns / 1ps

// Behavioral stand-in for the course VHDL controller. It models initialization
// and two 512-byte SDHC reads using the same four-phase byte handshake.
module SdCardCtrl (
    input logic clk_i, reset_i, rd_i, wr_i, continue_i,
    input logic [31:0] addr_i,
    input logic [7:0] data_i,
    output logic [7:0] data_o,
    output logic busy_o,
    input logic hndShk_i,
    output logic hndShk_o,
    output logic [15:0] error_o,
    output logic cs_bo, sclk_o, mosi_o,
    input logic miso_i
);
    integer init_cycles;
    integer sector_byte;
    logic reading;

    assign error_o = 16'h0000;
    assign cs_bo = !reading;
    assign sclk_o = clk_i && reading;
    assign mosi_o = 1'b1;

    always_ff @(posedge clk_i) begin
        if (reset_i) begin
            init_cycles <= 0;
            sector_byte <= 0;
            reading <= 1'b0;
            busy_o <= 1'b1;
            hndShk_o <= 1'b0;
            data_o <= 8'h00;
        end else if (init_cycles < 4) begin
            init_cycles <= init_cycles + 1;
            busy_o <= (init_cycles != 3);
        end else if (!reading && rd_i) begin
            reading <= 1'b1;
            busy_o <= 1'b1;
            sector_byte <= 0;
            hndShk_o <= 1'b0;
        end else if (reading) begin
            if (!hndShk_o) begin
                data_o <= (addr_i * 512 + sector_byte) & 8'hff;
                hndShk_o <= 1'b1;
            end else if (hndShk_i) begin
                hndShk_o <= 1'b0;
                if (sector_byte == 511) begin
                    reading <= 1'b0;
                    busy_o <= 1'b0;
                end else begin
                    sector_byte <= sector_byte + 1;
                end
            end
        end
    end
endmodule

module tb_gb_sdcard_rom_source;
    logic clk, rst, calibrated;
    logic load_start, byte_valid, byte_ready, byte_last;
    logic [7:0] byte_data;
    logic source_done, source_error;
    logic [15:0] error_code;
    logic [31:0] accepted;
    logic [7:0] ready_pattern;

    gb_sdcard_rom_source #(.ROM_BYTES(1024)) dut (
        .ui_clk_i(clk), .ui_rst_i(rst),
        .init_calib_complete_i(calibrated),
        .load_start_o(load_start), .load_byte_valid_o(byte_valid),
        .load_byte_ready_i(byte_ready), .load_byte_o(byte_data),
        .load_byte_last_o(byte_last), .source_done_o(source_done),
        .source_error_o(source_error), .source_error_code_o(error_code),
        .sd_cs_n_o(), .sd_sclk_o(), .sd_mosi_o(), .sd_miso_i(1'b1)
    );

    initial begin clk = 1'b0; forever #3 clk = ~clk; end
    assign byte_ready = ready_pattern[0] | ready_pattern[3];

    always_ff @(posedge clk) begin
        if (rst) begin
            ready_pattern <= 8'b10110110;
            accepted <= 0;
        end else begin
            ready_pattern <= {ready_pattern[6:0], ready_pattern[7]};
            if (byte_valid && byte_ready) begin
                assert (byte_data == accepted[7:0])
                    else $fatal(1, "byte %0d was %02h", accepted, byte_data);
                assert (byte_last == (accepted == 1023))
                    else $fatal(1, "last marker mismatch at byte %0d", accepted);
                accepted <= accepted + 1;
            end
        end
    end

    integer start_pulses;
    always_ff @(posedge clk) begin
        if (rst)
            start_pulses <= 0;
        else if (load_start)
            start_pulses <= start_pulses + 1;
    end

    initial begin
        rst = 1'b1;
        calibrated = 1'b0;
        repeat (3) @(posedge clk);
        calibrated = 1'b1;
        rst = 1'b0;
        wait (source_done || source_error);
        #1;
        assert (!source_error && error_code == 16'h0000)
            else $fatal(1, "source reported SD error %04h", error_code);
        assert (accepted == 1024)
            else $fatal(1, "accepted %0d bytes", accepted);
        assert (start_pulses == 1)
            else $fatal(1, "loader start pulsed %0d times", start_pulses);
        assert (dut.sd_block_addr == 1)
            else $fatal(1, "expected final SD block 1, got %0d", dut.sd_block_addr);
        $display("PASS: SD source streamed two sectors with loader backpressure");
        $finish;
    end
endmodule
