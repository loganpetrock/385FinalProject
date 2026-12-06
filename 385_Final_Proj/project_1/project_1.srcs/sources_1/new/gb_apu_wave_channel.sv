`timescale 1ns / 1ps

module gb_apu_wave_channel (
    input logic clk_i, rst_n_i, reset_i, dot_ce_i, frame_tick_i,
    input logic [2:0] frame_step_i,
    input logic reg_wr_i, ram_wr_i,
    input logic [3:0] addr_i,
    input logic [7:0] wdata_i,
    output logic [7:0] reg_rdata_o, ram_rdata_o,
    output logic active_o,
    output logic signed [4:0] sample_o
);
    logic [7:0] wave_ram [0:15];
    logic dac_enabled, length_enable;
    logic [1:0] output_level;
    logic [8:0] length;
    logic [10:0] period;
    logic [12:0] timer;
    logic [4:0] sample_index;
    logic [3:0] sample_buffer;

    wire [4:0] next_sample_index = sample_index + 1'b1;
    wire [7:0] next_sample_byte = wave_ram[next_sample_index[4:1]];
    // CGB routes CPU accesses to the current playback byte while active.
    wire [3:0] ram_addr = active_o ? sample_index[4:1] : addr_i;
    assign ram_rdata_o = wave_ram[ram_addr];

    wire length_tick = frame_tick_i && !frame_step_i[0];
    wire next_step_odd = frame_step_i[0] ^ frame_tick_i;
    wire [8:0] length_ticked = length_tick && length_enable && length != 0 ?
                               length - 1'b1 : length;
    wire extra_length_clock = next_step_odd && !length_enable && wdata_i[6] &&
                              length_ticked != 0;
    wire [8:0] control_length = extra_length_clock ? length_ticked - 1'b1 : length_ticked;

    always_comb begin
        case (addr_i)
            4'hA: reg_rdata_o = {dac_enabled, 7'h7F};
            4'hC: reg_rdata_o = {1'b1, output_level, 5'h1F};
            4'hE: reg_rdata_o = {1'b1, length_enable, 6'h3F};
            default: reg_rdata_o = 8'hFF;
        endcase

        // Apply the digital level shift, then center each range for PWM.
        sample_o = 0;
        if (active_o) begin
            case (output_level)
                1: sample_o = 5'($signed({1'b0, sample_buffer, 1'b0}) - 6'sd15);
                2: sample_o = $signed({1'b0, sample_buffer[3:1], 1'b0}) - 5'sd7;
                3: sample_o = $signed({2'b00, sample_buffer[3:2], 1'b0}) - 5'sd3;
                default: sample_o = 0;
            endcase
        end
    end

    // NR52 power changes clear playback state while preserving wave RAM.
    always_ff @(posedge clk_i) begin
        if (!rst_n_i) begin
            for (int i = 0; i < 16; i++) wave_ram[i] <= 8'hFF;
        end else if (ram_wr_i) begin
            wave_ram[ram_addr] <= wdata_i;
        end
    end

    always_ff @(posedge clk_i) begin
        if (reset_i) begin
            active_o <= 0;
            dac_enabled <= 0;
            length_enable <= 0;
            output_level <= 0;
            length <= 0;
            period <= 0;
            timer <= 0;
            sample_index <= 0;
            sample_buffer <= 0;
        end else begin
            if (dot_ce_i && active_o) begin
                if (timer == 0) begin
                    timer <= ((13'd2048 - {2'b00, period}) << 1) - 1'b1;
                    sample_index <= next_sample_index;
                    sample_buffer <= next_sample_index[0] ? next_sample_byte[3:0] :
                                                             next_sample_byte[7:4];
                end else timer <= timer - 1'b1;
            end

            length <= length_ticked;
            if (length_ticked == 0 && length != 0) active_o <= 0;
            if (reg_wr_i) begin
                case (addr_i)
                    4'hA: begin
                        dac_enabled <= wdata_i[7];
                        if (!wdata_i[7]) active_o <= 0;
                    end
                    4'hB: length <= 9'd256 - {1'b0, wdata_i};
                    4'hC: output_level <= wdata_i[6:5];
                    4'hD: period[7:0] <= wdata_i;
                    4'hE: begin
                        length_enable <= wdata_i[6];
                        period[10:8] <= wdata_i[2:0];
                        length <= control_length;
                        if (extra_length_clock && control_length == 0) active_o <= 0;
                        if (wdata_i[7]) begin
                            active_o <= dac_enabled;
                            if (control_length == 0)
                                length <= next_step_odd && wdata_i[6] ? 9'd255 : 9'd256;
                            // Restart at index 0 and keep the buffered value until
                            // the delayed fetch of index 1.
                            sample_index <= 0;
                            timer <= ((13'd2048 - {2'b00, wdata_i[2:0], period[7:0]}) << 1)
                                     + 13'd5;
                        end
                    end
                    default: ;
                endcase
            end
        end
    end
endmodule
