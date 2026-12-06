`timescale 1ns / 1ps

// Game Boy / Game Boy Color divider and programmable timer:
//   0xFF04 DIV  - upper 8 bits of 16-bit T-cycle counter (any write resets to 0)
//   0xFF05 TIMA - 8-bit timer counter
//   0xFF06 TMA  - 8-bit timer modulo reload value
//   0xFF07 TAC  - bit 2: enable, bits 1:0: input clock select
module gb_timer (
    input  logic       clk_i,
    input  logic       rst_n_i,
    input  logic       ce_i,       // CPU T-cycle enable (4.194 MHz or 8.388 MHz)
    input  logic       reg_wr_i,   // qualified by ce_i
    input  logic [1:0] reg_addr_i, // 00=DIV, 01=TIMA, 10=TMA, 11=TAC
    input  logic [7:0] reg_wdata_i,
    output logic [7:0] reg_rdata_o,
    output logic       timer_irq_o,
    output logic [15:0] div_o
);
    logic [15:0] div_counter;
    assign div_o = div_counter;
    logic [7:0]  tima;
    logic [7:0]  tma;
    logic [2:0]  tac;
    logic        prev_mux_out;

    logic        mux_bit;
    logic        mux_out;

    always_comb begin
        case (tac[1:0])
            2'b00: mux_bit = div_counter[9]; // 4096 Hz  (1024 T-cycles)
            2'b01: mux_bit = div_counter[3]; // 262144 Hz (16 T-cycles)
            2'b10: mux_bit = div_counter[5]; // 65536 Hz  (64 T-cycles)
            2'b11: mux_bit = div_counter[7]; // 16384 Hz  (256 T-cycles)
        endcase
        mux_out = tac[2] && mux_bit;
    end

    always_comb begin
        case (reg_addr_i)
            2'b00: reg_rdata_o = div_counter[15:8];
            2'b01: reg_rdata_o = tima;
            2'b10: reg_rdata_o = tma;
            2'b11: reg_rdata_o = {5'b11111, tac};
        endcase
    end

    always_ff @(posedge clk_i) begin
        if (!rst_n_i) begin
            div_counter  <= 16'hABCC; // typical post-boot DIV value
            tima         <= 8'h00;
            tma          <= 8'h00;
            tac          <= 3'b000;
            prev_mux_out <= 1'b0;
            timer_irq_o  <= 1'b0;
        end else begin
            timer_irq_o <= 1'b0;
            if (ce_i) begin
                logic [15:0] next_div;
                logic [2:0]  next_tac;
                logic        next_mux_bit;
                logic        next_mux_out;
                logic        tima_inc;

                next_div = div_counter + 16'd1;
                next_tac = tac;

                if (reg_wr_i) begin
                    case (reg_addr_i)
                        2'b00: next_div = 16'h0000;
                        2'b10: tma      <= reg_wdata_i;
                        2'b11: next_tac = reg_wdata_i[2:0];
                        default: begin end
                    endcase
                end

                case (next_tac[1:0])
                    2'b00: next_mux_bit = next_div[9];
                    2'b01: next_mux_bit = next_div[3];
                    2'b10: next_mux_bit = next_div[5];
                    2'b11: next_mux_bit = next_div[7];
                endcase
                next_mux_out = next_tac[2] && next_mux_bit;
                tima_inc     = prev_mux_out && !next_mux_out;

                div_counter  <= next_div;
                tac          <= next_tac;
                prev_mux_out <= next_mux_out;

                if (reg_wr_i && (reg_addr_i == 2'b01)) begin
                    tima <= reg_wdata_i;
                end else if (tima_inc) begin
                    if (tima == 8'hFF) begin
                        tima        <= (reg_wr_i && reg_addr_i == 2'b10) ? reg_wdata_i : tma;
                        timer_irq_o <= 1'b1;
                    end else begin
                        tima <= tima + 8'd1;
                    end
                end
            end
        end
    end
endmodule
