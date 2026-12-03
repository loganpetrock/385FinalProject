`timescale 1ns / 1ps

// Adapts the course-provided XESS SdCardCtrl byte handshake to the DDR ROM
// loader's ready/valid stream. The SD card contains a raw ROM image beginning
// at sector zero; no filesystem parsing is performed here.
module gb_sdcard_rom_source #(
    parameter int unsigned ROM_BYTES = 32768
) (
    input  logic        ui_clk_i,
    input  logic        ui_rst_i,
    input  logic        init_calib_complete_i,

    output logic        load_start_o,
    output logic        load_byte_valid_o,
    input  logic        load_byte_ready_i,
    output logic [7:0]  load_byte_o,
    output logic        load_byte_last_o,
    output logic        source_done_o,
    output logic        source_error_o,
    output logic [15:0] source_error_code_o,

    output logic        sd_cs_n_o,
    output logic        sd_sclk_o,
    output logic        sd_mosi_o,
    input  logic        sd_miso_i
);
    typedef enum logic [3:0] {
        WAIT_INIT_BUSY,
        WAIT_INIT_DONE,
        START_LOADER,
        START_BLOCK,
        WAIT_BLOCK_BUSY,
        WAIT_BYTE,
        PRESENT_BYTE,
        ACK_BYTE,
        WAIT_FINAL_BLOCK_DONE,
        SOURCE_DONE,
        SOURCE_ERROR
    } state_t;

    state_t state;
    logic sd_read_block;
    logic sd_busy;
    logic sd_data_ready;
    logic sd_data_ack;
    logic [7:0] sd_data;
    logic [15:0] sd_error;
    logic [31:0] sd_block_addr;
    logic [31:0] byte_index;
    logic [7:0] held_byte;
    logic controller_reset;

    initial begin
        if (ROM_BYTES == 0 || (ROM_BYTES % 512) != 0)
            $error("ROM_BYTES must be a nonzero multiple of one 512-byte SD sector");
    end

    assign controller_reset = ui_rst_i || !init_calib_complete_i;
    assign load_start_o = (state == START_LOADER);
    assign load_byte_valid_o = (state == PRESENT_BYTE);
    assign load_byte_o = held_byte;
    assign load_byte_last_o = (byte_index == ROM_BYTES - 1);
    assign source_done_o = (state == SOURCE_DONE);
    assign source_error_o = (state == SOURCE_ERROR);
    assign source_error_code_o = sd_error;
    assign sd_data_ack = (state == ACK_BYTE) ||
                         ((state == PRESENT_BYTE) && load_byte_ready_i);

    // The provided VHDL entity defaults to an SDHC card, 512-byte sectors,
    // and its course-tested clock/SPI settings.
    SdCardCtrl sd_controller (
        .clk_i      (ui_clk_i),
        .reset_i    (controller_reset),
        .rd_i       (sd_read_block),
        .wr_i       (1'b0),
        .continue_i (1'b0),
        .addr_i     (sd_block_addr),
        .data_i     (8'h00),
        .data_o     (sd_data),
        .busy_o     (sd_busy),
        .hndShk_i   (sd_data_ack),
        .hndShk_o   (sd_data_ready),
        .error_o    (sd_error),
        .cs_bo      (sd_cs_n_o),
        .sclk_o     (sd_sclk_o),
        .mosi_o     (sd_mosi_o),
        .miso_i     (sd_miso_i)
    );

    always_comb begin
        sd_read_block = 1'b0;
        if (state == START_BLOCK || state == WAIT_BLOCK_BUSY)
            sd_read_block = 1'b1;
    end

    always_ff @(posedge ui_clk_i) begin
        if (controller_reset) begin
            state <= WAIT_INIT_BUSY;
            sd_block_addr <= 32'h00000000;
            byte_index <= 32'h00000000;
            held_byte <= 8'h00;
        end else begin
            case (state)
                WAIT_INIT_BUSY: begin
                    if (sd_error != 16'h0000)
                        state <= SOURCE_ERROR;
                    else if (sd_busy)
                        state <= WAIT_INIT_DONE;
                end

                WAIT_INIT_DONE: begin
                    if (sd_error != 16'h0000)
                        state <= SOURCE_ERROR;
                    else if (!sd_busy)
                        state <= START_LOADER;
                end

                START_LOADER: state <= START_BLOCK;

                START_BLOCK: state <= WAIT_BLOCK_BUSY;

                WAIT_BLOCK_BUSY: begin
                    if (sd_error != 16'h0000)
                        state <= SOURCE_ERROR;
                    else if (sd_busy)
                        state <= WAIT_BYTE;
                end

                WAIT_BYTE: begin
                    if (sd_error != 16'h0000) begin
                        state <= SOURCE_ERROR;
                    end else if (sd_data_ready) begin
                        held_byte <= sd_data;
                        state <= PRESENT_BYTE;
                    end else if (!sd_busy) begin
                        sd_block_addr <= sd_block_addr + 1'b1;
                        state <= START_BLOCK;
                    end
                end

                PRESENT_BYTE: begin
                    if (load_byte_ready_i)
                        state <= ACK_BYTE;
                end

                ACK_BYTE: begin
                    if (!sd_data_ready) begin
                        if (byte_index == ROM_BYTES - 1) begin
                            state <= WAIT_FINAL_BLOCK_DONE;
                        end else begin
                            byte_index <= byte_index + 1'b1;
                            state <= WAIT_BYTE;
                        end
                    end
                end

                WAIT_FINAL_BLOCK_DONE: begin
                    if (sd_error != 16'h0000)
                        state <= SOURCE_ERROR;
                    else if (!sd_busy)
                        state <= SOURCE_DONE;
                end

                SOURCE_DONE: state <= SOURCE_DONE;
                SOURCE_ERROR: state <= SOURCE_ERROR;
                default: state <= SOURCE_ERROR;
            endcase
        end
    end
endmodule
