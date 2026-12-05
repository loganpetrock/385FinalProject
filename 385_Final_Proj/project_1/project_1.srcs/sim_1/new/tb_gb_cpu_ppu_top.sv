`timescale 1ns / 1ps

// End-to-end Target Chase regression. Real CPU transactions initialize the
// tiles/map, consume mapped USB keycodes through JOYP, move the player one tile
// per press, collect the target, and produce a rendered frame.
module tb_gb_cpu_ppu_top;
    logic cpu_clk_i = 1'b0;
    logic ppu_clk_i = 1'b0;
    logic rst_n_i = 1'b0;
    logic ppu_start_i = 1'b0;
    logic [31:0] keycode0_i = '0;
    logic [31:0] keycode1_i = '0;
    logic [7:0] buttons_pressed_low;
    logic pixel_we_o;
    logic [14:0] pixel_addr_o;
    logic [14:0] pixel_color_o;
    logic row_done_o;
    logic frame_done_o;

    logic [31:0] tile_writes_seen = '0;
    logic [575:0] map_clear_writes_seen = '0;
    logic [15:0] current_player_addr = '0;
    logic [15:0] current_goal_addr = '0;
    logic old_player_cleared = 1'b0;
    logic initial_player_seen = 1'b0;
    logic initial_goal_seen = 1'b0;
    logic player_pixel_seen = 1'b0;
    logic goal_pixel_seen = 1'b0;
    integer player_updates = 0;
    integer goal_updates = 0;
    integer joyp_reads = 0;
    integer released_joyp_reads = 0;
    integer direction_select_writes = 0;

    gb_keyboard_mapper keyboard_mapper (
        .keycode0_i(keycode0_i),
        .keycode1_i(keycode1_i),
        .buttons_pressed_low_o(buttons_pressed_low)
    );

    gb_cpu_ppu_top dut (
        .cpu_clk_i(cpu_clk_i), .ppu_clk_i(ppu_clk_i),
        .rst_n_i(rst_n_i), .ppu_start_i(ppu_start_i),
        .buttons_pressed_low_i(buttons_pressed_low),
        .pixel_we_o(pixel_we_o), .pixel_addr_o(pixel_addr_o),
        .pixel_color_o(pixel_color_o), .row_done_o(row_done_o),
        .frame_done_o(frame_done_o)
    );

    always #5 cpu_clk_i = ~cpu_clk_i;
    always #7 ppu_clk_i = ~ppu_clk_i;

    always @(negedge cpu_clk_i) begin : monitor_cpu_bus
        integer map_offset;
        logic [7:0] expected_tile_byte;
        if (rst_n_i && dut.cpu_subsystem.cpu_top.mreq_o &&
            dut.cpu_subsystem.cpu_top.wr_o) begin
            if (dut.cpu_subsystem.cpu_top.addr_o >= 16'h8010 &&
                dut.cpu_subsystem.cpu_top.addr_o <= 16'h802F) begin
                if (dut.cpu_subsystem.cpu_top.addr_o < 16'h8020)
                    expected_tile_byte = dut.cpu_subsystem.cpu_top.addr_o[0]
                                         ? 8'h00 : 8'hFF;
                else
                    expected_tile_byte = dut.cpu_subsystem.cpu_top.addr_o[0]
                                         ? 8'hFF : 8'h00;
                if (dut.cpu_subsystem.cpu_top.data_o !== expected_tile_byte)
                    $fatal(1, "Tile byte %04h expected %02h, got %02h",
                           dut.cpu_subsystem.cpu_top.addr_o,
                           expected_tile_byte,
                           dut.cpu_subsystem.cpu_top.data_o);
                tile_writes_seen[
                    dut.cpu_subsystem.cpu_top.addr_o - 16'h8010
                ] = 1'b1;
            end else if (dut.cpu_subsystem.cpu_top.addr_o >= 16'h9800 &&
                         dut.cpu_subsystem.cpu_top.addr_o <= 16'h9A3F) begin
                map_offset = dut.cpu_subsystem.cpu_top.addr_o - 16'h9800;
                if (!initial_player_seen) begin
                    if (dut.cpu_subsystem.cpu_top.data_o == 8'h00)
                        map_clear_writes_seen[map_offset] = 1'b1;
                    else if (dut.cpu_subsystem.cpu_top.data_o == 8'h01) begin
                        if (dut.cpu_subsystem.cpu_top.addr_o !== 16'h992A)
                            $fatal(1, "Initial player expected at 992A, got %04h",
                                   dut.cpu_subsystem.cpu_top.addr_o);
                        if (!(&tile_writes_seen) || !(&map_clear_writes_seen))
                            $fatal(1, "Player written before tile/map initialization");
                        current_player_addr = 16'h992A;
                        initial_player_seen = 1'b1;
                        player_updates = 1;
                    end else begin
                        $fatal(1, "Unexpected initialization value %02h at %04h",
                               dut.cpu_subsystem.cpu_top.data_o,
                               dut.cpu_subsystem.cpu_top.addr_o);
                    end
                end else if (!initial_goal_seen) begin
                    if (dut.cpu_subsystem.cpu_top.data_o !== 8'h02 ||
                        dut.cpu_subsystem.cpu_top.addr_o !== 16'h98A5)
                        $fatal(1, "Initial goal expected at 98A5");
                    current_goal_addr = 16'h98A5;
                    initial_goal_seen = 1'b1;
                    goal_updates = 1;
                end else if (dut.cpu_subsystem.cpu_top.data_o == 8'h00) begin
                    if (dut.cpu_subsystem.cpu_top.addr_o !== current_player_addr)
                        $fatal(1, "Cleared %04h instead of player at %04h",
                               dut.cpu_subsystem.cpu_top.addr_o,
                               current_player_addr);
                    old_player_cleared = 1'b1;
                end else if (dut.cpu_subsystem.cpu_top.data_o == 8'h01) begin
                    if (!old_player_cleared)
                        $fatal(1, "New player written without clearing old player");
                    current_player_addr = dut.cpu_subsystem.cpu_top.addr_o;
                    old_player_cleared = 1'b0;
                    player_updates = player_updates + 1;
                end else if (dut.cpu_subsystem.cpu_top.data_o == 8'h02) begin
                    current_goal_addr = dut.cpu_subsystem.cpu_top.addr_o;
                    goal_updates = goal_updates + 1;
                end else begin
                    $fatal(1, "Unexpected game-map value %02h at %04h",
                           dut.cpu_subsystem.cpu_top.data_o,
                           dut.cpu_subsystem.cpu_top.addr_o);
                end
            end else if (dut.cpu_subsystem.cpu_top.addr_o == 16'hFF00) begin
                if (dut.cpu_subsystem.cpu_top.data_o[5:4] !== 2'b10)
                    $fatal(1, "Target Chase selected unexpected JOYP row %02h",
                           dut.cpu_subsystem.cpu_top.data_o);
                direction_select_writes = direction_select_writes + 1;
            end
        end
        if (rst_n_i && dut.cpu_subsystem.cpu_top.mreq_o &&
            dut.cpu_subsystem.cpu_top.rd_o &&
            dut.cpu_subsystem.cpu_top.addr_o == 16'hFF00) begin
            joyp_reads = joyp_reads + 1;
            if (dut.cpu_subsystem.cpu_top.data_i[3:0] == 4'hF)
                released_joyp_reads = released_joyp_reads + 1;
        end
    end

    always @(negedge ppu_clk_i) begin
        if (rst_n_i && pixel_we_o) begin
            if (pixel_addr_o == 15'd21904 && pixel_color_o == 15'h03E0)
                goal_pixel_seen = 1'b1;
            if (pixel_addr_o == 15'd6440 && pixel_color_o == 15'h7C00)
                player_pixel_seen = 1'b1;
        end
    end

    task automatic press_direction(
        input logic [7:0] keycode,
        input logic [15:0] expected_address,
        input string label
    );
        integer previous_updates;
        integer previous_release_reads;
        integer timeout;
        begin
            previous_updates = player_updates;
            @(negedge cpu_clk_i);
            keycode0_i = {24'h0, keycode};
            timeout = 0;
            while ((player_updates == previous_updates ||
                    current_player_addr !== expected_address) &&
                   timeout < 50000) begin
                @(negedge cpu_clk_i);
                timeout = timeout + 1;
            end
            if (timeout == 50000)
                $fatal(1, "%s did not move player to %04h; current=%04h",
                       label, expected_address, current_player_addr);
            previous_release_reads = released_joyp_reads;
            keycode0_i = '0;
            timeout = 0;
            while (released_joyp_reads == previous_release_reads &&
                   timeout < 50000) begin
                @(negedge cpu_clk_i);
                timeout = timeout + 1;
            end
            if (timeout == 50000)
                $fatal(1, "%s release did not return to the JOYP loop", label);
            repeat (10) @(negedge cpu_clk_i);
        end
    endtask

    initial begin
        repeat (4) @(negedge cpu_clk_i);
        rst_n_i = 1'b1;
        wait (initial_goal_seen);
        repeat (20) @(negedge cpu_clk_i);

        press_direction(8'h07, 16'h992B, "D / Right");
        press_direction(8'h04, 16'h992A, "A / Left");
        press_direction(8'h1A, 16'h990A, "W / Up");
        press_direction(8'h16, 16'h992A, "S / Down");
        press_direction(8'h04, 16'h9929, "Left 1");
        press_direction(8'h04, 16'h9928, "Left 2");
        press_direction(8'h04, 16'h9927, "Left 3");
        press_direction(8'h04, 16'h9926, "Left 4");
        press_direction(8'h04, 16'h9925, "Left 5");
        press_direction(8'h1A, 16'h9905, "Up 1");
        press_direction(8'h1A, 16'h98E5, "Up 2");
        press_direction(8'h1A, 16'h98C5, "Up 3");
        press_direction(8'h1A, 16'h98A5, "Up 4 / collect");

        if (goal_updates != 2 || current_goal_addr !== 16'h9A32)
            $fatal(1, "Collection did not move goal to 9A32");
        if (joyp_reads < 13 || direction_select_writes == 0)
            $fatal(1, "Target Chase did not exercise JOYP as expected");

        @(negedge ppu_clk_i);
        ppu_start_i = 1'b1;
        @(negedge ppu_clk_i);
        ppu_start_i = 1'b0;
        wait (frame_done_o);
        if (!player_pixel_seen || !goal_pixel_seen)
            $fatal(1, "PPU did not render the collected player and new goal");

        $display("PASS: Target Chase initialized two tiles and the 18x32 map");
        $display("PASS: directional keys moved the player one tile per press");
        $display("PASS: collecting the green target moved it to a new location");
        $display("PASS: PPU rendered the red player and green target");
        $finish;
    end

    initial begin
        #30000000;
        $fatal(1, "Target Chase timeout: player=%04h goal=%04h updates=%0d",
               current_player_addr, current_goal_addr, player_updates);
    end
endmodule
