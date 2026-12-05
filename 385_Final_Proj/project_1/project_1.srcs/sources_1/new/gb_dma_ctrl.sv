`timescale 1ns / 1ps

// Unified Game Boy / Game Boy Color DMA Controller:
//   - OAM DMA  (0xFF46): copies 160 bytes from {page, 8'h00} to 0xFE00..0xFE9F
//   - CGB GDMA (0xFF51..0xFF55, bit 7=0): copies (len+1)*16 bytes to VRAM
//   - CGB HDMA (0xFF51..0xFF55, bit 7=1): copies 16 bytes per HBlank to VRAM
//
// Runs at full system clock (100 MHz) while stalling the CPU clock enable
// (dma_bus_active_o) only during active byte transfers. Properly waits for
// external cartridge ROM readiness (mem_ready_i) when source is 0x0000-0x7FFF.
module gb_dma_ctrl (
    input  logic        clk_i,
    input  logic        rst_n_i,
    input  logic        cpu_ce_i,

    // Register writes from CPU (qualified by cpu_ce_i)
    input  logic        oam_dma_wr_i,   // 0xFF46
    input  logic        hdma1_wr_i,     // 0xFF51
    input  logic        hdma2_wr_i,     // 0xFF52
    input  logic        hdma3_wr_i,     // 0xFF53
    input  logic        hdma4_wr_i,     // 0xFF54
    input  logic        hdma5_wr_i,     // 0xFF55
    input  logic [7:0]  reg_wdata_i,

    output logic [7:0]  oam_dma_rdata_o,
    output logic [7:0]  hdma5_rdata_o,

    // PPU HBlank trigger (single-cycle pulse when entering Mode 0 on LY < 144)
    input  logic        ppu_hblank_pulse_i,
    input  logic        ppu_in_hblank_i,
    // Only start an HDMA burst when the CPU is not mid-read/write/M1
    input  logic        cpu_bus_idle_i,

    // Bus master interface into Memory_Wrapper
    output logic        dma_bus_active_o,
    output logic [15:0] dma_addr_o,
    output logic        dma_rd_o,
    output logic        dma_wr_o,
    output logic [7:0]  dma_wdata_o,
    input  logic [7:0]  mem_rdata_i,
    input  logic        mem_ready_i     // 1 for BRAM/RAM, cartridge_ready_i for ROM
);
    typedef enum logic [2:0] {
        IDLE,
        READ_REQ,
        READ_WAIT,
        WRITE_BYTE
    } state_t;

    state_t state;

    logic [7:0]  oam_dma_page;
    logic [15:0] hdma_src;
    logic [12:0] hdma_dst;      // offset within 0x8000-0x9FFF
    logic [6:0]  hdma_blocks;   // remaining blocks minus 1
    logic        hdma_active;   // HBlank DMA armed/running
    logic        hdma_hblank_pending;

    // Active transfer context
    logic        xfer_is_oam;
    logic [15:0] xfer_src;
    logic [15:0] xfer_dst;
    logic [11:0] xfer_rem;      // bytes remaining in current burst
    logic [7:0]  xfer_byte;

    assign oam_dma_rdata_o  = oam_dma_page;
    assign hdma5_rdata_o    = hdma_active ? {1'b0, hdma_blocks} : 8'hFF;
    assign dma_bus_active_o = (state != IDLE);

    always_comb begin
        dma_addr_o  = 16'h0000;
        dma_rd_o    = 1'b0;
        dma_wr_o    = 1'b0;
        dma_wdata_o = xfer_byte;
        case (state)
            READ_REQ, READ_WAIT: begin
                dma_addr_o = xfer_src;
                dma_rd_o   = 1'b1;
            end
            WRITE_BYTE: begin
                dma_addr_o  = xfer_dst;
                dma_wr_o    = 1'b1;
                dma_wdata_o = xfer_byte;
            end
            default: begin end
        endcase
    end

    wire src_is_rom = (xfer_src <= 16'h7FFF);

    always_ff @(posedge clk_i) begin
        if (!rst_n_i) begin
            state               <= IDLE;
            oam_dma_page        <= 8'hFF;
            hdma_src            <= 16'h0000;
            hdma_dst            <= 13'h0000;
            hdma_blocks         <= 7'h7F;
            hdma_active         <= 1'b0;
            hdma_hblank_pending <= 1'b0;
            xfer_is_oam         <= 1'b0;
            xfer_src            <= 16'h0000;
            xfer_dst            <= 16'h0000;
            xfer_rem            <= 12'd0;
            xfer_byte           <= 8'h00;
        end else begin
            if (ppu_hblank_pulse_i && hdma_active) begin
                hdma_hblank_pending <= 1'b1;
            end

            // Register writes from CPU (only when bus is idle / CPU active)
            if (cpu_ce_i && (state == IDLE)) begin
                if (hdma1_wr_i) hdma_src[15:8] <= reg_wdata_i;
                if (hdma2_wr_i) hdma_src[7:0]  <= {reg_wdata_i[7:4], 4'b0000};
                if (hdma3_wr_i) hdma_dst[12:8] <= reg_wdata_i[4:0];
                if (hdma4_wr_i) hdma_dst[7:0]  <= {reg_wdata_i[7:4], 4'b0000};

                if (oam_dma_wr_i) begin
                    oam_dma_page <= reg_wdata_i;
                    xfer_is_oam  <= 1'b1;
                    xfer_src     <= {reg_wdata_i, 8'h00};
                    xfer_dst     <= 16'hFE00;
                    xfer_rem     <= 12'd160;
                    state        <= READ_REQ;
                end else if (hdma5_wr_i) begin
                    if (hdma_active && !reg_wdata_i[7]) begin
                        // Cancel active HBlank DMA
                        hdma_active         <= 1'b0;
                        hdma_hblank_pending <= 1'b0;
                    end else if (!reg_wdata_i[7]) begin
                        // General-Purpose DMA (immediate)
                        hdma_active         <= 1'b0;
                        hdma_hblank_pending <= 1'b0;
                        hdma_blocks         <= 7'h7F;
                        xfer_is_oam         <= 1'b0;
                        xfer_src            <= hdma_src;
                        xfer_dst            <= {3'b100, hdma_dst}; // 0x8000..0x9FF0
                        xfer_rem            <= ({5'b0, reg_wdata_i[6:0]} + 12'd1) << 4;
                        state               <= READ_REQ;
                    end else begin
                        // HBlank DMA: 16 bytes per HBlank
                        hdma_active         <= 1'b1;
                        hdma_blocks         <= reg_wdata_i[6:0];
                        hdma_hblank_pending <= ppu_in_hblank_i;
                    end
                end
            end

            case (state)
                IDLE: begin
                    // If no CPU write just started a transfer, service pending HDMA block
                    // only when the CPU bus is idle so we never clobber an in-flight read.
                    if (!(cpu_ce_i && (oam_dma_wr_i || hdma5_wr_i)) &&
                        hdma_active && hdma_hblank_pending && cpu_bus_idle_i) begin
                        hdma_hblank_pending <= 1'b0;
                        xfer_is_oam         <= 1'b0;
                        xfer_src            <= hdma_src;
                        xfer_dst            <= {3'b100, hdma_dst};
                        xfer_rem            <= 12'd16;
                        state               <= READ_REQ;
                    end
                end

                READ_REQ: begin
                    // Present address for 1 cycle (BRAM latency = 1; ROM waits in READ_WAIT)
                    state <= READ_WAIT;
                end

                READ_WAIT: begin
                    if (!src_is_rom || mem_ready_i) begin
                        xfer_byte <= mem_rdata_i;
                        state     <= WRITE_BYTE;
                    end
                end

                WRITE_BYTE: begin
                    xfer_src <= xfer_src + 16'd1;
                    xfer_dst <= xfer_dst + 16'd1;
                    if (!xfer_is_oam) begin
                        hdma_src <= hdma_src + 16'd1;
                        hdma_dst <= hdma_dst + 13'd1;
                    end

                    if (xfer_rem <= 12'd1) begin
                        state <= IDLE;
                        if (!xfer_is_oam && hdma_active) begin
                            if (hdma_blocks == 7'd0) begin
                                hdma_active <= 1'b0;
                                hdma_blocks <= 7'h7F;
                            end else begin
                                hdma_blocks <= hdma_blocks - 7'd1;
                            end
                        end
                    end else begin
                        xfer_rem <= xfer_rem - 12'd1;
                        state    <= READ_REQ;
                    end
                end

                default: state <= IDLE;
            endcase
        end
    end
endmodule
