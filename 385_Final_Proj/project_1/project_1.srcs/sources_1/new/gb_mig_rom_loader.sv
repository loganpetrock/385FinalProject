`timescale 1ns / 1ps

// Sequential byte-stream loader for the Urbana MIG native UI. Bytes are
// packed into BL8/x16 transactions (16 bytes, delivered as two 64-bit beats).
// A final partial burst uses the MIG byte mask so memory beyond the image is
// not modified.
module gb_mig_rom_loader (
    input  logic        ui_clk_i,
    input  logic        ui_rst_n_i,
    input  logic        init_calib_complete_i,

    input  logic        load_start_i,
    input  logic        load_byte_valid_i,
    output logic        load_byte_ready_o,
    input  logic [7:0]  load_byte_i,
    input  logic        load_byte_last_i,
    output logic        load_busy_o,
    output logic        load_done_o,
    output logic        load_error_o,

    output logic [26:0] app_addr_o,
    output logic [2:0]  app_cmd_o,
    output logic        app_en_o,
    input  logic        app_rdy_i,
    output logic [63:0] app_wdf_data_o,
    output logic        app_wdf_end_o,
    output logic [7:0]  app_wdf_mask_o,
    output logic        app_wdf_wren_o,
    input  logic        app_wdf_rdy_i
);
    typedef enum logic [2:0] {
        WAIT_START,
        COLLECT_BYTES,
        SEND_FIRST_BEAT,
        SEND_SECOND_BEAT,
        LOAD_COMPLETE,
        LOAD_FAILED
    } state_t;

    state_t state;
    logic [23:0] burst_byte_addr;
    logic [127:0] burst_data;
    logic [15:0] burst_mask;
    logic [3:0] byte_count;
    logic final_burst;

    always_comb begin
        load_byte_ready_o = (state == COLLECT_BYTES) &&
                            init_calib_complete_i;
        load_busy_o       = (state == COLLECT_BYTES) ||
                            (state == SEND_FIRST_BEAT) ||
                            (state == SEND_SECOND_BEAT);
        load_done_o       = (state == LOAD_COMPLETE);
        load_error_o      = (state == LOAD_FAILED);

        app_addr_o     = {4'b0000, burst_byte_addr[23:4], 3'b000};
        app_cmd_o      = 3'b000;
        app_en_o       = 1'b0;
        app_wdf_data_o = burst_data[63:0];
        app_wdf_end_o  = 1'b0;
        app_wdf_mask_o = burst_mask[7:0];
        app_wdf_wren_o = 1'b0;

        if (state == SEND_FIRST_BEAT && init_calib_complete_i) begin
            // Keep command and first data beat synchronized. MIG permits the
            // FIFOs to handshake separately, but coupling them removes any
            // possibility of command/data ordering drift in this loader.
            app_en_o       = app_rdy_i && app_wdf_rdy_i;
            app_wdf_wren_o = app_rdy_i && app_wdf_rdy_i;
        end else if (state == SEND_SECOND_BEAT &&
                     init_calib_complete_i) begin
            app_wdf_data_o = burst_data[127:64];
            app_wdf_end_o  = 1'b1;
            app_wdf_mask_o = burst_mask[15:8];
            app_wdf_wren_o = 1'b1;
        end
    end

    always_ff @(posedge ui_clk_i or negedge ui_rst_n_i) begin
        if (!ui_rst_n_i) begin
            state           <= WAIT_START;
            burst_byte_addr <= '0;
            burst_data      <= '0;
            burst_mask      <= 16'hFFFF;
            byte_count      <= '0;
            final_burst     <= 1'b0;
        end else begin
            case (state)
                WAIT_START: begin
                    if (load_start_i && init_calib_complete_i) begin
                        burst_byte_addr <= '0;
                        burst_data      <= '0;
                        burst_mask      <= 16'hFFFF;
                        byte_count      <= '0;
                        final_burst     <= 1'b0;
                        state           <= COLLECT_BYTES;
                    end
                end

                COLLECT_BYTES: begin
                    if (!init_calib_complete_i) begin
                        state <= LOAD_FAILED;
                    end else if (load_byte_valid_i && load_byte_ready_o) begin
                        burst_data[byte_count * 8 +: 8] <= load_byte_i;
                        burst_mask[byte_count]          <= 1'b0;
                        if (load_byte_last_i || byte_count == 4'hF) begin
                            final_burst <= load_byte_last_i;
                            state       <= SEND_FIRST_BEAT;
                        end else begin
                            byte_count <= byte_count + 1'b1;
                        end
                    end
                end

                SEND_FIRST_BEAT: begin
                    if (!init_calib_complete_i)
                        state <= LOAD_FAILED;
                    else if (app_rdy_i && app_wdf_rdy_i)
                        state <= SEND_SECOND_BEAT;
                end

                SEND_SECOND_BEAT: begin
                    if (!init_calib_complete_i) begin
                        state <= LOAD_FAILED;
                    end else if (app_wdf_rdy_i) begin
                        if (final_burst) begin
                            state <= LOAD_COMPLETE;
                        end else begin
                            burst_byte_addr <= burst_byte_addr + 24'd16;
                            burst_data      <= '0;
                            burst_mask      <= 16'hFFFF;
                            byte_count      <= '0;
                            state           <= COLLECT_BYTES;
                        end
                    end
                end

                LOAD_COMPLETE: state <= LOAD_COMPLETE;
                LOAD_FAILED:   state <= LOAD_FAILED;
                default:       state <= LOAD_FAILED;
            endcase
        end
    end
endmodule
