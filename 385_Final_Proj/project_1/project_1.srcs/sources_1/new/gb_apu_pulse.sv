`timescale 1ns / 1ps

// Shared APU registers, frame sequencer and stereo mixer.
module gb_apu_pulse (
    input logic clk_i, rst_n_i, dot_ce_i, frame_tick_i, wr_i,
    input logic [6:0] addr_i,
    input logic [7:0] wdata_i,
    output logic [7:0] rdata_o,
    output logic [7:0] left_duty_o, right_duty_o
);
    logic powered;
    logic [7:0] route, gain;
    logic [2:0] frame_step;
    logic pulse1_active, pulse2_active;
    logic [7:0] pulse1_rdata, pulse2_rdata;
    logic signed [4:0] pulse1_sample, pulse2_sample;
    logic wave_active;
    logic [7:0] wave_reg_rdata, wave_ram_rdata;
    logic signed [4:0] wave_sample;
    logic noise_active;
    logic [7:0] noise_rdata;
    logic signed [4:0] noise_sample;
    wire pulse1_sel = addr_i >= 7'h10 && addr_i <= 7'h14;
    wire pulse2_sel = addr_i >= 7'h16 && addr_i <= 7'h19;
    wire wave_reg_sel = addr_i >= 7'h1A && addr_i <= 7'h1E;
    wire wave_ram_sel = addr_i[6:4] == 3'h3;
    wire noise_sel = addr_i[6:2] == 5'h08;
    wire power_off = wr_i && addr_i == 7'h26 && !wdata_i[7];
    wire channel_reset = !rst_n_i || !powered || power_off;

    gb_apu_pulse_channel #(.HAS_SWEEP(1)) pulse1 (
        .clk_i(clk_i), .reset_i(channel_reset), .dot_ce_i(dot_ce_i),
        .frame_tick_i(frame_tick_i), .frame_step_i(frame_step),
        .wr_i(wr_i && pulse1_sel), .addr_i(addr_i[2:0]),
        .wdata_i(wdata_i), .rdata_o(pulse1_rdata),
        .active_o(pulse1_active), .sample_o(pulse1_sample)
    );

    wire [2:0] pulse2_addr = 3'(addr_i - 7'h15);
    gb_apu_pulse_channel #(.HAS_SWEEP(0)) pulse2 (
        .clk_i(clk_i), .reset_i(channel_reset), .dot_ce_i(dot_ce_i),
        .frame_tick_i(frame_tick_i), .frame_step_i(frame_step),
        .wr_i(wr_i && pulse2_sel), .addr_i(pulse2_addr),
        .wdata_i(wdata_i), .rdata_o(pulse2_rdata),
        .active_o(pulse2_active), .sample_o(pulse2_sample)
    );

    gb_apu_wave_channel wave_channel (
        .clk_i(clk_i), .rst_n_i(rst_n_i), .reset_i(channel_reset), .dot_ce_i(dot_ce_i),
        .frame_tick_i(frame_tick_i), .frame_step_i(frame_step),
        .reg_wr_i(wr_i && wave_reg_sel), .ram_wr_i(wr_i && wave_ram_sel),
        .addr_i(addr_i[3:0]), .wdata_i(wdata_i),
        .reg_rdata_o(wave_reg_rdata), .ram_rdata_o(wave_ram_rdata),
        .active_o(wave_active), .sample_o(wave_sample)
    );

    gb_apu_noise_channel noise_channel (
        .clk_i(clk_i), .reset_i(channel_reset), .dot_ce_i(dot_ce_i),
        .frame_tick_i(frame_tick_i), .frame_step_i(frame_step),
        .wr_i(wr_i && noise_sel), .addr_i(addr_i[1:0]), .wdata_i(wdata_i),
        .rdata_o(noise_rdata), .active_o(noise_active), .sample_o(noise_sample)
    );

    // Preserve headroom and the PWM level of each channel.
    function automatic logic [7:0] mix_pwm(
        input logic signed [4:0] first_sample, second_sample, third_sample, fourth_sample,
        input logic [2:0] master_volume
    );
        logic signed [6:0] summed;
        logic [5:0] magnitude;
        logic [8:0] scaled;
        summed = first_sample + second_sample + third_sample + fourth_sample;
        magnitude = 6'(summed[6] ? -summed : summed);
        // Round to the nearest PWM step so quarter-volume waves survive.
        scaled = magnitude * ({1'b0, master_volume} + 4'd1) + 9'd16;
        return summed[6] ? 8'd128 - {4'b0, scaled[8:5]} : 8'd128 + {4'b0, scaled[8:5]};
    endfunction

    always_comb begin
        left_duty_o = mix_pwm(route[4] ? pulse1_sample : 5'sd0,
                              route[5] ? pulse2_sample : 5'sd0,
                              route[6] ? wave_sample : 5'sd0,
                              route[7] ? noise_sample : 5'sd0, gain[6:4]);
        right_duty_o = mix_pwm(route[0] ? pulse1_sample : 5'sd0,
                               route[1] ? pulse2_sample : 5'sd0,
                               route[2] ? wave_sample : 5'sd0,
                               route[3] ? noise_sample : 5'sd0, gain[2:0]);

        if (pulse1_sel) rdata_o = pulse1_rdata;
        else if (pulse2_sel) rdata_o = pulse2_rdata;
        else if (wave_reg_sel) rdata_o = wave_reg_rdata;
        else if (wave_ram_sel) rdata_o = wave_ram_rdata;
        else if (noise_sel) rdata_o = noise_rdata;
        else begin
            case (addr_i)
                7'h24: rdata_o = gain;
                7'h25: rdata_o = route;
                7'h26: rdata_o = {powered, 3'b111, noise_active, wave_active, pulse2_active, pulse1_active};
                default: rdata_o = 8'hFF;
            endcase
        end
    end

    always_ff @(posedge clk_i) begin
        if (!rst_n_i || power_off) begin
            powered <= !rst_n_i;
            frame_step <= 0;
            gain <= 0;
            route <= 0;
        end else if (!powered) begin
            if (wr_i && addr_i == 7'h26 && wdata_i[7]) powered <= 1;
        end else begin
            if (frame_tick_i) frame_step <= frame_step + 1'b1;
            if (wr_i && addr_i == 7'h24) gain <= wdata_i;
            if (wr_i && addr_i == 7'h25) route <= wdata_i;
        end
    end
endmodule

module gb_apu_pulse_channel #(
    parameter bit HAS_SWEEP = 0
) (
    input logic clk_i, reset_i, dot_ce_i, frame_tick_i, wr_i,
    input logic [2:0] frame_step_i, addr_i,
    input logic [7:0] wdata_i,
    output logic [7:0] rdata_o,
    output logic active_o,
    output logic signed [4:0] sample_o
);
    logic length_enable;
    logic [1:0] duty;
    logic [7:0] envelope;
    logic [10:0] period;
    logic [13:0] timer;
    logic [6:0] length;
    logic [2:0] phase, env_count;
    logic [3:0] volume;
    logic high_sample;

    logic [6:0] sweep;
    logic [10:0] sweep_shadow;
    logic [3:0] sweep_count;
    logic sweep_enabled, sweep_negated, sweep_check_pending;

    wire dac_on = |envelope[7:3];
    wire [13:0] reload = (14'd2048 - {3'b0, period}) << 2;
    wire length_tick = frame_tick_i && !frame_step_i[0];
    wire sweep_tick = frame_tick_i && frame_step_i[1:0] == 2'b10;
    wire [3:0] sweep_pace = sweep[6:4] == 0 ? 4'd8 : {1'b0, sweep[6:4]};
    wire [11:0] sweep_delta = {1'b0, sweep_shadow} >> sweep[2:0];
    wire [11:0] sweep_result = sweep[3] ? {1'b0, sweep_shadow} - sweep_delta :
                                                        {1'b0, sweep_shadow} + sweep_delta;

    always_comb begin
        case (addr_i)
            0: rdata_o = HAS_SWEEP ? {1'b1, sweep} : 8'hFF;
            1: rdata_o = {duty, 6'h3F};
            2: rdata_o = envelope;
            4: rdata_o = {1'b1, length_enable, 6'h3F};
            default: rdata_o = 8'hFF;
        endcase
        case (duty)
            0: high_sample = phase == 7;
            1: high_sample = phase == 0 || phase == 7;
            2: high_sample = phase == 0 || phase >= 5;
            default: high_sample = phase >= 1 && phase <= 6;
        endcase
        sample_o = 0;
        if (active_o)
            sample_o = high_sample ? $signed({1'b0, volume}) : -$signed({1'b0, volume});
    end

    always_ff @(posedge clk_i) begin
        if (reset_i) begin
            active_o <= 0;
            length_enable <= 0;
            duty <= 0;
            envelope <= 0;
            period <= 0;
            timer <= 0;
            length <= 0;
            phase <= 0;
            env_count <= 0;
            volume <= 0;
            sweep <= 0;
            sweep_shadow <= 0;
            sweep_count <= 0;
            sweep_enabled <= 0;
            sweep_negated <= 0;
            sweep_check_pending <= 0;
        end else begin
            if (dot_ce_i && active_o) begin
                if (timer == 0) begin
                    timer <= reload - 1'b1;
                    phase <= phase + 1'b1;
                end else timer <= timer - 1'b1;
            end
            if (frame_tick_i) begin
                if (length_tick && length_enable && length != 0) begin
                    length <= length - 1'b1;
                    if (length == 1) active_o <= 0;
                end
                if (frame_step_i == 7 && active_o && envelope[2:0] != 0) begin
                    if (env_count <= 1) begin
                        env_count <= envelope[2:0];
                        if (envelope[3] && volume < 15) volume <= volume + 1'b1;
                        if (!envelope[3] && volume > 0) volume <= volume - 1'b1;
                    end else env_count <= env_count - 1'b1;
                end
            end
            if (HAS_SWEEP) begin
                // Trigger and writeback both check overflow from the new shadow
                // on the next FPGA clock, sharing the sweep arithmetic.
                if (sweep_check_pending) begin
                    sweep_check_pending <= 0;
                    if (sweep_result[11]) active_o <= 0;
                    if (sweep[3]) sweep_negated <= 1;
                end
                if (sweep_tick) begin
                    if (sweep_count > 1) sweep_count <= sweep_count - 1'b1;
                    else begin
                        sweep_count <= sweep_pace;
                        if (sweep_enabled && sweep[6:4] != 0 && sweep[2:0] != 0) begin
                            if (sweep[3]) sweep_negated <= 1;
                            if (sweep_result[11]) active_o <= 0;
                            else begin
                                sweep_shadow <= sweep_result[10:0];
                                period <= sweep_result[10:0];
                                sweep_check_pending <= 1;
                            end
                        end
                    end
                end
            end
            if (wr_i) begin
                case (addr_i)
                    0: if (HAS_SWEEP) begin
                        sweep <= wdata_i[6:0];
                        if (sweep_negated && !wdata_i[3]) active_o <= 0;
                    end
                    1: begin
                        duty <= wdata_i[7:6];
                        length <= 7'd64 - {1'b0, wdata_i[5:0]};
                    end
                    2: begin
                        envelope <= wdata_i;
                        if (!(|wdata_i[7:3])) active_o <= 0;
                    end
                    3: period[7:0] <= wdata_i;
                    4: begin
                        period[10:8] <= wdata_i[2:0];
                        length_enable <= wdata_i[6];
                        if (wdata_i[7]) begin
                            active_o <= dac_on;
                            if (length == 0 || (length_tick && length_enable && length == 1))
                                length <= 64;
                            volume <= envelope[7:4];
                            env_count <= envelope[2:0];
                            timer <= ((14'd2048 - {3'b0, wdata_i[2:0], period[7:0]}) << 2) - 1'b1;
                            if (HAS_SWEEP) begin
                                sweep_shadow <= {wdata_i[2:0], period[7:0]};
                                sweep_count <= sweep_pace;
                                sweep_enabled <= |{sweep[6:4], sweep[2:0]};
                                sweep_negated <= 0;
                                sweep_check_pending <= sweep[2:0] != 0;
                            end
                        end
                    end
                    default: ;
                endcase
            end
        end
    end
endmodule
