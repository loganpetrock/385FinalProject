`timescale 1ns / 1ps

// Receives a PC-supplied cartridge image and presents the sequential byte
// stream expected by gb_mig_rom_loader. Protocol: ASCII "GBRM", a 32-bit
// little-endian byte count, a short sender-side pause, then the ROM bytes.
module gb_uart_rom_source #(
    parameter int unsigned CLK_HZ = 100_000_000,
    parameter int unsigned BAUD = 1_000_000,
    parameter int unsigned MAX_ROM_BYTES = 8_388_608
) (
    input  logic       clk_i,
    input  logic       rst_i,
    input  logic       init_calib_complete_i,
    input  logic       uart_rx_i,
    output logic       load_start_o,
    output logic       load_byte_valid_o,
    input  logic       load_byte_ready_i,
    output logic [7:0] load_byte_o,
    output logic       load_byte_last_o,
    output logic       source_done_o,
    output logic       protocol_error_o
);
    localparam int unsigned CLKS_PER_BIT = CLK_HZ / BAUD;
    localparam int unsigned BIT_TIMER_WIDTH =
        (CLKS_PER_BIT <= 2) ? 1 : $clog2(CLKS_PER_BIT);

    typedef enum logic [1:0] {RX_IDLE, RX_START, RX_DATA, RX_STOP} rx_state_t;
    rx_state_t rx_state;
    logic [BIT_TIMER_WIDTH-1:0] rx_timer;
    logic [2:0] rx_bit_index;
    logic [7:0] rx_shift;
    logic rx_meta, rx_sync;
    logic rx_byte_valid;
    logic [7:0] rx_byte;

    typedef enum logic [2:0] {
        FIND_MAGIC, READ_LENGTH, WAIT_CALIBRATION, START_LOAD,
        STREAM_BYTES, SOURCE_DONE, SOURCE_ERROR
    } source_state_t;
    source_state_t source_state;
    logic [1:0] magic_index;
    logic [1:0] length_index;
    logic [31:0] rom_length;
    logic [31:0] accepted_bytes;
    logic [7:0] byte_buffer;
    logic byte_buffer_valid;

    initial begin
        if (CLK_HZ < BAUD * 8)
            $error("gb_uart_rom_source requires at least 8 clocks per UART bit");
        if ((CLK_HZ % BAUD) != 0)
            $warning("UART clock is not an integer multiple of baud rate");
    end

    always_ff @(posedge clk_i) begin
        rx_meta <= uart_rx_i;
        rx_sync <= rx_meta;
    end

    always_ff @(posedge clk_i) begin
        rx_byte_valid <= 1'b0;
        if (rst_i) begin
            rx_state <= RX_IDLE;
            rx_timer <= '0;
            rx_bit_index <= '0;
            rx_shift <= '0;
            rx_byte <= '0;
        end else begin
            case (rx_state)
                RX_IDLE: if (!rx_sync) begin
                    rx_timer <= (CLKS_PER_BIT / 2) - 1;
                    rx_state <= RX_START;
                end
                RX_START: if (rx_timer == 0) begin
                    if (!rx_sync) begin
                        rx_timer <= CLKS_PER_BIT - 1;
                        rx_bit_index <= '0;
                        rx_state <= RX_DATA;
                    end else begin
                        rx_state <= RX_IDLE;
                    end
                end else rx_timer <= rx_timer - 1'b1;
                RX_DATA: if (rx_timer == 0) begin
                    rx_shift[rx_bit_index] <= rx_sync;
                    rx_timer <= CLKS_PER_BIT - 1;
                    if (rx_bit_index == 3'd7)
                        rx_state <= RX_STOP;
                    else
                        rx_bit_index <= rx_bit_index + 1'b1;
                end else rx_timer <= rx_timer - 1'b1;
                RX_STOP: if (rx_timer == 0) begin
                    if (rx_sync) begin
                        rx_byte <= rx_shift;
                        rx_byte_valid <= 1'b1;
                    end
                    rx_state <= RX_IDLE;
                end else rx_timer <= rx_timer - 1'b1;
                default: rx_state <= RX_IDLE;
            endcase
        end
    end

    always_comb begin
        load_start_o = (source_state == START_LOAD);
        load_byte_valid_o = byte_buffer_valid;
        load_byte_o = byte_buffer;
        load_byte_last_o = byte_buffer_valid &&
                           (accepted_bytes == rom_length - 1);
        source_done_o = (source_state == SOURCE_DONE);
        protocol_error_o = (source_state == SOURCE_ERROR);
    end

    always_ff @(posedge clk_i) begin
        if (rst_i) begin
            source_state <= FIND_MAGIC;
            magic_index <= '0;
            length_index <= '0;
            rom_length <= '0;
            accepted_bytes <= '0;
            byte_buffer <= '0;
            byte_buffer_valid <= 1'b0;
        end else begin
            case (source_state)
                FIND_MAGIC: if (rx_byte_valid) begin
                    case (magic_index)
                        2'd0: if (rx_byte == 8'h47) magic_index <= 2'd1;
                        2'd1: if (rx_byte == 8'h42) magic_index <= 2'd2;
                              else magic_index <= (rx_byte == 8'h47) ? 2'd1 : 2'd0;
                        2'd2: if (rx_byte == 8'h52) magic_index <= 2'd3;
                              else magic_index <= (rx_byte == 8'h47) ? 2'd1 : 2'd0;
                        2'd3: if (rx_byte == 8'h4D) begin
                                  source_state <= READ_LENGTH;
                                  length_index <= '0;
                                  rom_length <= '0;
                              end else magic_index <= (rx_byte == 8'h47) ? 2'd1 : 2'd0;
                    endcase
                end
                READ_LENGTH: if (rx_byte_valid) begin
                    case (length_index)
                        2'd0: rom_length[7:0] <= rx_byte;
                        2'd1: rom_length[15:8] <= rx_byte;
                        2'd2: rom_length[23:16] <= rx_byte;
                        2'd3: begin
                            rom_length[31:24] <= rx_byte;
                            if ({rx_byte, rom_length[23:0]} == 0 ||
                                {rx_byte, rom_length[23:0]} > MAX_ROM_BYTES)
                                source_state <= SOURCE_ERROR;
                            else if (init_calib_complete_i)
                                source_state <= START_LOAD;
                            else
                                source_state <= WAIT_CALIBRATION;
                        end
                    endcase
                    length_index <= length_index + 1'b1;
                end
                WAIT_CALIBRATION: if (init_calib_complete_i)
                    source_state <= START_LOAD;
                START_LOAD: begin
                    accepted_bytes <= '0;
                    source_state <= STREAM_BYTES;
                end
                STREAM_BYTES: begin
                    if (byte_buffer_valid && load_byte_ready_i) begin
                        byte_buffer_valid <= 1'b0;
                        if (accepted_bytes == rom_length - 1)
                            source_state <= SOURCE_DONE;
                        else
                            accepted_bytes <= accepted_bytes + 1'b1;
                    end
                    if (rx_byte_valid) begin
                        if (byte_buffer_valid && !load_byte_ready_i)
                            source_state <= SOURCE_ERROR;
                        else begin
                            byte_buffer <= rx_byte;
                            byte_buffer_valid <= 1'b1;
                        end
                    end
                end
                SOURCE_DONE: source_state <= SOURCE_DONE;
                SOURCE_ERROR: source_state <= SOURCE_ERROR;
                default: source_state <= FIND_MAGIC;
            endcase
        end
    end
endmodule
