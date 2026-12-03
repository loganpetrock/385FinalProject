`timescale 1ns / 1ps

// CPU-clock-domain front end for a future cartridge ROM/DDR3 controller.
//
// The CPU holds cpu_read_i and cpu_rom_addr_i while WAIT is asserted. This
// bridge converts that level-held bus cycle into exactly one request, waits
// for exactly one response, and holds the returned byte stable until the CPU
// leaves the read cycle. Only one request may be outstanding at a time.
//
// req/rsp are intentionally controller-independent. A later MIG adapter owns
// DDR3 clock-domain crossing, burst selection, and byte extraction.
module gb_cartridge_rom_bridge (
    input  logic        clk_i,
    input  logic        rst_n_i,

    input  logic        cpu_read_i,
    input  logic [23:0] cpu_rom_addr_i,
    output logic [7:0]  cpu_data_o,
    output logic        cpu_ready_o,
    output logic        cpu_error_o,

    output logic        req_valid_o,
    input  logic        req_ready_i,
    output logic [23:0] req_addr_o,

    input  logic        rsp_valid_i,
    input  logic [7:0]  rsp_data_i,
    input  logic        rsp_error_i
);
    typedef enum logic [1:0] {
        IDLE,
        SEND_REQUEST,
        WAIT_RESPONSE,
        HOLD_RESPONSE
    } state_t;

    state_t state;
    logic [23:0] active_addr;
    logic [7:0] response_data;
    logic response_error;

    logic current_cycle_matches;
    assign current_cycle_matches = cpu_read_i &&
                                   (cpu_rom_addr_i == active_addr);

    assign req_valid_o = (state == SEND_REQUEST) && current_cycle_matches;
    assign req_addr_o  = active_addr;

    assign cpu_ready_o = (state == HOLD_RESPONSE) && current_cycle_matches;
    assign cpu_data_o  = response_data;
    assign cpu_error_o = cpu_ready_o && response_error;

    always_ff @(posedge clk_i) begin
        if (!rst_n_i) begin
            state          <= IDLE;
            active_addr    <= 24'h000000;
            response_data  <= 8'h00;
            response_error <= 1'b0;
        end else begin
            case (state)
                IDLE: begin
                    if (cpu_read_i) begin
                        active_addr <= cpu_rom_addr_i;
                        state       <= SEND_REQUEST;
                    end
                end

                SEND_REQUEST: begin
                    // A request that has not been accepted may be cancelled or
                    // replaced without creating a controller transaction.
                    if (!current_cycle_matches) begin
                        if (cpu_read_i) begin
                            active_addr <= cpu_rom_addr_i;
                            state       <= SEND_REQUEST;
                        end else begin
                            state <= IDLE;
                        end
                    end else if (req_ready_i) begin
                        // Supporting a same-cycle response keeps the contract
                        // compatible with small BRAM-backed test adapters.
                        if (rsp_valid_i) begin
                            response_data  <= rsp_data_i;
                            response_error <= rsp_error_i;
                            state          <= HOLD_RESPONSE;
                        end else begin
                            state <= WAIT_RESPONSE;
                        end
                    end
                end

                WAIT_RESPONSE: begin
                    if (rsp_valid_i) begin
                        response_data  <= rsp_data_i;
                        response_error <= rsp_error_i;

                        if (current_cycle_matches) begin
                            state <= HOLD_RESPONSE;
                        end else if (cpu_read_i) begin
                            // The old response is discarded. Start the newer
                            // bus cycle only after the outstanding response has
                            // been retired, preserving in-order operation.
                            active_addr <= cpu_rom_addr_i;
                            state       <= SEND_REQUEST;
                        end else begin
                            state <= IDLE;
                        end
                    end
                end

                HOLD_RESPONSE: begin
                    if (!cpu_read_i) begin
                        state <= IDLE;
                    end else if (cpu_rom_addr_i != active_addr) begin
                        active_addr <= cpu_rom_addr_i;
                        state       <= SEND_REQUEST;
                    end
                end

                default: state <= IDLE;
            endcase
        end
    end
endmodule
