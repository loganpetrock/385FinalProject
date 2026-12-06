`timescale 1ns / 1ps
module tb_gb_audio_test_tone;
    logic clk = 0;
    always #5 clk = ~clk;
    logic rst_n = 0, left_enable = 0, right_enable = 0;
    logic left_pwm, right_pwm;
    logic [7:0] left_game_duty = 128, right_game_duty = 128;

    // Shorter tone periods for quick simulation; the carrier is unchanged.
    gb_audio_test_tone #(.CLK_HZ(1_000_000), .LEFT_HZ(500), .RIGHT_HZ(800)) dut (
        .clk_i(clk), .rst_n_i(rst_n), .left_enable_i(left_enable),
        .right_enable_i(right_enable),
        .left_game_duty_i(left_game_duty), .right_game_duty_i(right_game_duty),
        .left_pwm_o(left_pwm), .right_pwm_o(right_pwm)
    );

    task automatic check_periods(input bit left_on, right_on);
        int left_count, right_count;
        bit left_low = 0, left_high = 0, right_low = 0, right_high = 0;
        repeat (48) begin
            left_count = 0;
            right_count = 0;
            repeat (256) begin
                @(negedge clk);
                if ($isunknown({left_pwm, right_pwm})) $fatal(1, "Unknown PWM output");
                left_count += int'(left_pwm);
                right_count += int'(right_pwm);
            end
            if (!left_on && left_count != int'(left_game_duty)) $fatal(1, "Wrong left game duty");
            if (!right_on && right_count != int'(right_game_duty)) $fatal(1, "Wrong right game duty");
            if (left_on && !(left_count inside {126, 130})) $fatal(1, "Bad left duty");
            if (right_on && !(right_count inside {126, 130})) $fatal(1, "Bad right duty");
            left_low   |= left_count == 126;
            left_high  |= left_count == 130;
            right_low  |= right_count == 126;
            right_high |= right_count == 130;
        end
        if (left_on && !(left_low && left_high)) $fatal(1, "No left tone");
        if (right_on && !(right_low && right_high)) $fatal(1, "No right tone");
    endtask

    task automatic align_pwm;
        do @(negedge clk); while (dut.carrier != 8'd1);
    endtask

    initial begin
        repeat (3) @(negedge clk);
        if ({left_pwm, right_pwm} !== 2'b00) $fatal(1, "Reset outputs");
        rst_n = 1;
        align_pwm();
        check_periods(0, 0);
        left_game_duty = 131;
        right_game_duty = 125;
        align_pwm();
        align_pwm();
        check_periods(0, 0);
        left_enable = 1;
        align_pwm();
        align_pwm();
        check_periods(1, 0);
        left_enable = 0;
        right_enable = 1;
        align_pwm();
        align_pwm();
        check_periods(0, 1);
        left_enable = 1;
        align_pwm();
        align_pwm();
        check_periods(1, 1);
        $display("PASS: stereo game PWM, independent test tones and full-period duty");
        $finish;
    end
endmodule
