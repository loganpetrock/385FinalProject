`timescale 1ns / 1ps

// Scanline-accurate Game Boy Color (CGB) Picture Processing Unit.
//
// Features:
//   - Standard 456-dot x 154-line timing on ppu_ce_i (4.194304 MHz)
//   - Full LCD register file: LCDC, STAT, SCY, SCX, LY, LYC, BGP, OBP0, OBP1,
//     WY, WX, BGPI/BGPD (64B CRAM), OBPI/OBPD (64B CRAM)
//   - VBlank IRQ (LY=144 dot=0) and edge-triggered STAT IRQ blocking line
//   - HBlank entry pulse (dot=252, LY<144) for CGB HDMA
//   - Mode 2 OAM scan (up to 10 sprites/line, 8x8 and 8x16) via OAM Port A
//   - Mode 3 pixel rendering: BG + Window (with internal win_line counter),
//     CGB VRAM Bank 1 tile attributes (palette, bank, X/Y flip, priority),
//     signed/unsigned tile addressing, CGB/DMG sprite compositing, and
//     BGR555->RGB555 framebuffer output ({R[4:0], G[4:0], B[4:0]}).
module gb_ppu_gbc (
    input  logic        clk_i,
    input  logic        rst_n_i,
    input  logic        ppu_ce_i,      // 4.194304 MHz dot clock enable
    input  logic        cgb_mode_i,
    input  logic        cpu_ce_i,      // CPU T-cycle enable (for side-effect writes)

    // CPU register interface (0xFF40-0xFF4B, 0xFF68-0xFF6B)
    input  logic        reg_wr_i,      // qualified by cpu_ce_i
    input  logic [6:0]  reg_addr_i,    // low 7 bits of 0xFF00-0xFF7F
    input  logic [7:0]  reg_wdata_i,
    output logic [7:0]  reg_rdata_o,

    // Shared VRAM Port A (16 KiB: bit 13 = VRAM bank, bits 12:0 = offset)
    output logic        vram_rd_o,
    output logic [13:0] vram_addr_o,
    input  logic [7:0]  vram_rdata_i,

    // Shared OAM Port A (160 bytes: 0x00..0x9F)
    output logic        oam_rd_o,
    output logic [7:0]  oam_addr_o,
    input  logic [7:0]  oam_rdata_i,

    // Framebuffer write port (160x144 RGB555)
    output logic        ppu_we_o,
    output logic [14:0] ppu_addr_o,
    output logic [14:0] ppu_color_o,
    output logic        row_done_o,
    output logic        frame_done_o,

    // Interrupts & HDMA trigger
    output logic        vblank_irq_o,
    output logic        stat_irq_o,
    output logic        hblank_pulse_o,
    output logic        in_hblank_o,
    output logic        cpu_vram_blocked_o,
    output logic        cpu_oam_blocked_o
);
    // -------------------------------------------------------------------------
    // LCD Registers & CGB Palette RAM
    // -------------------------------------------------------------------------
    logic [7:0] lcdc;
    logic [3:0] stat_en;   // STAT bits [6:3]: LYC, M2, M1, M0
    logic [7:0] scy, scx;
    logic [7:0] ly, lyc;
    logic [7:0] bgp, obp0, obp1;
    logic [7:0] wy, wx;

    logic [7:0] bgpi, obpi;
    logic [7:0] bg_cram  [0:63];
    logic [7:0] obj_cram [0:63];
    logic       cgb_pal_written;

    logic [8:0] dot;       // 0..455
    logic [1:0] mode;      // 0=HBlank, 1=VBlank, 2=OAM, 3=Transfer
    logic       prev_stat_line;

    logic [7:0] win_line;
    logic       win_used_this_line;

    wire lcd_en     = lcdc[7];
    assign in_hblank_o = (!lcd_en) || ((ly < 8'd144) && (mode == 2'd0));
    assign cpu_vram_blocked_o = lcd_en && (mode == 2'd3);
    assign cpu_oam_blocked_o  = lcd_en && ((mode == 2'd2) || (mode == 2'd3));
    wire ly_eq_lyc  = (ly == lyc);
    wire stat_line  = lcd_en && (
        (stat_en[3] && ly_eq_lyc) ||
        (stat_en[2] && (mode == 2'd2)) ||
        (stat_en[1] && (mode == 2'd1)) ||
        (stat_en[0] && (mode == 2'd0))
    );

    // Register readback
    always_comb begin
        case (reg_addr_i)
            7'h40: reg_rdata_o = lcdc;
            7'h41: reg_rdata_o = {1'b1, stat_en, ly_eq_lyc, lcd_en ? mode : 2'b00};
            7'h42: reg_rdata_o = scy;
            7'h43: reg_rdata_o = scx;
            7'h44: reg_rdata_o = ly;
            7'h45: reg_rdata_o = lyc;
            7'h47: reg_rdata_o = bgp;
            7'h48: reg_rdata_o = obp0;
            7'h49: reg_rdata_o = obp1;
            7'h4A: reg_rdata_o = wy;
            7'h4B: reg_rdata_o = wx;
            7'h68: reg_rdata_o = {bgpi[7], 1'b1, bgpi[5:0]};
            7'h69: reg_rdata_o = cpu_vram_blocked_o ? 8'hFF : bg_cram[bgpi[5:0]];
            7'h6A: reg_rdata_o = {obpi[7], 1'b1, obpi[5:0]};
            7'h6B: reg_rdata_o = cpu_vram_blocked_o ? 8'hFF : obj_cram[obpi[5:0]];
            default: reg_rdata_o = 8'hFF;
        endcase
    end

    // -------------------------------------------------------------------------
    // Scanline Timing (456 dots x 154 lines on ppu_ce_i)
    // -------------------------------------------------------------------------
    logic start_oam_scan;
    logic start_line_render;

    always_ff @(posedge clk_i) begin
        if (!rst_n_i) begin
            lcdc            <= 8'h91;
            stat_en         <= 4'b0000;
            scy             <= 8'h00;
            scx             <= 8'h00;
            ly              <= 8'h00;
            lyc             <= 8'h00;
            bgp             <= 8'hFC;
            obp0            <= 8'hFF;
            obp1            <= 8'hFF;
            wy              <= 8'h00;
            wx              <= 8'h00;
            bgpi            <= 8'h00;
            obpi            <= 8'h00;
            cgb_pal_written <= 1'b0;
            dot             <= 9'd0;
            mode            <= 2'd2;
            prev_stat_line  <= 1'b0;
            vblank_irq_o    <= 1'b0;
            stat_irq_o      <= 1'b0;
            hblank_pulse_o  <= 1'b0;
            start_oam_scan    <= 1'b0;
            start_line_render <= 1'b0;

            // Default grayscale palettes (BGR555: white, light, dark, black)
            for (int p = 0; p < 8; p++) begin
                bg_cram[p*8 + 0]  <= 8'hFF; bg_cram[p*8 + 1]  <= 8'h7F;
                bg_cram[p*8 + 2]  <= 8'hB5; bg_cram[p*8 + 3]  <= 8'h56;
                bg_cram[p*8 + 4]  <= 8'h4A; bg_cram[p*8 + 5]  <= 8'h29;
                bg_cram[p*8 + 6]  <= 8'h00; bg_cram[p*8 + 7]  <= 8'h00;
                obj_cram[p*8 + 0] <= 8'hFF; obj_cram[p*8 + 1] <= 8'h7F;
                obj_cram[p*8 + 2] <= 8'hB5; obj_cram[p*8 + 3] <= 8'h56;
                obj_cram[p*8 + 4] <= 8'h4A; obj_cram[p*8 + 5] <= 8'h29;
                obj_cram[p*8 + 6] <= 8'h00; obj_cram[p*8 + 7] <= 8'h00;
            end
        end else begin
            vblank_irq_o      <= 1'b0;
            stat_irq_o        <= 1'b0;
            hblank_pulse_o    <= 1'b0;
            start_oam_scan    <= 1'b0;
            start_line_render <= 1'b0;

            // CPU register writes
            if (cpu_ce_i && reg_wr_i) begin
                case (reg_addr_i)
                    7'h40: lcdc    <= reg_wdata_i;
                    7'h41: stat_en <= reg_wdata_i[6:3];
                    7'h42: scy     <= reg_wdata_i;
                    7'h43: scx     <= reg_wdata_i;
                    7'h45: lyc     <= reg_wdata_i;
                    7'h47: bgp     <= reg_wdata_i;
                    7'h48: obp0    <= reg_wdata_i;
                    7'h49: obp1    <= reg_wdata_i;
                    7'h4A: wy      <= reg_wdata_i;
                    7'h4B: wx      <= reg_wdata_i;
                    7'h68: bgpi    <= {reg_wdata_i[7], 1'b0, reg_wdata_i[5:0]};
                    7'h69: begin
                        if (!cpu_vram_blocked_o) begin
                            bg_cram[bgpi[5:0]] <= reg_wdata_i;
                            cgb_pal_written    <= 1'b1;
                        end
                        if (bgpi[7]) bgpi[5:0] <= bgpi[5:0] + 6'd1;
                    end
                    7'h6A: obpi    <= {reg_wdata_i[7], 1'b0, reg_wdata_i[5:0]};
                    7'h6B: begin
                        if (!cpu_vram_blocked_o) begin
                            obj_cram[obpi[5:0]] <= reg_wdata_i;
                            cgb_pal_written     <= 1'b1;
                        end
                        if (obpi[7]) obpi[5:0] <= obpi[5:0] + 6'd1;
                    end
                    default: begin end
                endcase
            end

            // STAT edge detector
            if (stat_line && !prev_stat_line) begin
                stat_irq_o <= 1'b1;
            end
            prev_stat_line <= stat_line;

            // Dot / scanline progression
            if (!lcd_en) begin
                dot  <= 9'd0;
                ly   <= 8'd0;
                mode <= 2'd0;
            end else if (ppu_ce_i) begin
                if (dot == 9'd0 && ly < 8'd144) begin
                    mode <= 2'd2;
                end else if (dot == 9'd80 && ly < 8'd144) begin
                    mode <= 2'd3;
                end else if (dot == 9'd90 && ly < 8'd144) begin
                    // Run OAM scan after LYC STAT ISRs have updated LCDC/OAM
                    start_oam_scan <= 1'b1;
                end else if (dot == 9'd150 && ly < 8'd144) begin
                    // Render line after LYC STAT ISRs have updated SCX/SCY/LCDC,
                    // finishing well before HBlank (dot 252) in both sim and hardware
                    start_line_render <= 1'b1;
                end else if (dot == 9'd252 && ly < 8'd144) begin
                    mode           <= 2'd0;
                    hblank_pulse_o <= 1'b1;
                end

                if (dot == 9'd455) begin
                    dot <= 9'd0;
                    if (ly == 8'd153) begin
                        ly   <= 8'd0;
                        mode <= 2'd2;
                    end else begin
                        ly <= ly + 8'd1;
                        if (ly == 8'd143) begin
                            mode         <= 2'd1;
                            vblank_irq_o <= 1'b1;
                        end
                    end
                end else begin
                    dot <= dot + 9'd1;
                end
            end
        end
    end

    // -------------------------------------------------------------------------
    // High-speed 100 MHz Scanline Renderer (OAM Scan + Sprite Fetch + Pixel Out)
    // -------------------------------------------------------------------------
    typedef enum logic [4:0] {
        R_IDLE, R_START_BG,
        // Mode 2 OAM scan (40 entries x 4 bytes)
        R_OAM_REQ_Y, R_OAM_CAP_Y,
        R_OAM_REQ_X, R_OAM_CAP_X,
        R_OAM_REQ_T, R_OAM_CAP_T,
        R_OAM_REQ_A, R_OAM_CAP_A,
        // Mode 3 sprite tile-row fetch (up to 10 sprites x 2 bytes)
        R_SPR_REQ_LO, R_SPR_CAP_LO,
        R_SPR_REQ_HI, R_SPR_CAP_HI,
        // Mode 3 BG/Window tile fetch & pixel emit
        R_BG_REQ_ID,   R_BG_CAP_ID,
        R_BG_REQ_ATTR, R_BG_CAP_ATTR,
        R_BG_REQ_LO,   R_BG_CAP_LO,
        R_BG_REQ_HI,   R_BG_CAP_HI,
        R_EMIT_PIXEL
    } render_state_t;

    render_state_t rstate;

    // Latched scanline sprites (up to 10)
    logic [3:0] spr_count;
    logic [3:0] spr_idx;
    logic [5:0] oam_idx;
    logic [7:0] tmp_y, tmp_x, tmp_t;

    logic [7:0] spr_y    [0:9];
    logic [7:0] spr_x    [0:9];
    logic [7:0] spr_tile [0:9];
    logic [7:0] spr_attr [0:9];
    logic [7:0] spr_lo   [0:9];
    logic [7:0] spr_hi   [0:9];
    logic [9:0] spr_precedes [0:9]; // For each sprite, the slots with higher priority.

    // Current BG/Window pixel & tile state
    logic [7:0]  px_x;          // 0..159
    logic [14:0] fb_line_base;  // ly * 160
    logic        cur_is_win;
    logic [7:0]  win_x;
    logic [7:0]  bg_tile_id;
    logic [7:0]  bg_tile_attr;
    logic [7:0]  bg_row_lo;
    logic [7:0]  bg_row_hi;
    logic [2:0]  bg_px_in_tile;
    logic [7:0]  line_lcdc, line_scx, line_scy, line_wx;
    logic        line_window_enabled;
    logic        oam_tall_sprites;

    // Helpers for current pixel / tile coordinates
    wire [7:0] spr_height = oam_tall_sprites ? 8'd16 : 8'd8;

    wire [7:0] bg_y       = ly + line_scy;
    wire [7:0] bg_x       = px_x + line_scx;
    wire [7:0] active_y   = cur_is_win ? win_line : bg_y;
    wire [7:0] active_x   = cur_is_win ? win_x    : bg_x;
    wire       active_map = cur_is_win ? line_lcdc[6] : line_lcdc[3];

    wire [2:0] bg_tile_row = (cgb_mode_i && bg_tile_attr[6]) ?
                             (3'd7 - active_y[2:0]) : active_y[2:0];
    wire       bg_tile_bank = cgb_mode_i && bg_tile_attr[3];

    // Sprite row calculation for spr_idx
    logic [3:0] spr_raw_row;
    logic [3:0] spr_eff_row;
    logic [7:0] spr_eff_tile;
    logic       spr_eff_bank;
    always_comb begin
        spr_raw_row  = (ly + 8'd16) - spr_y[spr_idx];
        spr_eff_row  = spr_attr[spr_idx][6] ? (spr_height[3:0] - 4'd1 - spr_raw_row) : spr_raw_row;
        spr_eff_tile = oam_tall_sprites ? {spr_tile[spr_idx][7:1], spr_eff_row[3]} : spr_tile[spr_idx];
        spr_eff_bank = cgb_mode_i && spr_attr[spr_idx][3];
    end

    // VRAM / OAM Port A read address mux
    always_comb begin
        vram_rd_o   = 1'b0;
        vram_addr_o = 14'd0;
        oam_rd_o    = 1'b0;
        oam_addr_o  = 8'd0;

        case (rstate)
            R_OAM_REQ_Y: begin oam_rd_o = 1'b1; oam_addr_o = {oam_idx, 2'b00}; end
            R_OAM_REQ_X: begin oam_rd_o = 1'b1; oam_addr_o = {oam_idx, 2'b01}; end
            R_OAM_REQ_T: begin oam_rd_o = 1'b1; oam_addr_o = {oam_idx, 2'b10}; end
            R_OAM_REQ_A: begin oam_rd_o = 1'b1; oam_addr_o = {oam_idx, 2'b11}; end

            R_SPR_REQ_LO: begin
                vram_rd_o   = 1'b1;
                vram_addr_o = {spr_eff_bank, 1'b0, spr_eff_tile, spr_eff_row[2:0], 1'b0};
            end
            R_SPR_REQ_HI: begin
                vram_rd_o   = 1'b1;
                vram_addr_o = {spr_eff_bank, 1'b0, spr_eff_tile, spr_eff_row[2:0], 1'b1};
            end

            R_BG_REQ_ID: begin
                vram_rd_o   = 1'b1;
                vram_addr_o = {1'b0, 2'b11, active_map, active_y[7:3], active_x[7:3]};
            end
            R_BG_REQ_ATTR: begin
                vram_rd_o   = 1'b1;
                vram_addr_o = {1'b1, 2'b11, active_map, active_y[7:3], active_x[7:3]};
            end
            R_BG_REQ_LO: begin
                vram_rd_o   = 1'b1;
                vram_addr_o = {bg_tile_bank, (line_lcdc[4] ? 1'b0 : ~bg_tile_id[7]), bg_tile_id, bg_tile_row, 1'b0};
            end
            R_BG_REQ_HI: begin
                vram_rd_o   = 1'b1;
                vram_addr_o = {bg_tile_bank, (line_lcdc[4] ? 1'b0 : ~bg_tile_id[7]), bg_tile_id, bg_tile_row, 1'b1};
            end
            default: begin end
        endcase
    end

    // Pixel compositor (combinational for current px_x)
    logic [2:0]  bg_bit_idx;
    logic [1:0]  bg_ci;
    logic [2:0]  bg_pal;
    logic        bg_prio;

    logic        obj_hit;
    logic [1:0]  obj_ci;
    logic [2:0]  obj_pal;
    logic        obj_bg_prio;
    logic        obj_dmg_pal;
    logic [9:0]  obj_visible;
    logic [1:0]  obj_pixel [0:9];

    logic        use_obj;
    logic [5:0]  cram_addr;
    logic [7:0]  col_lo, col_hi;
    logic [14:0] out_rgb555;

    // Resolve the scanline's X comparisons before the pixel pipeline. DMG
    // breaks equal X coordinates by OAM index, which is the CGB default.
    always_ff @(posedge clk_i) begin
        if (start_line_render) begin
            for (int s = 0; s < 10; s++) begin
                for (int other = 0; other < 10; other++) begin
                    if (other == s)
                        spr_precedes[s][other] <= 1'b0;
                    else if (cgb_mode_i)
                        spr_precedes[s][other] <= other < s;
                    else if (other < s)
                        spr_precedes[s][other] <= spr_x[other] <= spr_x[s];
                    else
                        spr_precedes[s][other] <= spr_x[other] < spr_x[s];
                end
            end
        end
    end

    always_comb begin
        for (int s = 0; s < 10; s++) begin
            logic [2:0] sx, bit_index;
            sx = 3'(px_x - spr_x[s]);
            bit_index = spr_attr[s][5] ? sx : (3'd7 - sx);
            obj_pixel[s] = {spr_hi[s][bit_index], spr_lo[s][bit_index]};
            obj_visible[s] = line_lcdc[1] && s < spr_count && obj_pixel[s] != 0 &&
                ({1'b0, px_x} + 9'd8 >= {1'b0, spr_x[s]}) && (px_x < spr_x[s]);
        end
    end

    always_comb begin
        bg_bit_idx = (cgb_mode_i && bg_tile_attr[5]) ? bg_px_in_tile : (3'd7 - bg_px_in_tile);
        bg_ci      = {bg_row_hi[bg_bit_idx], bg_row_lo[bg_bit_idx]};
        bg_pal     = bg_tile_attr[2:0];
        bg_prio    = bg_tile_attr[7];

        // Find highest-priority visible sprite at px_x
        obj_hit     = |obj_visible;
        obj_ci      = 2'd0;
        obj_pal     = 3'd0;
        obj_bg_prio = 1'b0;
        obj_dmg_pal = 1'b0;
        for (int s = 0; s < 10; s++) begin
            if (obj_visible[s] && !(|(obj_visible & spr_precedes[s]))) begin
                obj_ci      |= obj_pixel[s];
                obj_pal     |= spr_attr[s][2:0];
                obj_bg_prio |= spr_attr[s][7];
                obj_dmg_pal |= spr_attr[s][4];
            end
        end

        // Priority resolution -> palette address (Stage 1, registered below)
        if (cgb_mode_i) begin
            if (!obj_hit)
                use_obj = 1'b0;
            else if (!line_lcdc[0])
                use_obj = 1'b1; // CGB: LCDC.0=0 disables BG/Win master priority
            else if (bg_ci == 2'd0)
                use_obj = 1'b1;
            else if (bg_prio || obj_bg_prio)
                use_obj = 1'b0;
            else
                use_obj = 1'b1;

            cram_addr = use_obj ? {obj_pal, obj_ci, 1'b0} : {bg_pal, bg_ci, 1'b0};
        end else begin
            // DMG fallback palette mapping via BGP / OBP0 / OBP1
            logic [1:0] mapped_bg_ci;
            logic [1:0] mapped_obj_ci;
            mapped_bg_ci  = line_lcdc[0] ? bgp[{bg_ci, 1'b0} +: 2] : 2'd0;
            mapped_obj_ci = obj_dmg_pal ? obp1[{obj_ci, 1'b0} +: 2] : obp0[{obj_ci, 1'b0} +: 2];

            use_obj   = obj_hit && !(line_lcdc[0] && obj_bg_prio && bg_ci != 2'd0);
            cram_addr = use_obj ? {3'd0, mapped_obj_ci, 1'b0} : {3'd0, mapped_bg_ci, 1'b0};
        end
    end

    // Stage 1 -> Stage 2 pipeline registers (breaks 10-sprite search from 64B CRAM mux)
    logic        emit_en;
    logic        s1_we, s1_use_obj, s1_row_done, s1_frame_done;
    logic [5:0]  s1_cram_addr;
    logic [14:0] s1_addr;

    assign emit_en = rst_n_i && (rstate == R_EMIT_PIXEL);

    always_comb begin
        if (s1_use_obj) begin
            col_lo = obj_cram[s1_cram_addr];
            col_hi = obj_cram[s1_cram_addr | 6'd1];
        end else begin
            col_lo = bg_cram[s1_cram_addr];
            col_hi = bg_cram[s1_cram_addr | 6'd1];
        end
        // Convert GBC BGR555 ({x, B[4:0], G[4:0], R[4:0]}) to framebuffer {R5, G5, B5}
        out_rgb555 = {col_lo[4:0], col_hi[1:0], col_lo[7:5], col_hi[6:2]};
    end

    always_ff @(posedge clk_i) begin
        if (!rst_n_i) begin
            s1_we         <= 1'b0;
            s1_use_obj    <= 1'b0;
            s1_cram_addr  <= 6'd0;
            s1_addr       <= 15'd0;
            s1_row_done   <= 1'b0;
            s1_frame_done <= 1'b0;
            ppu_we_o      <= 1'b0;
            ppu_addr_o    <= 15'd0;
            ppu_color_o   <= 15'd0;
            row_done_o    <= 1'b0;
            frame_done_o  <= 1'b0;
        end else begin
            // Stage 1: latch priority & CRAM index
            s1_we         <= emit_en;
            s1_use_obj    <= use_obj;
            s1_cram_addr  <= cram_addr;
            s1_addr       <= fb_line_base + {7'd0, px_x};
            s1_row_done   <= emit_en && (px_x == 8'd159);
            s1_frame_done <= emit_en && (px_x == 8'd159) && (ly == 8'd143);

            // Stage 2: CRAM read -> framebuffer write
            ppu_we_o      <= s1_we;
            ppu_addr_o    <= s1_addr;
            ppu_color_o   <= out_rgb555;
            row_done_o    <= s1_row_done;
            frame_done_o  <= s1_frame_done;
        end
    end

    // Renderer FSM
    always_ff @(posedge clk_i) begin
        if (!rst_n_i) begin
            rstate             <= R_IDLE;
            spr_count          <= 4'd0;
            spr_idx            <= 4'd0;
            oam_idx            <= 6'd0;
            px_x               <= 8'd0;
            fb_line_base       <= 15'd0;
            cur_is_win         <= 1'b0;
            win_x              <= 8'd0;
            win_line           <= 8'd0;
            win_used_this_line <= 1'b0;
            bg_tile_id         <= 8'd0;
            bg_tile_attr       <= 8'd0;
            bg_row_lo          <= 8'd0;
            bg_row_hi          <= 8'd0;
            bg_px_in_tile      <= 3'd0;
            tmp_y              <= 8'd0;
            tmp_x              <= 8'd0;
            tmp_t              <= 8'd0;
            line_lcdc          <= 8'd0;
            line_scx           <= 8'd0;
            line_scy           <= 8'd0;
            line_wx            <= 8'd0;
            line_window_enabled <= 1'b0;
            oam_tall_sprites    <= 1'b0;
        end else if (!lcd_en) begin
            rstate             <= R_IDLE;
            win_line           <= 8'd0;
            win_used_this_line <= 1'b0;
        end else begin
            // Reset window line counter at start of VBlank
            if (vblank_irq_o) begin
                win_line <= 8'd0;
            end

            case (rstate)
                R_IDLE: begin
                    if (start_oam_scan) begin
                        oam_tall_sprites <= lcdc[2];
                        oam_idx   <= 6'd0;
                        spr_count <= 4'd0;
                        rstate    <= R_OAM_REQ_Y;
                    end else if (start_line_render) begin
                        // Keep tile ID, attributes, row data and fine scroll in
                        // the same coordinate system for this scanline.
                        line_lcdc          <= lcdc;
                        line_scx           <= scx;
                        line_scy           <= scy;
                        line_wx            <= wx;
                        line_window_enabled <= lcdc[5] && (cgb_mode_i || lcdc[0]) && (ly >= wy);
                        px_x               <= 8'd0;
                        fb_line_base       <= {ly, 7'd0} + {2'd0, ly, 5'd0}; // ly * 160
                        spr_idx            <= 4'd0;
                        win_used_this_line <= 1'b0;
                        if (spr_count != 4'd0) begin
                            rstate <= R_SPR_REQ_LO;
                        end else begin
                            rstate <= R_START_BG;
                        end
                    end
                end

                // --- Mode 2 OAM Scan ---
                R_OAM_REQ_Y: rstate <= R_OAM_CAP_Y;
                R_OAM_CAP_Y: begin
                    tmp_y <= oam_rdata_i;
                    // Check vertical intersection early
                    if ((spr_count < 4'd10) &&
                        ({1'b0, ly} + 9'd16 >= {1'b0, oam_rdata_i}) &&
                        ({1'b0, ly} + 9'd16 <  {1'b0, oam_rdata_i} + {1'b0, spr_height})) begin
                        rstate <= R_OAM_REQ_X;
                    end else if (oam_idx == 6'd39) begin
                        rstate <= R_IDLE;
                    end else begin
                        oam_idx <= oam_idx + 6'd1;
                        rstate  <= R_OAM_REQ_Y;
                    end
                end
                R_OAM_REQ_X: rstate <= R_OAM_CAP_X;
                R_OAM_CAP_X: begin
                    tmp_x  <= oam_rdata_i;
                    rstate <= R_OAM_REQ_T;
                end
                R_OAM_REQ_T: rstate <= R_OAM_CAP_T;
                R_OAM_CAP_T: begin
                    tmp_t  <= oam_rdata_i;
                    rstate <= R_OAM_REQ_A;
                end
                R_OAM_REQ_A: rstate <= R_OAM_CAP_A;
                R_OAM_CAP_A: begin
                    spr_y[spr_count]    <= tmp_y;
                    spr_x[spr_count]    <= tmp_x;
                    spr_tile[spr_count] <= tmp_t;
                    spr_attr[spr_count] <= oam_rdata_i;
                    spr_count           <= spr_count + 4'd1;
                    if (oam_idx == 6'd39) begin
                        rstate <= R_IDLE;
                    end else begin
                        oam_idx <= oam_idx + 6'd1;
                        rstate  <= R_OAM_REQ_Y;
                    end
                end

                // --- Mode 3 Sprite Tile Row Fetch ---
                R_SPR_REQ_LO: rstate <= R_SPR_CAP_LO;
                R_SPR_CAP_LO: begin
                    spr_lo[spr_idx] <= vram_rdata_i;
                    rstate          <= R_SPR_REQ_HI;
                end
                R_SPR_REQ_HI: rstate <= R_SPR_CAP_HI;
                R_SPR_CAP_HI: begin
                    spr_hi[spr_idx] <= vram_rdata_i;
                    if (spr_idx + 4'd1 >= spr_count) begin
                        rstate <= R_START_BG;
                    end else begin
                        spr_idx <= spr_idx + 4'd1;
                        rstate  <= R_SPR_REQ_LO;
                    end
                end

                // --- Mode 3 BG / Window Tile Fetch ---
                R_START_BG: begin
                    cur_is_win    <= line_window_enabled && (line_wx <= 8'd7);
                    win_x         <= (line_wx <= 8'd7) ? (8'd7 - line_wx) : 8'd0;
                    bg_px_in_tile <= (line_window_enabled && (line_wx <= 8'd7))
                                     ? (3'd7 - line_wx[2:0]) : line_scx[2:0];
                    rstate        <= R_BG_REQ_ID;
                end
                R_BG_REQ_ID: rstate <= R_BG_CAP_ID;
                R_BG_CAP_ID: begin
                    bg_tile_id <= vram_rdata_i;
                    rstate     <= cgb_mode_i ? R_BG_REQ_ATTR : R_BG_REQ_LO;
                end
                R_BG_REQ_ATTR: rstate <= R_BG_CAP_ATTR;
                R_BG_CAP_ATTR: begin
                    bg_tile_attr <= vram_rdata_i;
                    rstate       <= R_BG_REQ_LO;
                end
                R_BG_REQ_LO: rstate <= R_BG_CAP_LO;
                R_BG_CAP_LO: begin
                    bg_row_lo <= vram_rdata_i;
                    rstate    <= R_BG_REQ_HI;
                end
                R_BG_REQ_HI: rstate <= R_BG_CAP_HI;
                R_BG_CAP_HI: begin
                    bg_row_hi <= vram_rdata_i;
                    rstate    <= R_EMIT_PIXEL;
                end

                // --- Mode 3 Emit Pixel ---
                R_EMIT_PIXEL: begin
                    if (cur_is_win) begin
                        win_used_this_line <= 1'b1;
                    end
                    if (px_x == 8'd159) begin
                        if (win_used_this_line || cur_is_win) begin
                            win_line <= win_line + 8'd1;
                        end
                        rstate <= R_IDLE;
                    end else begin
                        logic [7:0] nx;
                        logic       n_is_win;
                        nx       = px_x + 8'd1;
                        n_is_win = line_window_enabled && ({1'b0, nx} + 9'd7 >= {1'b0, line_wx});
                        px_x     <= nx;

                        if (n_is_win && !cur_is_win) begin
                            // Transitioned from BG into Window mid-scanline
                            cur_is_win    <= 1'b1;
                            win_x         <= 8'd0;
                            bg_px_in_tile <= 3'd0;
                            rstate        <= R_BG_REQ_ID;
                        end else begin
                            if (cur_is_win) win_x <= win_x + 8'd1;
                            if (bg_px_in_tile == 3'd7) begin
                                bg_px_in_tile <= 3'd0;
                                rstate        <= R_BG_REQ_ID;
                            end else begin
                                bg_px_in_tile <= bg_px_in_tile + 3'd1;
                                rstate        <= R_EMIT_PIXEL;
                            end
                        end
                    end
                end

                default: rstate <= R_IDLE;
            endcase
        end
    end
endmodule
