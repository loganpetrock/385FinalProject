`timescale 1ns / 1ps

module gb_mbc3_mapper #(
    parameter int unsigned CLK_HZ = 100_000_000
) (
    input logic clk_i, rst_n_i, has_timer_i, has_ram_i,
    input logic wr_i,
    input logic [15:0] addr_i,
    input logic [7:0] wdata_i,
    output logic [23:0] rom_addr_o,
    output logic [1:0] ram_bank_o,
    output logic ram_enabled_o,
    output logic [7:0] rtc_data_o
);
    localparam int DIV_WIDTH = CLK_HZ > 1 ? $clog2(CLK_HZ) : 1;
    logic [DIV_WIDTH-1:0] divider;
    logic [6:0] rom_bank;
    logic [7:0] selection;
    logic enabled, latch_armed;
    logic [5:0] seconds, minutes;
    logic [4:0] hours;
    logic [8:0] days;
    logic halted, day_carry;
    logic [39:0] snapshot;
    wire rtc_window = enabled && has_timer_i && addr_i >= 16'hA000 && addr_i < 16'hC000;
    wire tick = divider == DIV_WIDTH'(CLK_HZ - 1);

    assign rom_addr_o = {3'b0, addr_i[14] ? rom_bank : 7'd0, addr_i[13:0]};
    assign ram_bank_o = selection[1:0];
    assign ram_enabled_o = enabled && has_ram_i && selection <= 8'h03;

    always_comb begin
        rtc_data_o = 8'hFF;
        if (rtc_window) begin
            case (selection)
                8'h08: rtc_data_o = snapshot[7:0];
                8'h09: rtc_data_o = snapshot[15:8];
                8'h0A: rtc_data_o = snapshot[23:16];
                8'h0B: rtc_data_o = snapshot[31:24];
                8'h0C: rtc_data_o = snapshot[39:32];
                default: ;
            endcase
        end
    end

    always_ff @(posedge clk_i) begin
        if (!rst_n_i) begin
            rom_bank <= 7'd1;
            enabled <= 1'b0;
            selection <= '0;
            latch_armed <= 1'b0;
            divider <= '0;
            seconds <= '0;
            minutes <= '0;
            hours <= '0;
            days <= '0;
            halted <= 1'b0;
            day_carry <= 1'b0;
            snapshot <= '0;
        end else begin
            if (has_timer_i && !halted) begin
                divider <= tick ? '0 : divider + 1'b1;
                if (tick) begin
                    seconds <= seconds == 6'd59 ? 6'd0 : seconds + 1'b1;
                    if (seconds == 6'd59) begin
                        minutes <= minutes == 6'd59 ? 6'd0 : minutes + 1'b1;
                        if (minutes == 6'd59) begin
                            hours <= hours == 5'd23 ? 5'd0 : hours + 1'b1;
                            if (hours == 5'd23) begin
                                days <= days + 1'b1;
                                if (&days) day_carry <= 1'b1;
                            end
                        end
                    end
                end
            end

            if (wr_i) begin
                case (addr_i[15:13])
                    3'b000: enabled <= wdata_i[3:0] == 4'hA;
                    3'b001: rom_bank <= wdata_i[6:0] == 0 ? 7'd1 : wdata_i[6:0];
                    3'b010: selection <= wdata_i;
                    3'b011: begin
                        latch_armed <= wdata_i == 8'h00;
                        if (has_timer_i && latch_armed && wdata_i == 8'h01)
                            snapshot <= {day_carry, halted, 5'b0, days,
                                         3'b0, hours, 2'b0, minutes, 2'b0, seconds};
                    end
                    3'b101: if (rtc_window) begin
                        case (selection)
                            8'h08: begin
                                seconds <= wdata_i[5:0];
                                divider <= '0;
                            end
                            8'h09: minutes <= wdata_i[5:0];
                            8'h0A: hours <= wdata_i[4:0];
                            8'h0B: days[7:0] <= wdata_i;
                            8'h0C: {day_carry, halted, days[8]} <= {wdata_i[7:6], wdata_i[0]};
                            default: ;
                        endcase
                    end
                    default: ;
                endcase
            end
        end
    end
endmodule
