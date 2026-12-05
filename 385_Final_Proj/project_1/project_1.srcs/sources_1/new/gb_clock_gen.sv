`timescale 1ns / 1ps

// Exact fractional clock-enable generator from a 100 MHz board clock:
//   8,388,608 / 100,000,000 = 32,768 / 390,625
// Produces:
//   ce_8m_o  : 8.388608 MHz single-cycle enable (CGB double-speed T-clock)
//   ce_4m_o  : 4.194304 MHz single-cycle enable (DMG/CGB base dot/T-clock)
//   cpu_ce_o : ce_8m_o in double-speed mode, ce_4m_o in normal mode
module gb_clock_gen #(
    parameter bit ENABLE_DIVIDER = 1'b1,
    parameter bit FAST_SIM_DIV   = 1'b0
) (
    input  logic clk_i,
    input  logic rst_n_i,
    input  logic double_speed_i,
    output logic ce_4m_o,
    output logic ce_8m_o,
    output logic cpu_ce_o,
    output logic ppu_ce_o
);
    localparam int unsigned PHASE_INC = 32768;
    localparam int unsigned PHASE_MOD = 390625;

    logic [19:0] phase_acc;
    logic        half_toggle;
    logic [1:0]  sim_cnt;

    generate
        if (FAST_SIM_DIV) begin : gen_fast_sim
            always_ff @(posedge clk_i) begin
                if (!rst_n_i) begin
                    sim_cnt <= 2'd0;
                    ce_8m_o <= 1'b0;
                    ce_4m_o <= 1'b0;
                end else begin
                    sim_cnt <= sim_cnt + 2'd1;
                    ce_8m_o <= (sim_cnt[0] == 1'b1);
                    ce_4m_o <= (sim_cnt == 2'd3);
                end
            end
            assign cpu_ce_o = double_speed_i ? ce_8m_o : ce_4m_o;
            assign ppu_ce_o = ce_4m_o;
        end else if (ENABLE_DIVIDER) begin : gen_divider
            always_ff @(posedge clk_i) begin
                if (!rst_n_i) begin
                    phase_acc   <= '0;
                    half_toggle <= 1'b0;
                    ce_8m_o     <= 1'b0;
                    ce_4m_o     <= 1'b0;
                end else begin
                    if (phase_acc + PHASE_INC >= PHASE_MOD) begin
                        phase_acc   <= phase_acc + PHASE_INC - PHASE_MOD;
                        ce_8m_o     <= 1'b1;
                        ce_4m_o     <= half_toggle;
                        half_toggle <= ~half_toggle;
                    end else begin
                        phase_acc <= phase_acc + PHASE_INC;
                        ce_8m_o   <= 1'b0;
                        ce_4m_o   <= 1'b0;
                    end
                end
            end

            assign cpu_ce_o = double_speed_i ? ce_8m_o : ce_4m_o;
            assign ppu_ce_o = ce_4m_o;
        end else begin : gen_bypass
            assign ce_4m_o  = 1'b1;
            assign ce_8m_o  = 1'b1;
            assign cpu_ce_o = 1'b1;
            assign ppu_ce_o = 1'b1;
        end
    endgenerate
endmodule
