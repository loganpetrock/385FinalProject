`timescale 1ns / 1ps

// Passive integration check for the four-bar Test ROM. The testbench drives
// only clocks, reset, and the PPU start input. It never forces or manufactures
// CPU address, data, read, or write transactions.
module tb_gb_cpu_ppu_top;
    logic        cpu_clk_i = 1'b0;
    logic        ppu_clk_i = 1'b0;
    logic        rst_n_i = 1'b0;
    logic        ppu_start_i = 1'b0;

    logic        pixel_we_o;
    logic [14:0] pixel_addr_o;
    logic [14:0] pixel_color_o;
    logic        row_done_o;
    logic        frame_done_o;

    logic [63:0]  tile_writes_seen = '0;
    logic [359:0] map_writes_seen = '0;
    logic         first_map_row_done = 1'b0;
    logic         completion_seen = 1'b0;
    logic         concurrent_access_seen = 1'b0;
    logic [3:0]   bar_pixels_seen = '0;

    gb_cpu_ppu_top dut (
        .cpu_clk_i             (cpu_clk_i),
        .ppu_clk_i             (ppu_clk_i),
        .rst_n_i               (rst_n_i),
        .ppu_start_i           (ppu_start_i),
        .buttons_pressed_low_i (8'hFF),
        .pixel_we_o            (pixel_we_o),
        .pixel_addr_o          (pixel_addr_o),
        .pixel_color_o         (pixel_color_o),
        .row_done_o            (row_done_o),
        .frame_done_o          (frame_done_o)
    );

    always #5 cpu_clk_i = ~cpu_clk_i;
    always #7 ppu_clk_i = ~ppu_clk_i;

    // Four solid Game Boy tile patterns:
    // tile 0 = index 1 (low plane set), red;
    // tile 1 = index 2 (high plane set), green;
    // tile 2 = index 3 (both planes set), blue;
    // tile 3 = index 0 (both planes clear), black.
    function automatic logic [7:0] expected_tile_byte(input logic [5:0] offset);
        case (offset[5:4])
            2'd0: expected_tile_byte = offset[0] ? 8'h00 : 8'hFF;
            2'd1: expected_tile_byte = offset[0] ? 8'hFF : 8'h00;
            2'd2: expected_tile_byte = 8'hFF;
            2'd3: expected_tile_byte = 8'h00;
            default: expected_tile_byte = 8'hXX;
        endcase
    endfunction

    // Observe each real CPU write at the half-cycle point, then validate its
    // address and byte. BRAM samples this unchanged bus on the next CPU edge.
    always @(negedge cpu_clk_i) begin : monitor_cpu_writes
        integer map_offset;
        integer map_row;
        integer map_column;
        integer map_index;
        logic [7:0] expected_map_tile;

        if (rst_n_i && dut.cpu_subsystem.cpu_top.mreq_o &&
            dut.cpu_subsystem.cpu_top.wr_o &&
            dut.cpu_subsystem.cpu_top.addr_o >= 16'h8000 &&
            dut.cpu_subsystem.cpu_top.addr_o <= 16'h9FFF) begin
            if (dut.cpu_subsystem.cpu_top.addr_o <= 16'h803F) begin
                if (dut.cpu_subsystem.cpu_top.data_o !==
                    expected_tile_byte(dut.cpu_subsystem.cpu_top.addr_o[5:0]))
                    $fatal(
                        1,
                        "Tile write %04h: expected %02h, got %02h",
                        dut.cpu_subsystem.cpu_top.addr_o,
                        expected_tile_byte(dut.cpu_subsystem.cpu_top.addr_o[5:0]),
                        dut.cpu_subsystem.cpu_top.data_o
                    );

                tile_writes_seen[
                    dut.cpu_subsystem.cpu_top.addr_o[5:0]
                ] = 1'b1;
            end else if (dut.cpu_subsystem.cpu_top.addr_o >= 16'h9800) begin
                map_offset = dut.cpu_subsystem.cpu_top.addr_o - 16'h9800;
                map_row = map_offset / 32;
                map_column = map_offset % 32;

                if (map_row >= 18 || map_column >= 20)
                    $fatal(
                        1,
                        "Unexpected off-screen map write at %04h",
                        dut.cpu_subsystem.cpu_top.addr_o
                    );

                expected_map_tile = map_column / 5;
                if (dut.cpu_subsystem.cpu_top.data_o !== expected_map_tile)
                    $fatal(
                        1,
                        "Map write %04h: expected tile %02h, got %02h",
                        dut.cpu_subsystem.cpu_top.addr_o,
                        expected_map_tile,
                        dut.cpu_subsystem.cpu_top.data_o
                    );

                map_index = map_row * 20 + map_column;
                map_writes_seen[map_index] = 1'b1;

                if (map_row == 0 && map_column == 19)
                    first_map_row_done = 1'b1;
            end else begin
                $fatal(
                    1,
                    "Unexpected CPU write in VRAM at %04h",
                    dut.cpu_subsystem.cpu_top.addr_o
                );
            end
        end

        if (rst_n_i && dut.cpu_subsystem.cpu_top.mreq_o &&
            dut.cpu_subsystem.cpu_top.wr_o &&
            dut.cpu_subsystem.cpu_top.addr_o == 16'hC000) begin
            if (dut.cpu_subsystem.cpu_top.data_o !== 8'hA5)
                $fatal(
                    1,
                    "Completion marker expected A5, got %02h",
                    dut.cpu_subsystem.cpu_top.data_o
                );
            completion_seen = 1'b1;
        end
    end

    // Detect real overlapping CPU Port B writes and PPU Port A reads. Both
    // addresses come from the connected design; the testbench creates neither.
    always @(cpu_clk_i or ppu_clk_i) begin
        #1;
        if (rst_n_i && dut.cpu_subsystem.cpu_top.mreq_o &&
            dut.cpu_subsystem.cpu_top.wr_o &&
            dut.cpu_subsystem.cpu_top.addr_o >= 16'h8000 &&
            dut.cpu_subsystem.cpu_top.addr_o <= 16'h9FFF &&
            dut.ppu_vram_rd) begin
            if (dut.cpu_subsystem.cpu_top.addr_o ===
                dut.cpu_subsystem.ppu_full_addr)
                $fatal(
                    1,
                    "Unexpected same-address CPU/PPU VRAM collision at %04h",
                    dut.cpu_subsystem.cpu_top.addr_o
                );
            concurrent_access_seen = 1'b1;
        end
    end

    // Check one-clock Port A data for the PPU's first map entry and tile row.
    task automatic check_ppu_fetch(
        input logic [13:0] expected_offset,
        input logic [15:0] expected_full_address,
        input logic [7:0]  expected_data
    );
        begin
            while (dut.ppu_vram_rd !== 1'b1)
                @(negedge ppu_clk_i);

            if (dut.ppu_vram_addr !== expected_offset)
                $fatal(
                    1,
                    "PPU offset expected %04h, got %04h",
                    expected_offset,
                    dut.ppu_vram_addr
                );
            if (dut.cpu_subsystem.ppu_full_addr !== expected_full_address)
                $fatal(
                    1,
                    "PPU address mapping expected %04h, got %04h",
                    expected_full_address,
                    dut.cpu_subsystem.ppu_full_addr
                );

            @(posedge ppu_clk_i);
            #1;
            if (dut.ppu_vram_rdata !== expected_data)
                $fatal(
                    1,
                    "PPU read %04h: expected %02h, got %02h",
                    expected_full_address,
                    expected_data,
                    dut.ppu_vram_rdata
                );
        end
    endtask

    // Check one representative pixel at the start of each 40-pixel bar using
    // the RGB555 order shared by the PPU, framebuffer, and video scaler.
    always @(negedge ppu_clk_i) begin
        if (rst_n_i && pixel_we_o) begin
            case (pixel_addr_o)
                15'd0: begin
                    if (pixel_color_o !== 15'h7C00)
                        $fatal(
                            1,
                            "Red bar pixel expected 7C00, got %04h",
                            pixel_color_o
                        );
                    bar_pixels_seen[0] = 1'b1;
                end
                15'd40: begin
                    if (pixel_color_o !== 15'h03E0)
                        $fatal(
                            1,
                            "Green bar pixel expected 03E0, got %04h",
                            pixel_color_o
                        );
                    bar_pixels_seen[1] = 1'b1;
                end
                15'd80: begin
                    if (pixel_color_o !== 15'h001F)
                        $fatal(
                            1,
                            "Blue bar pixel expected 001F, got %04h",
                            pixel_color_o
                        );
                    bar_pixels_seen[2] = 1'b1;
                end
                15'd120: begin
                    if (pixel_color_o !== 15'h0000)
                        $fatal(
                            1,
                            "Black bar pixel expected 0000, got %04h",
                            pixel_color_o
                        );
                    bar_pixels_seen[3] = 1'b1;
                end
                default: begin end
            endcase
        end
    end

    initial begin
        repeat (4) @(negedge cpu_clk_i);
        rst_n_i = 1'b1;

        // Start after row zero is valid. The CPU continues filling later rows
        // while the PPU reads row zero, exercising independent VRAM ports.
        wait (first_map_row_done);
        @(posedge cpu_clk_i);
        #1;
        @(negedge ppu_clk_i);
        ppu_start_i = 1'b1;
        @(negedge ppu_clk_i);
        ppu_start_i = 1'b0;

        check_ppu_fetch(14'h1800, 16'h9800, 8'h00);
        check_ppu_fetch(14'h0000, 16'h8000, 8'hFF);
        check_ppu_fetch(14'h0001, 16'h8001, 8'h00);

        wait (completion_seen);
        @(posedge cpu_clk_i);
        #1;

        if (!(&tile_writes_seen))
            $fatal(
                1,
                "CPU did not write all 64 tile bytes; mask=%h",
                tile_writes_seen
            );
        if (!(&map_writes_seen))
            $fatal(1, "CPU did not write all 360 visible map cells");

        wait (dut.cpu_subsystem.cpu_top.halt_o === 1'b1);
        wait (bar_pixels_seen === 4'hF);
        if (!concurrent_access_seen)
            $fatal(
                1,
                "No overlapping CPU/PPU accesses to different VRAM addresses were observed"
            );

        $display("PASS: CPU initialized four tile patterns and 360 visible map cells");
        $display("PASS: PPU read map/tile bytes through Port A with one-clock latency");
        $display("PASS: CPU and PPU accessed different VRAM addresses concurrently");
        $display("PASS: representative red, green, blue, and black bar pixels rendered");
        $display("PASS: CPU wrote completion marker and halted");
        $finish;
    end

    initial begin
        #2000000;
        $fatal(
            1,
            "Integration timeout: row0=%b marker=%b concurrent=%b mapmask=%h",
            first_map_row_done,
            completion_seen,
            concurrent_access_seen,
            map_writes_seen
        );
    end
endmodule
