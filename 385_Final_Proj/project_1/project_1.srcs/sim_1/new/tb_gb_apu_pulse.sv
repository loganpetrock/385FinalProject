`timescale 1ns / 1ps

module tb_gb_apu_pulse;
    logic clk = 0;
    always #5 clk = ~clk;
    logic rst_n = 0, dot_ce = 0, frame_tick = 0, wr = 0;
    logic [6:0] addr = 7'h26;
    logic [7:0] wdata = 0, rdata, left_duty, right_duty;

    gb_apu_pulse dut (
        .clk_i(clk), .rst_n_i(rst_n), .dot_ce_i(dot_ce), .frame_tick_i(frame_tick),
        .wr_i(wr), .addr_i(addr), .wdata_i(wdata), .rdata_o(rdata),
        .left_duty_o(left_duty), .right_duty_o(right_duty)
    );

    task automatic write_reg(input logic [6:0] reg_addr, input logic [7:0] value);
        addr = reg_addr;
        wdata = value;
        wr = 1;
        @(negedge clk);
        wr = 0;
    endtask

    task automatic check_reg(input logic [6:0] reg_addr, input logic [7:0] expected);
        addr = reg_addr;
        #1;
        if (rdata !== expected)
            $fatal(1, "FF%02h read %02h, expected %02h", reg_addr, rdata, expected);
    endtask

    task automatic check_duty(input logic [7:0] expected_left, expected_right);
        if ({left_duty, right_duty} !== {expected_left, expected_right})
            $fatal(1, "PWM duty %0d/%0d, expected %0d/%0d",
                    left_duty, right_duty, expected_left, expected_right);
    endtask

    task automatic tick_frame(input int ticks);
        frame_tick = 1;
        repeat (ticks) @(negedge clk);
        frame_tick = 0;
        @(negedge clk); // Allow the follow-up sweep overflow check to complete.
    endtask

    task automatic tick_dots(input int dots);
        dot_ce = 1;
        repeat (dots) @(negedge clk);
        dot_ce = 0;
    endtask

    initial begin
        repeat (2) @(negedge clk);
        rst_n = 1;
        check_reg(7'h26, 8'hF0);
        check_duty(128, 128);
        write_reg(7'h26, 0);
        write_reg(7'h24, 8'h77);
        check_reg(7'h24, 0);
        check_reg(7'h26, 8'h70);
        write_reg(7'h26, 8'h80);
        write_reg(7'h24, 8'h73);
        write_reg(7'h25, 8'h20);
        write_reg(7'h16, 8'hBF); // 50% duty, length 1
        write_reg(7'h17, 8'hA1); // volume 10, decrease every envelope tick
        write_reg(7'h18, 8'hFF);
        write_reg(7'h19, 8'h87); // period 2047, four dots per duty step
        check_reg(7'h26, 8'hF2);
        check_duty(131, 128);
        write_reg(7'h25, 8'h22);
        check_duty(131, 129);
        dot_ce = 1;
        repeat (3) @(negedge clk);
        check_duty(131, 129);
        @(negedge clk);
        dot_ce = 0;
        check_duty(125, 127);
        frame_tick = 1;
        repeat (8) @(negedge clk);
        frame_tick = 0;
        check_duty(126, 127);
        write_reg(7'h19, 8'h47); // enable length without retriggering
        frame_tick = 1;
        @(negedge clk);
        frame_tick = 0;
        check_reg(7'h26, 8'hF0);
        check_duty(128, 128);
        write_reg(7'h19, 8'h87);
        check_reg(7'h26, 8'hF2);
        write_reg(7'h17, 0);
        check_reg(7'h26, 8'hF0);
        check_duty(128, 128);

        write_reg(7'h26, 0);
        write_reg(7'h26, 8'h80);
        check_reg(7'h10, 8'h80);
        write_reg(7'h24, 8'h77);
        write_reg(7'h25, 8'h12); // Channel 1 left, channel 2 right
        write_reg(7'h11, 8'h80);
        write_reg(7'h12, 8'hF0);
        write_reg(7'h13, 8'h20);
        write_reg(7'h10, 8'h11);
        check_reg(7'h10, 8'h91);
        write_reg(7'h14, 8'h83); // 800, sweep increases by half
        write_reg(7'h16, 8'h80);
        write_reg(7'h17, 8'hF0);
        write_reg(7'h19, 8'h80);
        check_reg(7'h26, 8'hF3);
        check_duty(132, 132);
        write_reg(7'h25, 8'h33);
        check_duty(136, 136);

        write_reg(7'h13, 0); // Direct frequency writes leave the shadow intact.
        tick_frame(3);
        if (dut.pulse1.period !== 11'd1200) $fatal(1, "Positive sweep did not use the shadow period");
        check_reg(7'h26, 8'hF3);
        tick_frame(4);
        if (dut.pulse1.period !== 11'd1800) $fatal(1, "Sweep did not apply second period");
        check_reg(7'h26, 8'hF2); // Second overflow check disables only CH1.
        check_duty(132, 132);

        write_reg(7'h10, 8'h01);
        write_reg(7'h13, 8'hDC);
        write_reg(7'h14, 8'h85); // 1500 + 750 overflows at trigger, even with pace 0.
        @(negedge clk);
        check_reg(7'h26, 8'hF2);
        write_reg(7'h10, 8'h19);
        write_reg(7'h13, 8'h20);
        write_reg(7'h14, 8'h83);
        tick_frame(4);
        if (dut.pulse1.period !== 11'd400) $fatal(1, "Negative sweep did not update the period");
        check_reg(7'h26, 8'hF3);
        write_reg(7'h10, 8'h11);
        check_reg(7'h26, 8'hF2);

        write_reg(7'h26, 0);
        write_reg(7'h30, 8'h1F);
        write_reg(7'h31, 8'h0C);
        check_reg(7'h31, 8'h0C);
        write_reg(7'h1A, 8'h80); // Sound registers stay locked while powered down.
        check_reg(7'h1A, 8'h7F);
        write_reg(7'h26, 8'h80);
        check_reg(7'h30, 8'h1F);
        write_reg(7'h24, 8'h77);
        write_reg(7'h25, 8'h40); // Wave on the left only.
        write_reg(7'h1C, 8'h20);
        check_reg(7'h1C, 8'hBF);
        write_reg(7'h1D, 8'hFF);
        write_reg(7'h1E, 8'h87);
        check_reg(7'h26, 8'hF0); // Trigger requires DAC on.
        write_reg(7'h1A, 8'h80);
        check_reg(7'h1A, 8'hFF);
        write_reg(7'h1B, 8'hFF); // One length tick.
        write_reg(7'h1E, 8'hC7);
        check_reg(7'h26, 8'hF4);
        check_reg(7'h3F, 8'h1F); // Active RAM reads alias the playback byte.
        check_duty(124, 128); // The old zero sample survives the trigger.
        dot_ce = 1;
        repeat (7) @(negedge clk);
        check_duty(124, 128);
        @(negedge clk);
        dot_ce = 0;
        check_duty(132, 128); // Sample index 1, the first byte's low nibble.
        write_reg(7'h1C, 8'h40);
        check_duty(130, 128);
        write_reg(7'h1C, 8'h60);
        check_duty(129, 128);
        write_reg(7'h1C, 8'h00);
        check_duty(128, 128);
        write_reg(7'h1C, 8'h20);
        write_reg(7'h25, 8'h44);
        check_duty(132, 132);
        dot_ce = 1;
        repeat (2) @(negedge clk);
        dot_ce = 0;
        check_duty(124, 124); // Sample index 2, next byte's high nibble.
        write_reg(7'h3F, 8'hA5); // Writes go to the currently playing byte.
        check_duty(124, 124); // RAM writes do not replace the active sample.
        tick_frame(1);
        check_reg(7'h26, 8'hF0);
        check_duty(128, 128);
        check_reg(7'h31, 8'hA5);
        check_reg(7'h3F, 8'hFF);
        write_reg(7'h1E, 8'h87);
        check_reg(7'h26, 8'hF4);
        write_reg(7'h1A, 0);
        check_reg(7'h26, 8'hF0);
        write_reg(7'h26, 0);
        check_reg(7'h31, 8'hA5);
        check_reg(7'h1C, 8'h9F);

        write_reg(7'h21, 8'hF1);
        check_reg(7'h21, 0);
        write_reg(7'h26, 8'h80);
        write_reg(7'h24, 8'h77);
        write_reg(7'h25, 8'h80);
        write_reg(7'h20, 8'h3F); // One length tick
        check_reg(7'h20, 8'hFF);
        write_reg(7'h23, 8'h80);
        check_reg(7'h26, 8'hF0); // DAC off prevents trigger.
        write_reg(7'h21, 8'hF1);
        check_reg(7'h21, 8'hF1);
        write_reg(7'h22, 0);
        check_reg(7'h22, 0);
        write_reg(7'h23, 8'h80);
        check_reg(7'h26, 8'hF8);
        check_duty(124, 128);
        tick_dots(119);
        check_duty(124, 128);
        tick_dots(1); // 15 shifts at eight dots per shift.
        check_duty(132, 128);
        write_reg(7'h25, 8'h88);
        check_duty(132, 132);
        tick_frame(16);
        check_duty(131, 131); // Envelope has decreased from 15 to 13.
        write_reg(7'h23, 8'h40);
        check_reg(7'h23, 8'hFF);
        tick_frame(1);
        check_reg(7'h26, 8'hF0);
        check_duty(128, 128);

        write_reg(7'h21, 8'hF0);
        write_reg(7'h22, 8'h23); // (16 * 3) << 2 = 192 dots
        write_reg(7'h23, 8'h80);
        tick_dots(191);
        if (dut.noise_channel.lfsr !== 15'h0000) $fatal(1, "Noise shifted before its divider elapsed");
        tick_dots(1);
        if (dut.noise_channel.lfsr !== 15'h4000) $fatal(1, "Noise divider did not shift the LFSR");
        write_reg(7'h22, 8'hE0);
        tick_dots(256);
        if (dut.noise_channel.lfsr !== 15'h4000) $fatal(1, "High clock shift did not stop the LFSR");

        write_reg(7'h22, 8'h08);
        write_reg(7'h23, 8'h80);
        check_duty(124, 124); // Retrigger resets the LFSR.
        tick_dots(55);
        check_duty(124, 124);
        tick_dots(1); // Seven shifts in short mode.
        check_duty(132, 132);

        write_reg(7'h11, 8'h80);
        write_reg(7'h12, 8'hF0);
        write_reg(7'h14, 8'h80);
        write_reg(7'h16, 8'h80);
        write_reg(7'h17, 8'hF0);
        write_reg(7'h19, 8'h80);
        for (int i = 0; i < 16; i++) write_reg(7'h30 + 7'(i), 8'hFF);
        write_reg(7'h1A, 8'h80);
        write_reg(7'h1C, 8'h20);
        write_reg(7'h1D, 8'hFF);
        write_reg(7'h1E, 8'h87);
        write_reg(7'h25, 8'hFF);
        tick_dots(8);
        check_reg(7'h26, 8'hFF);
        check_duty(143, 143); // All four full-volume samples add without wrapping.
        write_reg(7'h21, 0);
        check_reg(7'h26, 8'hF7);
        check_duty(139, 139);
        $display("PASS: all four channels, stereo mix, noise divider, LFSR modes and envelope");
        $finish;
    end
endmodule
