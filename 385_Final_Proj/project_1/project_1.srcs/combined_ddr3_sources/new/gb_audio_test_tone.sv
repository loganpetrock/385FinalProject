`timescale 1ns / 1ps

// Stereo PWM for the Urbana's filtered jack, with optional test tones.
// The center duty is silent after AC coupling. Change duty only at wrap.
module gb_audio_test_tone #(
    parameter int unsigned CLK_HZ = 100_000_000,
    parameter int unsigned LEFT_HZ = 440,
    parameter int unsigned RIGHT_HZ = 660
) (
    input  logic clk_i, rst_n_i,
    input  logic left_enable_i, right_enable_i,
    input  logic [7:0] left_game_duty_i, right_game_duty_i,
    output logic left_pwm_o, right_pwm_o
);
    localparam int LEFT_HALF = CLK_HZ / (2 * LEFT_HZ);
    localparam int RIGHT_HALF = CLK_HZ / (2 * RIGHT_HZ);
    localparam int LW = $clog2(LEFT_HALF + 1);
    localparam int RW = $clog2(RIGHT_HALF + 1);

    (* ASYNC_REG = "TRUE" *) logic [1:0] left_sync, right_sync;
    logic [LW-1:0] left_count;
    logic [RW-1:0] right_count;
    logic left_phase, right_phase;
    logic [7:0] carrier, left_duty, right_duty;

    always_ff @(posedge clk_i) begin
        if (!rst_n_i) begin
            left_sync <= '0;
            right_sync <= '0;
            left_count <= '0;
            right_count <= '0;
            left_phase <= 1'b0;
            right_phase <= 1'b0;
            carrier <= '0;
            left_duty <= 8'd128;
            right_duty <= 8'd128;
            left_pwm_o <= 1'b0;
            right_pwm_o <= 1'b0;
        end else begin
            left_sync <= {left_sync[0], left_enable_i};
            right_sync <= {right_sync[0], right_enable_i};
            if (left_count == LW'(LEFT_HALF - 1)) begin
                left_count <= '0;
                left_phase <= ~left_phase;
            end else left_count <= left_count + 1'b1;
            if (right_count == RW'(RIGHT_HALF - 1)) begin
                right_count <= '0;
                right_phase <= ~right_phase;
            end else right_count <= right_count + 1'b1;

            carrier <= carrier + 1'b1;
            if (&carrier) begin
                left_duty <= left_sync[1] ? (left_phase ? 8'd130 : 8'd126) : left_game_duty_i;
                right_duty <= right_sync[1] ? (right_phase ? 8'd130 : 8'd126) : right_game_duty_i;
            end
            left_pwm_o <= carrier < left_duty;
            right_pwm_o <= carrier < right_duty;
        end
    end
endmodule
