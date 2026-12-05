`timescale 1ns / 1ps

// Game Boy / Game Boy Color Interrupt Controller (IF 0xFF0F, IE 0xFFFF)
// Implements priority dispatch for GBse (T80 Mode=3):
//   bit 0: VBlank (0x0040)
//   bit 1: STAT   (0x0048)
//   bit 2: Timer  (0x0050)
//   bit 3: Serial (0x0058)
//   bit 4: Joypad (0x0060)
module gb_interrupt_ctrl (
    input  logic       clk_i,
    input  logic       rst_n_i,
    input  logic       cpu_ce_i,
    input  logic       if_wr_i,      // qualified by cpu_ce_i
    input  logic       ie_wr_i,      // qualified by cpu_ce_i
    input  logic [7:0] wdata_i,
    output logic [7:0] if_rdata_o,
    output logic [7:0] ie_rdata_o,

    input  logic       vblank_irq_i,
    input  logic       stat_irq_i,
    input  logic       timer_irq_i,
    input  logic       serial_irq_i,
    input  logic       joypad_irq_i,

    input  logic       irq_ack_i,    // m1_o && iorq_o from GBse
    output logic       int_n_o,      // active-low INT_n to GBse
    output logic [7:0] irq_vector_o  // low byte of vector (0x40..0x60)
);
    logic [4:0] if_reg;
    logic [7:0] ie_reg;
    logic [4:0] pending;
    logic [4:0] ack_mask;

    assign pending    = if_reg & ie_reg[4:0];
    assign int_n_o    = ~(|pending);
    assign if_rdata_o = {3'b111, if_reg};
    assign ie_rdata_o = ie_reg;

    always_comb begin
        ack_mask     = 5'b00000;
        irq_vector_o = 8'h00;
        if (pending[0]) begin
            ack_mask     = 5'b00001;
            irq_vector_o = 8'h40;
        end else if (pending[1]) begin
            ack_mask     = 5'b00010;
            irq_vector_o = 8'h48;
        end else if (pending[2]) begin
            ack_mask     = 5'b00100;
            irq_vector_o = 8'h50;
        end else if (pending[3]) begin
            ack_mask     = 5'b01000;
            irq_vector_o = 8'h58;
        end else if (pending[4]) begin
            ack_mask     = 5'b10000;
            irq_vector_o = 8'h60;
        end
    end

    always_ff @(posedge clk_i) begin
        if (!rst_n_i) begin
            if_reg <= 5'b00000;
            ie_reg <= 8'h00;
        end else begin
            logic [4:0] next_if;
            next_if = if_reg;

            if (cpu_ce_i && irq_ack_i) begin
                next_if = next_if & ~ack_mask;
            end
            if (cpu_ce_i && if_wr_i) begin
                next_if = wdata_i[4:0];
            end

            // Hardware interrupt pulses always latch into IF even between CPU ticks.
            next_if = next_if | {joypad_irq_i, serial_irq_i, timer_irq_i, stat_irq_i, vblank_irq_i};
            if_reg <= next_if;

            if (cpu_ce_i && ie_wr_i) begin
                ie_reg <= wdata_i;
            end
        end
    end
endmodule
