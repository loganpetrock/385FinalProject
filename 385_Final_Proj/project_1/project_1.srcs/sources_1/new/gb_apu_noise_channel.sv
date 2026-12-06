`timescale 1ns / 1ps

module gb_apu_noise_channel (
    input logic clk_i, reset_i, dot_ce_i, frame_tick_i, wr_i,
    input logic [2:0] frame_step_i,
    input logic [1:0] addr_i,
    input logic [7:0] wdata_i,
    output logic [7:0] rdata_o,
    output logic active_o,
    output logic signed [4:0] sample_o
);
    logic length_enable, env_running;
    logic [6:0] length;
    logic [7:0] envelope, polynomial;
    logic [3:0] volume, env_count;
    logic [19:0] timer, reload;
    logic [14:0] lfsr;

    wire dac_on = |envelope[7:3];
    wire [3:0] env_period = envelope[2:0] == 0 ? 4'd8 : {1'b0, envelope[2:0]};
    wire [2:0] next_frame_step = frame_step_i + {2'b00, frame_tick_i};
    wire length_tick = frame_tick_i && !frame_step_i[0];
    wire [6:0] length_ticked = length_tick && length_enable && length != 0 ?
                               length - 1'b1 : length;
    wire extra_length_clock = next_frame_step[0] && !length_enable && wdata_i[6] &&
                              length_ticked != 0;
    wire [6:0] control_length = extra_length_clock ? length_ticked - 1'b1 : length_ticked;

    // NR43's divider in 4.194 MHz dots is 8 for code 0, or 16 times the code.
    wire [6:0] write_divisor = wdata_i[2:0] == 0 ? 7'd8 : {wdata_i[2:0], 4'b0};
    wire clock_enabled = polynomial[7:4] < 4'd14;
    wire feedback = ~(lfsr[0] ^ lfsr[1]);
    wire [14:0] lfsr_next = {feedback, lfsr[14:8],
                            polynomial[3] ? feedback : lfsr[7], lfsr[6:1]};

    always_comb begin
        case (addr_i)
            1: rdata_o = envelope;
            2: rdata_o = polynomial;
            3: rdata_o = {1'b1, length_enable, 6'h3F};
            default: rdata_o = 8'hFF;
        endcase
        sample_o = 0;
        if (active_o)
            sample_o = lfsr[0] ? $signed({1'b0, volume}) : -$signed({1'b0, volume});
    end

    always_ff @(posedge clk_i) begin
        if (reset_i) begin
            active_o <= 0;
            length_enable <= 0;
            length <= 0;
            env_running <= 0;
            env_count <= 0;
            envelope <= 0;
            volume <= 0;
            polynomial <= 0;
            reload <= 20'd7;
            timer <= 0;
            lfsr <= 0;
        end else begin
            if (dot_ce_i && active_o && clock_enabled) begin
                if (timer == 0) begin
                    timer <= reload;
                    lfsr <= lfsr_next;
                end else timer <= timer - 1'b1;
            end

            length <= length_ticked;
            if (length_ticked == 0 && length != 0) active_o <= 0;
            if (frame_tick_i && frame_step_i == 7 && active_o && env_running) begin
                if (env_count > 1) env_count <= env_count - 1'b1;
                else begin
                    env_count <= env_period;
                    if (envelope[2:0] != 0) begin
                        if (envelope[3] && volume < 15) volume <= volume + 1'b1;
                        else if (!envelope[3] && volume > 0) volume <= volume - 1'b1;
                        else env_running <= 0;
                    end
                end
            end

            if (wr_i) begin
                case (addr_i)
                    0: length <= 7'd64 - {1'b0, wdata_i[5:0]};
                    1: begin
                        envelope <= wdata_i;
                        if (!(|wdata_i[7:3])) active_o <= 0;
                    end
                    2: begin
                        polynomial <= wdata_i;
                        reload <= ({13'd0, write_divisor} << wdata_i[7:4]) - 1'b1;
                    end
                    3: begin
                        length_enable <= wdata_i[6];
                        length <= control_length;
                        if (extra_length_clock && control_length == 0) active_o <= 0;
                        if (wdata_i[7]) begin
                            active_o <= dac_on;
                            if (control_length == 0)
                                length <= next_frame_step[0] && wdata_i[6] ? 7'd63 : 7'd64;
                            volume <= envelope[7:4];
                            env_count <= env_period + {3'd0, next_frame_step == 3'd7};
                            env_running <= 1;
                            timer <= reload;
                            lfsr <= 0;
                        end
                    end
                endcase
            end
        end
    end
endmodule
