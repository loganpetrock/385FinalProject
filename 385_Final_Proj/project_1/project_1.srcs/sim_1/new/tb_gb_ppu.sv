`timescale 1ns / 1ps

module tb_gb_ppu;
    localparam int WIDTH = 160, HEIGHT = 144;
    localparam int FRAME_PIXELS = WIDTH * HEIGHT;
    localparam int TILES_PER_LINE = WIDTH / 8;
    localparam int FRAME_READS = HEIGHT * TILES_PER_LINE * 3;
    localparam logic [7:0] TILE_A = 8'h03, TILE_B = 8'hA4;

    logic clk = 1'b0, video_clk = 1'b0;
    logic rst_n = 1'b0, start = 1'b0;
    logic vram_rd, load_en = 1'b0;
    logic [13:0] vram_addr, load_addr = '0;
    logic [7:0] vram_data, load_data = '0;
    logic pixel_we, row_done, frame_done;
    logic [14:0] pixel_addr, pixel_color;
    logic [14:0] video_addr = '0, video_color;

    always #5 clk = ~clk;
    always #7 video_clk = ~video_clk;

    gb_ppu dut (
        .clk_i(clk), .rst_n_i(rst_n), .start_i(start),
        .vram_rd_o(vram_rd), .vram_addr_o(vram_addr), .vram_rdata_i(vram_data),
        .ppu_we_o(pixel_we), .ppu_addr_o(pixel_addr), .ppu_color_o(pixel_color),
        .row_done_o(row_done), .frame_done_o(frame_done)
    );

    VRAM vram (
        .clka(clk), .ena(vram_rd), .wea(1'b0), .addra(vram_addr),
        .dina(8'b0), .douta(vram_data),
        .clkb(clk), .enb(load_en), .web(load_en), .addrb(load_addr),
        .dinb(load_data), .doutb()
    );

    gb_framebuffer framebuffer (
        .ppu_clk_i(clk), .ppu_we_i(pixel_we), .ppu_addr_i(pixel_addr),
        .ppu_color_i(pixel_color), .video_clk_i(video_clk),
        .video_addr_i(video_addr), .video_color_o(video_color)
    );

    task automatic load_byte(input logic [13:0] addr, input logic [7:0] data);
        @(negedge clk);
        load_en = 1'b1;
        load_addr = addr;
        load_data = data;
        @(negedge clk);
        load_en = 1'b0;
    endtask

    function automatic logic [14:0] expected_color(input logic [1:0] index);
        case (index)
            2'd0: return 15'h0000;
            2'd1: return 15'h7C00;
            2'd2: return 15'h03E0;
            2'd3: return 15'h001F;
            default: return 'x;
        endcase
    endfunction

    function automatic logic [7:0] map_tile(input int column, input int row, input bit flip_pattern);
        if ((column + row + int'(flip_pattern)) % 2 == 0)
            return TILE_A;
        return TILE_B;
    endfunction

    function automatic logic [1:0] tile_pixel(input logic [7:0] tile_id, input int row, input int x);
        if (tile_id == TILE_A)
            return 2'(row + x);
        return 2'(2 * row + 7 - x);
    endfunction

    task automatic load_tile(input logic [7:0] tile_id);
        logic [7:0] low_plane, high_plane;
        logic [1:0] color_index;
        int row_address;

        for (int y = 0; y < 8; y++) begin
            for (int x = 0; x < 8; x++) begin
                color_index = tile_pixel(tile_id, y, x);
                low_plane[7 - x] = color_index[0];
                high_plane[7 - x] = color_index[1];
            end
            row_address = int'(tile_id) * 16 + y * 2;
            load_byte(14'(row_address), low_plane);
            load_byte(14'(row_address + 1), high_plane);
        end
    endtask

    task automatic load_map(input bit flip_pattern);
        for (int y = 0; y < HEIGHT / 8; y++) begin
            for (int x = 0; x < TILES_PER_LINE; x++)
                load_byte(14'('h1800 + y * 32 + x), map_tile(x, y, flip_pattern));
        end
    endtask

    function automatic logic [14:0] frame_color(input int pixel, input bit flip_pattern);
        int x, y;
        logic [7:0] tile_id;
        x = pixel % WIDTH;
        y = pixel / WIDTH;
        tile_id = map_tile(x / 8, y / 8, flip_pattern);
        return expected_color(tile_pixel(tile_id, y % 8, x % 8));
    endfunction

    function automatic logic [13:0] fetch_address(input int read_index, input bit flip_pattern);
        int tile_group, column, y, map_addr, tile_row_addr;
        tile_group = read_index / 3;
        column = tile_group % TILES_PER_LINE;
        y = tile_group / TILES_PER_LINE;
        map_addr = 'h1800 + (y / 8) * 32 + column;
        tile_row_addr = int'(map_tile(column, y / 8, flip_pattern)) * 16 + (y % 8) * 2;
        case (read_index % 3)
            0: return 14'(map_addr);
            1: return 14'(tile_row_addr);
            default: return 14'(tile_row_addr + 1);
        endcase
    endfunction

    task automatic check_idle;
        repeat (3) begin
            @(posedge clk);
            if ({vram_rd, pixel_we, row_done, frame_done} !== 4'b0000)
                $fatal(1, "PPU must stay idle until start");
        end
    endtask

    task automatic check_frame(input bit flip_pattern);
        int reads, writes;
        logic [13:0] expected_addr;
        logic [14:0] color;

        reads = 0;
        writes = 0;
        @(negedge clk);
        start = 1'b1;
        @(negedge clk);
        start = 1'b0;

        // Sample exactly what VRAM and the framebuffer see at each clock edge.
        while (writes < FRAME_PIXELS) begin
            @(posedge clk);
            if (vram_rd) begin
                if (reads >= FRAME_READS)
                    $fatal(1, "Unexpected extra VRAM read at %04h", vram_addr);
                expected_addr = fetch_address(reads, flip_pattern);
                if (vram_addr !== expected_addr)
                    $fatal(1, "VRAM read %0d: expected %04h, got %04h", reads, expected_addr, vram_addr);
                reads++;
            end
            if (row_done !== (pixel_we && writes % WIDTH == WIDTH - 1))
                $fatal(1, "row_done must coincide with the last write of each scanline");
            if (frame_done !== (pixel_we && writes == FRAME_PIXELS - 1))
                $fatal(1, "frame_done must coincide with the last write of the frame");
            if (pixel_we) begin
                if (reads < (writes / 8 + 1) * 3)
                    $fatal(1, "Pixel %0d was written before its VRAM fetch completed", writes);
                color = frame_color(writes, flip_pattern);
                if (pixel_addr !== 15'(writes) || pixel_color !== color)
                    $fatal(1, "Pixel %0d: expected color %04h, got address %0d color %04h",
                           writes, color, pixel_addr, pixel_color);
                writes++;
            end
        end
        if (reads != FRAME_READS)
            $fatal(1, "Expected %0d VRAM reads, got %0d", FRAME_READS, reads);
        check_idle();

        // Read the actual framebuffer on an independent video clock.
        for (int pixel = 0; pixel < FRAME_PIXELS; pixel++) begin
            @(negedge video_clk);
            video_addr = 15'(pixel);
            @(posedge video_clk);
            #1;
            color = frame_color(pixel, flip_pattern);
            if (video_color !== color)
                $fatal(1, "Framebuffer pixel %0d: expected %04h, got %04h", pixel, color, video_color);
        end
    endtask

    initial begin
        load_tile(TILE_A);
        load_tile(TILE_B);
        load_map(1'b0);

        rst_n = 1'b1;
        check_idle();
        check_frame(1'b0);

        load_map(1'b1);
        check_frame(1'b1);

        $display("PASS: PPU checked %0d VRAM fetches and all %0d framebuffer pixels in each of two frames",
                 FRAME_READS, FRAME_PIXELS);
        $finish;
    end

    initial begin
        #3_000_000;
        $fatal(1, "PPU test timed out");
    end
endmodule
