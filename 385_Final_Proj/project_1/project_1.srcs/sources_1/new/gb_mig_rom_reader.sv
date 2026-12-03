`timescale 1ns / 1ps

// Read-only adapter from a byte-oriented cartridge request to the native
// 7-series MIG UI used by the Urbana board.
//
// MIG addresses 16-bit words. A BL8 transaction therefore covers 16 bytes and
// returns two 64-bit UI beats in 2:1 mode. The adapter aligns every command to
// a 16-byte boundary, assembles both beats, selects the requested byte, and
// caches the completed burst for nearby instruction fetches.
module gb_mig_rom_reader #(
    parameter bit FIRST_BEAT_IS_LOW = 1'b1
) (
    input  logic        ui_clk_i,
    input  logic        ui_rst_n_i,
    input  logic        init_calib_complete_i,

    input  logic        req_valid_i,
    output logic        req_ready_o,
    input  logic [23:0] req_byte_addr_i,
    output logic        rsp_valid_o,
    input  logic        rsp_ready_i,
    output logic [7:0]  rsp_data_o,
    output logic        rsp_error_o,

    output logic [26:0] app_addr_o,
    output logic [2:0]  app_cmd_o,
    output logic        app_en_o,
    input  logic        app_rdy_i,
    input  logic [63:0] app_rd_data_i,
    input  logic        app_rd_data_valid_i,
    input  logic        app_rd_data_end_i
);
    typedef enum logic [1:0] {
        IDLE,
        SEND_COMMAND,
        WAIT_READ_DATA,
        SEND_RESPONSE
    } state_t;

    state_t state;
    logic [23:0] active_byte_addr;
    logic [63:0] first_beat;
    logic        first_beat_seen;
    logic [127:0] cache_data;
    logic [19:0]  cache_tag;
    logic         cache_valid;

    function automatic logic [7:0] select_burst_byte(
        input logic [127:0] burst,
        input logic [3:0]   byte_index
    );
        select_burst_byte = burst[byte_index * 8 +: 8];
    endfunction

    function automatic logic [127:0] assemble_burst(
        input logic [63:0] beat_one,
        input logic [63:0] beat_two
    );
        if (FIRST_BEAT_IS_LOW)
            assemble_burst = {beat_two, beat_one};
        else
            assemble_burst = {beat_one, beat_two};
    endfunction

    logic [127:0] completed_burst;
    always_comb begin
        completed_burst = assemble_burst(first_beat, app_rd_data_i);

        req_ready_o = (state == IDLE) && init_calib_complete_i;
        rsp_valid_o = (state == SEND_RESPONSE);

        // Convert a byte address to a 16-bit-word address, aligned to BL8.
        app_addr_o = {4'b0000, active_byte_addr[23:4], 3'b000};
        app_cmd_o  = 3'b001;
        app_en_o   = (state == SEND_COMMAND) && init_calib_complete_i;
    end

    always_ff @(posedge ui_clk_i or negedge ui_rst_n_i) begin
        if (!ui_rst_n_i) begin
            state             <= IDLE;
            active_byte_addr  <= '0;
            first_beat        <= '0;
            first_beat_seen   <= 1'b0;
            cache_data        <= '0;
            cache_tag         <= '0;
            cache_valid       <= 1'b0;
            rsp_data_o        <= 8'h00;
            rsp_error_o       <= 1'b0;
        end else begin
            case (state)
                IDLE: begin
                    rsp_error_o <= 1'b0;
                    if (req_valid_i && req_ready_o) begin
                        active_byte_addr <= req_byte_addr_i;
                        if (cache_valid &&
                            (cache_tag == req_byte_addr_i[23:4])) begin
                            rsp_data_o <= select_burst_byte(
                                cache_data, req_byte_addr_i[3:0]);
                            state <= SEND_RESPONSE;
                        end else begin
                            first_beat_seen <= 1'b0;
                            state           <= SEND_COMMAND;
                        end
                    end
                end

                SEND_COMMAND: begin
                    if (!init_calib_complete_i) begin
                        rsp_data_o  <= 8'hFF;
                        rsp_error_o <= 1'b1;
                        cache_valid <= 1'b0;
                        state       <= SEND_RESPONSE;
                    end else if (app_rdy_i) begin
                        first_beat_seen <= 1'b0;
                        state           <= WAIT_READ_DATA;
                    end
                end

                WAIT_READ_DATA: begin
                    if (!init_calib_complete_i) begin
                        rsp_data_o  <= 8'hFF;
                        rsp_error_o <= 1'b1;
                        cache_valid <= 1'b0;
                        state       <= SEND_RESPONSE;
                    end else if (app_rd_data_valid_i) begin
                        if (!first_beat_seen) begin
                            if (app_rd_data_end_i) begin
                                // The Urbana 2:1 UI must return two beats.
                                rsp_data_o  <= 8'hFF;
                                rsp_error_o <= 1'b1;
                                cache_valid <= 1'b0;
                                state       <= SEND_RESPONSE;
                            end else begin
                                first_beat      <= app_rd_data_i;
                                first_beat_seen <= 1'b1;
                            end
                        end else if (app_rd_data_end_i) begin
                            cache_data  <= completed_burst;
                            cache_tag   <= active_byte_addr[23:4];
                            cache_valid <= 1'b1;
                            rsp_data_o  <= select_burst_byte(
                                completed_burst, active_byte_addr[3:0]);
                            rsp_error_o <= 1'b0;
                            state       <= SEND_RESPONSE;
                        end else begin
                            // More than two valid beats is not the configured
                            // BL8/2:1 protocol. Fail instead of mis-tagging data.
                            rsp_data_o  <= 8'hFF;
                            rsp_error_o <= 1'b1;
                            cache_valid <= 1'b0;
                            state       <= SEND_RESPONSE;
                        end
                    end
                end

                SEND_RESPONSE: begin
                    if (rsp_ready_i)
                        state <= IDLE;
                end

                default: state <= IDLE;
            endcase
        end
    end
endmodule
