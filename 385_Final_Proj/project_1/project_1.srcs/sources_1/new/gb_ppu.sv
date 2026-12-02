`timescale 1ns / 1ps

// render one 160x144 background per start request, zero scrolling
// addresses = physical VRAM offsets
// bank 0 starts at offset zero
module gb_ppu (
    input  logic        clk_i,
    input  logic        rst_n_i,
    input  logic        start_i,     // one cycle request while idle
    output logic        vram_rd_o,
    output logic [13:0] vram_addr_o,
    input  logic [7:0]  vram_rdata_i,
    output logic        ppu_we_o,
    output logic [14:0] ppu_addr_o,
    output logic [14:0] ppu_color_o,
    output logic        row_done_o,  // high on the last write of each scanline
    output logic        frame_done_o // high on the last write of the frame
);
    localparam logic [4:0] LAST_TILE_COLUMN = 5'd19;
    localparam logic [7:0] LAST_SCANLINE = 8'd143;

    typedef enum logic [2:0] {
        IDLE, REQUEST_TILE_ID, CAPTURE_TILE_ID, REQUEST_ROW_LOW,
        CAPTURE_ROW_LOW, REQUEST_ROW_HIGH, CAPTURE_ROW_HIGH, WRITE_PIXELS
    } state_t;

    state_t state;
    logic [7:0] tile_id;
    logic [7:0] row_low, row_high;
    logic [2:0] pixel_x;
    logic [4:0] tile_column;
    logic [7:0] scanline;
    logic [14:0] framebuffer_addr;

    always_ff @(posedge clk_i) begin
        if (!rst_n_i) begin
            state <= IDLE;
            tile_id <= '0;
            row_low <= '0;
            row_high <= '0;
            pixel_x <= '0;
            tile_column <= '0;
            scanline <= '0;
            framebuffer_addr <= '0;
        end else begin
            case (state)
                IDLE: if (start_i) begin
                    tile_column <= '0;
                    scanline <= '0;
                    framebuffer_addr <= '0;
                    state <= REQUEST_TILE_ID;
                end
                REQUEST_TILE_ID: state <= CAPTURE_TILE_ID;
                CAPTURE_TILE_ID: begin
                    tile_id <= vram_rdata_i;
                    state <= REQUEST_ROW_LOW;
                end
                REQUEST_ROW_LOW: state <= CAPTURE_ROW_LOW;
                CAPTURE_ROW_LOW: begin
                    row_low <= vram_rdata_i;
                    state <= REQUEST_ROW_HIGH;
                end
                REQUEST_ROW_HIGH: state <= CAPTURE_ROW_HIGH;
                CAPTURE_ROW_HIGH: begin
                    row_high <= vram_rdata_i;
                    pixel_x <= '0;
                    state <= WRITE_PIXELS;
                end
                WRITE_PIXELS: begin
                    if (frame_done_o) begin
                        state <= IDLE;
                    end else begin
                        framebuffer_addr <= framebuffer_addr + 15'd1;
                        if (pixel_x == 3'd7) begin
                            if (row_done_o) begin
                                tile_column <= '0;
                                scanline <= scanline + 8'd1;
                            end else begin
                                tile_column <= tile_column + 5'd1;
                            end
                            state <= REQUEST_TILE_ID;
                        end else begin
                            pixel_x <= pixel_x + 3'd1;
                        end
                    end
                end
                default: state <= IDLE;
            endcase
        end
    end

    always_comb begin
        vram_rd_o = 1'b0;
        vram_addr_o = '0;
        // BRAM updates output on request edge
        // capture state samples that byte on next edge
        case (state)
            REQUEST_TILE_ID: begin
                vram_rd_o = rst_n_i;
                // visible background uses the first 20 of each map row's 32 tiles
                vram_addr_o = 14'h1800 + {4'b0, scanline[7:3], tile_column};
            end
            REQUEST_ROW_LOW: begin
                vram_rd_o = rst_n_i;
                vram_addr_o = {2'b00, tile_id, scanline[2:0], 1'b0};
            end
            REQUEST_ROW_HIGH: begin
                vram_rd_o = rst_n_i;
                vram_addr_o = {2'b00, tile_id, scanline[2:0], 1'b1};
            end
            default: begin end
        endcase
    end

    assign ppu_we_o = rst_n_i && state == WRITE_PIXELS;
    assign ppu_addr_o = framebuffer_addr;
    assign row_done_o = ppu_we_o && tile_column == LAST_TILE_COLUMN && pixel_x == 3'd7;
    assign frame_done_o = row_done_o && scanline == LAST_SCANLINE;

    always_comb begin
        // Game Boy tile rows are two bitplanes
        // MSB first
        case ({row_high[3'd7 - pixel_x], row_low[3'd7 - pixel_x]})
            2'd0: ppu_color_o = 15'h0000; // Black
            2'd1: ppu_color_o = 15'h7C00; // Red
            2'd2: ppu_color_o = 15'h03E0; // Green
            2'd3: ppu_color_o = 15'h001F; // Blue
            default: ppu_color_o = 'x;
        endcase
    end
endmodule
