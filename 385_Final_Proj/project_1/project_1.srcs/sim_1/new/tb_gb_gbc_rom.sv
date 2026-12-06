`timescale 1ns / 1ps

// Generic GBC ROM simulation harness for gb_gbc_core.
// Loads a raw .gb/.gbc binary via +ROM=<path>, runs for +FRAMES=<n> frames
// (default 5), and dumps the rendered 160x144 RGB framebuffer to +OUT=<path>.
// +VRAM_OUT=<path> optionally dumps both VRAM banks from the same capture.
// +EXPECT_AUDIO requires the ROM to produce changing audio duty.
// +EXPECT_NOISE also requires a routed channel 4 waveform.
// +EXPECT_HRAM_MARKER=<hex> checks a diagnostic ROM's result at FF80.
module tb_gb_gbc_rom;
    logic clk = 1'b0;
    always #5 clk = ~clk; // 100 MHz

    logic        rst_n;
    logic [7:0]  buttons_low;
    logic        pixel_we;
    logic [14:0] pixel_addr;
    logic [14:0] pixel_color;
    logic        row_done, frame_done;
    logic [7:0]  audio_left, audio_right;
    logic [15:0] prev_audio;
    int audio_transitions;
    logic signed [4:0] prev_noise;
    int noise_transitions;

    logic        cart_read;
    logic [23:0] cart_addr;
    logic [7:0]  cart_data;
    logic        cart_ready;

    // Up to 2 MiB ROM buffer
    localparam int MAX_ROM = 2 * 1024 * 1024;
    byte unsigned rom_mem [0:MAX_ROM-1];
    int rom_size;

    // 160x144 RGB555 framebuffer mirror
    logic [14:0] fb [0:23039];

    gb_gbc_core #(
        .USE_MBC5         (1'b1),
        .ENABLE_BOOT_STUB (1'b1),
        .ENABLE_CLK_DIV   (1'b1),
        .FAST_SIM_DIV     (1'b1)
    ) dut (
        .clk_i                 (clk),
        .rst_n_i               (rst_n),
        .buttons_pressed_low_i (buttons_low),
        .pixel_we_o            (pixel_we),
        .pixel_addr_o          (pixel_addr),
        .pixel_color_o         (pixel_color),
        .row_done_o            (row_done),
        .frame_done_o          (frame_done),
        .audio_left_duty_o     (audio_left),
        .audio_right_duty_o    (audio_right),
        .cartridge_read_o      (cart_read),
        .cartridge_addr_o      (cart_addr),
        .cartridge_data_i      (cart_data),
        .cartridge_ready_i     (cart_ready)
    );

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            prev_audio <= {8'd128, 8'd128};
            audio_transitions <= 0;
            prev_noise <= 0;
            noise_transitions <= 0;
        end else begin
            prev_audio <= {audio_left, audio_right};
            if (prev_audio != {audio_left, audio_right})
                audio_transitions <= audio_transitions + 1;
            prev_noise <= dut.apu.noise_sample;
            if (prev_noise != dut.apu.noise_sample && dut.apu.noise_active &&
                (dut.apu.route[7] || dut.apu.route[3]))
                noise_transitions <= noise_transitions + 1;
        end
    end

    // Behavioral cartridge ROM responder with optional multi-cycle DDR3 miss latency (+DDR_LAT=N)
    int ddr_lat;
    int lat_cnt;
    logic [23:0] lat_addr;
    logic [19:0] cache_tag;
    logic        cache_valid;
    logic        req_active;

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            cart_data   <= 8'hFF;
            cart_ready  <= 1'b0;
            lat_cnt     <= 0;
            lat_addr    <= 24'h0;
            cache_tag   <= 20'h0;
            cache_valid <= 1'b0;
            req_active  <= 1'b0;
        end else if (ddr_lat == 0) begin
            cart_ready <= cart_read;
            if (cart_read) begin
                if (int'(cart_addr) < rom_size)
                    cart_data <= rom_mem[cart_addr];
                else
                    cart_data <= 8'hFF;
            end
        end else begin
            if (!cart_read) begin
                cart_ready <= 1'b0;
                req_active <= 1'b0;
            end else if (!req_active || (cart_addr != lat_addr)) begin
                req_active <= 1'b1;
                lat_addr   <= cart_addr;
                cart_ready <= 1'b0;
                if (cache_valid && (cache_tag == cart_addr[23:4]))
                    lat_cnt <= 2; // 2-cycle cache hit (matches CDC + bridge)
                else
                    lat_cnt <= ddr_lat; // multi-cycle DDR3 miss
            end else if (lat_cnt > 0) begin
                lat_cnt <= lat_cnt - 1;
                if (lat_cnt == 1) begin
                    cache_tag   <= lat_addr[23:4];
                    cache_valid <= 1'b1;
                    cart_data   <= (int'(lat_addr) < rom_size) ? rom_mem[lat_addr] : 8'hFF;
                    cart_ready  <= 1'b1;
                end
            end
        end
    end

    // Capture framebuffer writes
    always_ff @(posedge clk) begin
        if (pixel_we && pixel_addr < 15'd23040) begin
            fb[pixel_addr] <= pixel_color;
        end
    end

    // Telemetry
    int frame_count;
    int non_white_pixels;
    int non_black_pixels;
    bit saw_entry_0100;
    bit saw_vblank_irq;
    bit saw_lcd_write;

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            frame_count    <= 0;
            saw_entry_0100 <= 0;
            saw_vblank_irq <= 0;
            saw_lcd_write  <= 0;
        end else begin
            if (frame_done) begin
                frame_count <= frame_count + 1;
                if (((frame_count + 1) % 10) == 0)
                    $display("Frame %0d: PC=0x%04h LCDC=0x%02h dbl=%0b hdma=%0b bank=%0d SCX=%0d SCY=%0d",
                             frame_count + 1, dut.cpu_addr, dut.ppu.lcdc,
                             dut.double_speed, dut.dma.hdma_active, dut.mbc5.rom_bank,
                             dut.ppu.scx, dut.ppu.scy);
            end
            if (dut.cpu_addr == 16'h0100 && dut.cpu_m1 && dut.cpu_rd)
                saw_entry_0100 <= 1'b1;
            if (dut.vblank_irq)
                saw_vblank_irq <= 1'b1;
            if (dut.ppu_reg_sel && dut.bus_wr_pulse)
                saw_lcd_write <= 1'b1;
        end
    end

    string rom_path;
    string out_path;
    string vram_out_path;
    int target_frames;
    int startup_cycles;
    int fd, nread, i;
    logic [7:0] expected_hram_marker;

    initial begin
        if (!$value$plusargs("ROM=%s", rom_path))
            rom_path = "C:/dev/385FinalProject/385_Final_Proj/project_1/roms/legal_targets/cgb-acid2/cgb-acid2.gbc";
        if (!$value$plusargs("OUT=%s", out_path))
            out_path = "frame_out.ppm";
        if (!$value$plusargs("VRAM_OUT=%s", vram_out_path))
            vram_out_path = "";
        if (!$value$plusargs("FRAMES=%d", target_frames))
            target_frames = 5;
        if (!$value$plusargs("STARTUP_CYCLES=%d", startup_cycles))
            startup_cycles = 200000;
        if (!$value$plusargs("DDR_LAT=%d", ddr_lat))
            ddr_lat = 0;

        for (i = 0; i < MAX_ROM; i++) rom_mem[i] = 8'hFF;
        for (i = 0; i < 23040; i++) fb[i] = 15'h0000;

        fd = $fopen(rom_path, "rb");
        if (fd == 0) begin
            $fatal(1, "ERROR: Could not open ROM file: %s", rom_path);
        end
        rom_size = $fread(rom_mem, fd);
        $fclose(fd);
        $display("Loaded ROM %s (%0d bytes)", rom_path, rom_size);

        rst_n       = 1'b0;
        buttons_low = 8'hFF;
        repeat (10) @(posedge clk);
        rst_n = 1'b1;

        // Run until target_frames complete or timeout
        begin : run_loop
            automatic int cycles = 0;
            // Some ROMs initialize resources with the LCD off for many frames.
            automatic int max_cycles = target_frames * 350000 + startup_cycles;
            automatic bit press_start = $test$plusargs("PRESS_START");
            automatic bit mario_play  = $test$plusargs("MARIO_PLAY");
            while (frame_count < target_frames && cycles < max_cycles) begin
                @(posedge clk);
                cycles++;
                buttons_low = 8'hFF;
                if (mario_play) begin
                    // Use A for the file and map screens. Start opens Copy/Clear
                    // on the file screen.
                    if ((frame_count >= 165 && frame_count <= 172) ||
                        (frame_count >= 210 && frame_count <= 217) ||
                        (frame_count >= 255 && frame_count <= 262) ||
                        (frame_count >= 295 && frame_count <= 302))
                        buttons_low = 8'h7F; // Start
                    else if ((frame_count >= 190 && frame_count <= 195) ||
                             (frame_count >= 235 && frame_count <= 240) ||
                             (frame_count >= 275 && frame_count <= 280) ||
                             (frame_count >= 345 && frame_count <= 350) ||
                             (frame_count >= 385 && frame_count <= 392) ||
                             (frame_count >= 440 && frame_count <= 447) ||
                             (frame_count >= 520 && frame_count <= 527))
                        buttons_low = 8'hEF; // A button
                end else if (press_start &&
                    ((frame_count >= 40 && frame_count <= 45) ||
                     (frame_count >= 80 && frame_count <= 85) ||
                     (frame_count >= 115 && frame_count <= 120))) begin
                    buttons_low = 8'h7F; // Start pressed
                end
            end
            $display("Stopped after %0d cycles, frames=%0d, entry_0100=%0b, vblank_irq=%0b, lcd_wr=%0b, PC=0x%04h, LCDC=0x%02h, LY=%0d, cgb_pal=%0b",
                     cycles, frame_count, saw_entry_0100, saw_vblank_irq, saw_lcd_write,
                     dut.cpu_addr, dut.ppu.lcdc, dut.ppu.ly, dut.ppu.cgb_pal_written);
        end

        non_white_pixels = 0;
        non_black_pixels = 0;
        for (i = 0; i < 23040; i++) begin
            if (fb[i] != 15'h7FFF) non_white_pixels++;
            if (fb[i] != 15'h0000) non_black_pixels++;
        end
        $display("Framebuffer stats: non_white=%0d, non_black=%0d (of 23040)", non_white_pixels, non_black_pixels);

        // Write ASCII PPM (P3) so any viewer or Python script can inspect it
        fd = $fopen(out_path, "w");
        if (fd != 0) begin
            $fwrite(fd, "P3\n160 144\n255\n");
            for (i = 0; i < 23040; i++) begin
                int r8, g8, b8;
                r8 = {fb[i][14:10], fb[i][14:12]};
                g8 = {fb[i][9:5],   fb[i][9:7]};
                b8 = {fb[i][4:0],   fb[i][4:2]};
                $fwrite(fd, "%0d %0d %0d\n", r8, g8, b8);
            end
            $fclose(fd);
            $display("Wrote PPM frame to %s", out_path);
        end
        if (vram_out_path != "") begin
            $writememh(vram_out_path, dut.VRAM_0.mem);
            $display("Wrote the two VRAM banks to %s", vram_out_path);
        end

        if (!saw_entry_0100) $fatal(1, "FAIL: CPU never reached 0x0100!");
        if (frame_count < target_frames) $fatal(1, "FAIL: Timed out waiting for %0d frames!", target_frames);
        if ($value$plusargs("EXPECT_HRAM_MARKER=%h", expected_hram_marker) &&
            dut.hram[0] !== expected_hram_marker)
            $fatal(1, "FAIL: FF80 result %h, expected %h", dut.hram[0], expected_hram_marker);
        $display("Stereo audio duty transitions: %0d", audio_transitions);
        $display("Routed noise sample transitions: %0d", noise_transitions);
        if ($test$plusargs("EXPECT_AUDIO") && audio_transitions < 10)
            $fatal(1, "FAIL: Expected changing stereo audio duty");
        if ($test$plusargs("EXPECT_NOISE") && noise_transitions < 10)
            $fatal(1, "FAIL: Expected a changing noise waveform routed to audio");
        $display("PASS: GBC ROM simulation completed %0d frames", frame_count);
        $finish;
    end
endmodule
