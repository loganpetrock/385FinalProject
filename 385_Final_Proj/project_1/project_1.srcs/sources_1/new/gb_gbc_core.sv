`timescale 1ns / 1ps

// Complete Game Boy Color (CGB) System Core.
// Integrates:
//   - Sharp SM83-compatible CPU (sm83_wrapper / GBse)
//   - Fractional 4.194304 MHz / 8.388608 MHz clock-enable generator + KEY1 double-speed
//   - CGB post-boot stub (0x0000-0x00FF until 0xFF50 write -> PC=0x0100, A=0x11)
//   - Header-selected MBC3/MBC5 banking + 32 KiB external cartridge RAM
//   - 16 KiB banked VRAM (VBK 0xFF4F), 32 KiB banked WRAM (SVBK 0xFF70) + Echo RAM
//   - 160-byte OAM + HRAM + IO registers
//   - Timers (DIV/TIMA/TMA/TAC), Interrupt Controller (IF/IE), Joypad IRQ
//   - Unified OAM DMA (0xFF46) + CGB GDMA/HDMA (0xFF51-0xFF55)
//   - Scanline-accurate GBC PPU (gb_ppu_gbc) driving the 160x144 RGB555 framebuffer
module gb_gbc_core #(
    parameter bit USE_MBC5         = 1'b1,
    parameter bit ENABLE_BOOT_STUB = 1'b1,
    parameter bit ENABLE_CLK_DIV   = 1'b1,
    parameter bit FAST_SIM_DIV     = 1'b0
) (
    input  logic        clk_i,      // 100 MHz system clock
    input  logic        rst_n_i,
    input  logic [7:0]  buttons_pressed_low_i,

    // Framebuffer write port (160x144 RGB555)
    output logic        pixel_we_o,
    output logic [14:0] pixel_addr_o,
    output logic [14:0] pixel_color_o,
    output logic        row_done_o,
    output logic        frame_done_o,
    output logic [7:0]  audio_left_duty_o,
    output logic [7:0]  audio_right_duty_o,

    // External DDR3 cartridge ROM interface
    output logic        cartridge_read_o,
    output logic [23:0] cartridge_addr_o,
    input  logic [7:0]  cartridge_data_i,
    input  logic        cartridge_ready_i
);
    // -------------------------------------------------------------------------
    // Clocks & Speed Control (KEY1 0xFF4D)
    // -------------------------------------------------------------------------
    logic ce_4m, ce_8m, cpu_ce, ppu_ce;
    logic double_speed;
    logic key1_prepare;
    logic dma_bus_active;
    logic cpu_ce_eff;
    logic cart_header_valid;
    logic [7:0] cart_type;
    logic [2:0] cart_rom_size;
    logic [7:0] cart_ram_size;
    logic cgb_mode;
    logic [1:0] header_field;
    logic header_wait_release;
    logic [8:0] header_addr;
    wire probing_cart = USE_MBC5 && !cart_header_valid;
    wire use_mbc1 = USE_MBC5 && cart_type >= 8'h01 && cart_type <= 8'h03;
    wire use_mbc3 = USE_MBC5 && cart_type >= 8'h0F && cart_type <= 8'h13;
    wire use_rom_only = USE_MBC5 && (cart_type == 8'h00 || cart_type == 8'h08 || cart_type == 8'h09);
    wire rom_only_ram = cart_type != 0 && cart_ram_size != 0;
    wire mbc3_has_timer = cart_type == 8'h0F || cart_type == 8'h10;
    wire mbc3_has_ram = cart_type == 8'h10 || cart_type == 8'h12 || cart_type == 8'h13;

    always_comb begin
        case (header_field)
            0: header_addr = 9'h143;
            1: header_addr = 9'h147;
            2: header_addr = 9'h148;
            default: header_addr = 9'h149;
        endcase
    end

    // The ROM reader holds ready until the request is released.
    always_ff @(posedge clk_i) begin
        if (!rst_n_i) begin
            cart_header_valid <= 1'b0;
            cart_type <= 8'h00;
            cart_rom_size <= 0;
            cart_ram_size <= 0;
            cgb_mode <= 1'b1;
            header_field <= 0;
            header_wait_release <= 0;
        end else if (probing_cart) begin
            if (header_wait_release) begin
                if (!cartridge_ready_i) begin
                    header_wait_release <= 0;
                    if (header_field == 3) cart_header_valid <= 1;
                    else header_field <= header_field + 1'b1;
                end
            end else if (cartridge_ready_i) begin
                header_wait_release <= 1;
                case (header_field)
                    0: cgb_mode <= cartridge_data_i[7];
                    1: cart_type <= cartridge_data_i;
                    2: cart_rom_size <= cartridge_data_i <= 8'h06 ? cartridge_data_i[2:0] : 3'd6;
                    3: cart_ram_size <= cartridge_data_i;
                endcase
            end
        end
    end

    gb_clock_gen #(
        .ENABLE_DIVIDER(ENABLE_CLK_DIV),
        .FAST_SIM_DIV  (FAST_SIM_DIV)
    ) clk_gen (
        .clk_i          (clk_i),
        .rst_n_i        (rst_n_i),
        .double_speed_i (double_speed),
        .ce_4m_o        (ce_4m),
        .ce_8m_o        (ce_8m),
        .cpu_ce_o       (cpu_ce),
        .ppu_ce_o       (ppu_ce)
    );

    assign cpu_ce_eff = cpu_ce && !dma_bus_active && !probing_cart;

    // -------------------------------------------------------------------------
    // CPU (SM83 / GBse)
    // -------------------------------------------------------------------------
    logic [15:0] cpu_addr;
    logic [7:0]  cpu_din;
    logic [7:0]  cpu_dout;
    logic        cpu_rd, cpu_wr, cpu_mreq, cpu_iorq, cpu_m1, cpu_halt, cpu_stop;
    logic        cpu_wait_n;
    logic        cpu_int_n;
    logic        prev_cpu_stop;

    sm83_wrapper cpu (
        .clk_i    (clk_i),
        .rst_n_i  (rst_n_i),
        .clken_i  (cpu_ce_eff),
        .wait_n_i (cpu_wait_n),
        .int_n_i  (cpu_int_n),
        .addr_o   (cpu_addr),
        .data_i   (cpu_din),
        .data_o   (cpu_dout),
        .rd_o     (cpu_rd),
        .wr_o     (cpu_wr),
        .mreq_o   (cpu_mreq),
        .iorq_o   (cpu_iorq),
        .m1_o     (cpu_m1),
        .halt_o   (cpu_halt),
        .stop_o   (cpu_stop)
    );

    // -------------------------------------------------------------------------
    // Interrupt Controller (IF 0xFF0F, IE 0xFFFF)
    // -------------------------------------------------------------------------
    logic        irq_ack;
    logic [7:0]  irq_vector;
    logic [7:0]  if_rdata, ie_rdata;
    logic        vblank_irq, stat_irq, timer_irq, joypad_irq;

    assign irq_ack = cpu_m1 && cpu_iorq;

    // -------------------------------------------------------------------------
    // Bus Arbitration: DMA Master vs CPU Master
    // -------------------------------------------------------------------------
    logic [15:0] dma_addr;
    logic        dma_rd, dma_wr;
    logic [7:0]  dma_wdata;

    // GBse asserts IORQ_n (not MREQ_n) for LDH / LD ($FF00+C) instructions
    wire cpu_bus_req = cpu_mreq || (cpu_iorq && (cpu_rd || cpu_wr));

    logic [15:0] bus_addr;
    logic        bus_rd, bus_wr;
    logic [7:0]  bus_wdata;
    logic        bus_wr_pulse;

    assign bus_addr     = dma_bus_active ? dma_addr  : cpu_addr;
    assign bus_rd       = dma_bus_active ? dma_rd    : (cpu_bus_req && cpu_rd);
    assign bus_wr       = dma_bus_active ? dma_wr    : (cpu_bus_req && cpu_wr);
    assign bus_wdata    = dma_bus_active ? dma_wdata : cpu_dout;
    assign bus_wr_pulse = dma_bus_active ? dma_wr    : (cpu_ce_eff && cpu_wait_n && cpu_bus_req && cpu_wr);

    // -------------------------------------------------------------------------
    // Boot Stub (0x0000-0x00FF until 0xFF50 written non-zero)
    // -------------------------------------------------------------------------
    logic       boot_rom_enabled;
    logic [7:0] boot_stub_data;

    gb_boot_stub boot_stub (
        .addr_i (bus_addr[7:0]),
        .cgb_mode_i(cgb_mode),
        .data_o (boot_stub_data)
    );

    wire boot_rom_hit = ENABLE_BOOT_STUB && boot_rom_enabled && (bus_addr <= 16'h00FF);
    wire rom_window   = (bus_addr <= 16'h7FFF) && !boot_rom_hit;

    // Stall CPU only when CPU itself is reading external cartridge ROM
    assign cpu_wait_n = (!dma_bus_active && cpu_mreq && cpu_rd && rom_window)
                        ? cartridge_ready_i
                        : 1'b1;

    // -------------------------------------------------------------------------
    // MBC5 Mapper & 32 KiB Cartridge External RAM (0xA000-0xBFFF)
    // -------------------------------------------------------------------------
    logic        mbc5_rom_read;
    logic [23:0] mbc5_rom_addr;
    logic        mbc5_ram_read, mbc5_ram_write;
    logic [16:0] mbc5_ram_addr;
    logic [7:0]  mbc5_ram_wdata;
    logic        mbc5_ram_enabled;
    logic [8:0]  unused_rom_bank;
    logic [3:0]  unused_ram_bank;

    gb_mbc5_mapper mbc5 (
        .clk_i         (clk_i),
        .rst_n_i       (rst_n_i),
        .mreq_i        (bus_rd || bus_wr_pulse),
        .rd_i          (bus_rd && !boot_rom_hit),
        .wr_i          (bus_wr_pulse && !dma_bus_active && !use_mbc1 && !use_mbc3 && !use_rom_only),
        .cpu_addr_i    (bus_addr),
        .cpu_wdata_i   (bus_wdata),
        .rom_read_o    (mbc5_rom_read),
        .rom_addr_o    (mbc5_rom_addr),
        .ram_read_o    (mbc5_ram_read),
        .ram_write_o   (mbc5_ram_write),
        .ram_addr_o    (mbc5_ram_addr),
        .ram_wdata_o   (mbc5_ram_wdata),
        .ram_enabled_o (mbc5_ram_enabled),
        .rom_bank_o    (unused_rom_bank),
        .ram_bank_o    (unused_ram_bank)
    );

    logic [23:0] mbc3_rom_addr;
    logic [1:0] mbc3_ram_bank;
    logic mbc3_ram_enabled;
    logic [7:0] mbc3_rtc_data;
    gb_mbc3_mapper mbc3 (
        .clk_i(clk_i), .rst_n_i(rst_n_i),
        .has_timer_i(mbc3_has_timer), .has_ram_i(mbc3_has_ram),
        .wr_i(use_mbc3 && bus_wr_pulse && !dma_bus_active),
        .addr_i(bus_addr), .wdata_i(bus_wdata), .rom_addr_o(mbc3_rom_addr),
        .ram_bank_o(mbc3_ram_bank), .ram_enabled_o(mbc3_ram_enabled),
        .rtc_data_o(mbc3_rtc_data)
    );

    logic [23:0] mbc1_rom_addr;
    logic [14:0] mbc1_ram_addr;
    logic mbc1_ram_enabled;
    gb_mbc1_mapper mbc1 (
        .clk_i(clk_i), .rst_n_i(rst_n_i), .wr_i(use_mbc1 && bus_wr_pulse && !dma_bus_active),
        .has_ram_i(cart_type != 8'h01), .rom_size_i(cart_rom_size), .ram_size_i(cart_ram_size),
        .addr_i(bus_addr), .wdata_i(bus_wdata), .rom_addr_o(mbc1_rom_addr),
        .ram_addr_o(mbc1_ram_addr), .ram_enabled_o(mbc1_ram_enabled)
    );

    assign cartridge_read_o = rst_n_i && (probing_cart ? !header_wait_release : (bus_rd && rom_window));
    assign cartridge_addr_o = probing_cart ? {15'd0, header_addr} :
                              use_mbc1 ? mbc1_rom_addr :
                              use_mbc3 ? mbc3_rom_addr :
                              (USE_MBC5 && !use_rom_only) ? mbc5_rom_addr : {8'h00, bus_addr};

    // 32 KiB inferred BRAM for cartridge RAM (4 banks x 8 KiB).
    (* ram_style = "block" *) logic [7:0] cart_ram [0:32767];
    logic [7:0] cart_ram_out;
    wire cart_ram_sel = (bus_addr >= 16'hA000) && (bus_addr <= 16'hBFFF);
    wire cart_ram_open = use_mbc1 ? mbc1_ram_enabled :
                         use_mbc3 ? mbc3_ram_enabled :
                         use_rom_only ? rom_only_ram : (!USE_MBC5 || mbc5_ram_enabled);
    wire cart_ram_en  = cart_ram_sel && cart_ram_open && (bus_rd || bus_wr_pulse);
    wire cart_ram_we  = cart_ram_sel && cart_ram_open && bus_wr_pulse;
    wire [14:0] cart_ram_idx = use_mbc1 ? mbc1_ram_addr :
                              use_mbc3 ? {mbc3_ram_bank, bus_addr[12:0]} :
                              (USE_MBC5 && !use_rom_only) ? mbc5_ram_addr[14:0] :
                              {2'b00, bus_addr[12:0]};

    always_ff @(posedge clk_i) begin
        if (cart_ram_en) begin
            if (cart_ram_we)
                cart_ram[cart_ram_idx] <= bus_wdata;
            cart_ram_out <= cart_ram[cart_ram_idx];
        end
    end

    // -------------------------------------------------------------------------
    // Memory Region Decode & CGB Banking (VBK 0xFF4F, SVBK 0xFF70)
    // -------------------------------------------------------------------------
    logic       vbk_reg;      // VRAM bank (0 or 1)
    logic [2:0] svbk_reg;     // WRAM bank (0->1, 1..7)
    logic [1:0] joyp_sel;     // JOYP bits [5:4]
    logic [3:0] prev_joyp_low4;
    logic [7:0] hram [0:126]; // 0xFF80-0xFFFE
    logic [7:0] io_misc [0:127]; // fallback storage for unimplemented IO/APU regs

    wire vram_sel = (bus_addr >= 16'h8000) && (bus_addr <= 16'h9FFF);
    wire wram_sel = (bus_addr >= 16'hC000) && (bus_addr <= 16'hFDFF); // WRAM + Echo RAM
    wire oam_sel  = (bus_addr >= 16'hFE00) && (bus_addr <= 16'hFE9F);
    wire io_sel   = (bus_addr >= 16'hFF00) && (bus_addr <= 16'hFF7F);
    wire hram_sel = (bus_addr >= 16'hFF80) && (bus_addr <= 16'hFFFE);
    wire ie_sel   = (bus_addr == 16'hFFFF);

    wire [2:0] wram_bank = bus_addr[12] ? ((svbk_reg == 3'd0) ? 3'd1 : svbk_reg) : 3'd0;
    wire [14:0] wram_bram_addr = {wram_bank, bus_addr[11:0]};
    wire [13:0] vram_bram_addr = {vbk_reg, bus_addr[12:0]};

    // JOYP row mux
    logic [3:0] joyp_low4;
    always_comb begin
        case (joyp_sel)
            2'b01:   joyp_low4 = buttons_pressed_low_i[7:4];
            2'b10:   joyp_low4 = buttons_pressed_low_i[3:0];
            2'b00:   joyp_low4 = buttons_pressed_low_i[7:4] & buttons_pressed_low_i[3:0];
            default: joyp_low4 = 4'hF;
        endcase
    end
    assign joypad_irq = |(prev_joyp_low4 & ~joyp_low4);

    // -------------------------------------------------------------------------
    // Shared BRAMs: VRAM (16 KiB), WRAM (32 KiB), OAM (256 B)
    // -------------------------------------------------------------------------
    logic [7:0]  vram_cpu_out, wram_cpu_out, oam_cpu_out;
    logic        ppu_vram_blocked, ppu_oam_blocked;
    wire         vram_bus_access = vram_sel && (dma_bus_active || !ppu_vram_blocked);
    wire         oam_bus_access = oam_sel && (dma_bus_active || !ppu_oam_blocked);
    logic        ppu_vram_rd;
    logic [13:0] ppu_vram_addr;
    logic [7:0]  ppu_vram_rdata;
    logic        ppu_oam_rd;
    logic [7:0]  ppu_oam_addr;
    logic [7:0]  ppu_oam_rdata;

    VRAM VRAM_0 (
        .clka  (clk_i),
        .ena   (ppu_vram_rd),
        .wea   (1'b0),
        .addra (ppu_vram_addr),
        .dina  (8'h00),
        .douta (ppu_vram_rdata),
        .clkb  (clk_i),
        .enb   (vram_bus_access && (bus_rd || bus_wr_pulse)),
        .web   (vram_bus_access && bus_wr_pulse),
        .addrb (vram_bram_addr),
        .dinb  (bus_wdata),
        .doutb (vram_cpu_out)
    );

    WRAM WRAM_0 (
        .clka  (1'b0),
        .ena   (1'b0),
        .wea   (1'b0),
        .addra (15'd0),
        .dina  (8'h00),
        .douta (),
        .clkb  (clk_i),
        .enb   (wram_sel && (bus_rd || bus_wr_pulse)),
        .web   (wram_sel && bus_wr_pulse),
        .addrb (wram_bram_addr),
        .dinb  (bus_wdata),
        .doutb (wram_cpu_out)
    );

    OAM OAM_0 (
        .clka  (clk_i),
        .ena   (ppu_oam_rd),
        .wea   (1'b0),
        .addra (ppu_oam_addr),
        .dina  (8'h00),
        .douta (ppu_oam_rdata),
        .clkb  (clk_i),
        .enb   (oam_bus_access && (bus_rd || bus_wr_pulse)),
        .web   (oam_bus_access && bus_wr_pulse),
        .addrb (bus_addr[7:0]),
        .dinb  (bus_wdata),
        .doutb (oam_cpu_out)
    );

    // -------------------------------------------------------------------------
    // Timer (0xFF04-0xFF07)
    // -------------------------------------------------------------------------
    wire timer_sel = io_sel && (bus_addr[6:2] == 5'b00001); // 0xFF04..0xFF07
    logic [7:0] timer_rdata;
    logic [15:0] timer_div;

    gb_timer timer (
        .clk_i       (clk_i),
        .rst_n_i     (rst_n_i),
        .ce_i        (cpu_ce),
        .reg_wr_i    (timer_sel && !dma_bus_active && cpu_bus_req && cpu_wr && cpu_wait_n),
        .reg_addr_i  (bus_addr[1:0]),
        .reg_wdata_i (bus_wdata),
        .reg_rdata_o (timer_rdata),
        .timer_irq_o (timer_irq),
        .div_o       (timer_div)
    );

    // Both CPU speeds yield a 512 Hz falling edge, including DIV resets.
    wire apu_div = double_speed ? timer_div[13] : timer_div[12];
    logic prev_apu_div;
    always_ff @(posedge clk_i)
        prev_apu_div <= rst_n_i && apu_div;

    wire apu_sel = io_sel &&
        ((bus_addr[6:0] >= 7'h10 && bus_addr[6:0] <= 7'h1E) ||
         (bus_addr[6:0] >= 7'h20 && bus_addr[6:0] <= 7'h26) ||
          bus_addr[6:4] == 3'h3);
    logic [7:0] apu_rdata;
    gb_apu_pulse apu (
        .clk_i(clk_i), .rst_n_i(rst_n_i), .dot_ce_i(ce_4m),
        .frame_tick_i(prev_apu_div && !apu_div),
        .wr_i(apu_sel && bus_wr_pulse),
        .addr_i(bus_addr[6:0]), .wdata_i(bus_wdata), .rdata_o(apu_rdata),
        .left_duty_o(audio_left_duty_o), .right_duty_o(audio_right_duty_o)
    );

    // -------------------------------------------------------------------------
    // Interrupt Controller (IF 0xFF0F, IE 0xFFFF)
    // -------------------------------------------------------------------------
    gb_interrupt_ctrl int_ctrl (
        .clk_i        (clk_i),
        .rst_n_i      (rst_n_i),
        .cpu_ce_i     (cpu_ce_eff),
        .if_wr_i      (io_sel && (bus_addr[6:0] == 7'h0F) && !dma_bus_active && cpu_bus_req && cpu_wr && cpu_wait_n),
        .ie_wr_i      (ie_sel && !dma_bus_active && cpu_bus_req && cpu_wr && cpu_wait_n),
        .wdata_i      (bus_wdata),
        .if_rdata_o   (if_rdata),
        .ie_rdata_o   (ie_rdata),
        .vblank_irq_i (vblank_irq),
        .stat_irq_i   (stat_irq),
        .timer_irq_i  (timer_irq),
        .serial_irq_i (1'b0),
        .joypad_irq_i (joypad_irq),
        .irq_ack_i    (irq_ack),
        .int_n_o      (cpu_int_n),
        .irq_vector_o (irq_vector)
    );

    // -------------------------------------------------------------------------
    // GBC PPU (0xFF40-0xFF4B, 0xFF68-0xFF6B)
    // -------------------------------------------------------------------------
    wire ppu_reg_sel = io_sel && (
        ((bus_addr[6:0] >= 7'h40) && (bus_addr[6:0] <= 7'h4B) && (bus_addr[6:0] != 7'h46)) ||
        (cgb_mode && (bus_addr[6:0] >= 7'h68) && (bus_addr[6:0] <= 7'h6B))
    );
    logic [7:0] ppu_reg_rdata;
    logic       ppu_hblank_pulse;
    logic       ppu_in_hblank;

    gb_ppu_gbc ppu (
        .clk_i          (clk_i),
        .rst_n_i        (rst_n_i),
        .ppu_ce_i       (ppu_ce),
        .cgb_mode_i     (cgb_mode),
        .cpu_ce_i       (cpu_ce_eff),
        .reg_wr_i       (ppu_reg_sel && !dma_bus_active && cpu_bus_req && cpu_wr && cpu_wait_n),
        .reg_addr_i     (bus_addr[6:0]),
        .reg_wdata_i    (bus_wdata),
        .reg_rdata_o    (ppu_reg_rdata),
        .vram_rd_o      (ppu_vram_rd),
        .vram_addr_o    (ppu_vram_addr),
        .vram_rdata_i   (ppu_vram_rdata),
        .oam_rd_o       (ppu_oam_rd),
        .oam_addr_o     (ppu_oam_addr),
        .oam_rdata_i    (ppu_oam_rdata),
        .ppu_we_o       (pixel_we_o),
        .ppu_addr_o     (pixel_addr_o),
        .ppu_color_o    (pixel_color_o),
        .row_done_o     (row_done_o),
        .frame_done_o   (frame_done_o),
        .vblank_irq_o   (vblank_irq),
        .stat_irq_o     (stat_irq),
        .hblank_pulse_o (ppu_hblank_pulse),
        .in_hblank_o    (ppu_in_hblank),
        .cpu_vram_blocked_o (ppu_vram_blocked),
        .cpu_oam_blocked_o  (ppu_oam_blocked)
    );

    // -------------------------------------------------------------------------
    // Unified OAM DMA + CGB GDMA / HDMA (0xFF46, 0xFF51-0xFF55)
    // -------------------------------------------------------------------------
    logic [7:0] oam_dma_rdata, hdma5_rdata;
    logic [7:0] bus_rdata;

    wire cpu_io_wr    = !dma_bus_active && io_sel && cpu_bus_req && cpu_wr && cpu_wait_n;
    wire cpu_bus_idle = !cpu_rd && !cpu_wr && !cpu_m1;

    gb_dma_ctrl dma (
        .clk_i              (clk_i),
        .rst_n_i            (rst_n_i),
        .cpu_ce_i           (cpu_ce_eff),
        .oam_dma_wr_i       (cpu_io_wr && (bus_addr[6:0] == 7'h46)),
        .hdma1_wr_i         (cgb_mode && cpu_io_wr && (bus_addr[6:0] == 7'h51)),
        .hdma2_wr_i         (cgb_mode && cpu_io_wr && (bus_addr[6:0] == 7'h52)),
        .hdma3_wr_i         (cgb_mode && cpu_io_wr && (bus_addr[6:0] == 7'h53)),
        .hdma4_wr_i         (cgb_mode && cpu_io_wr && (bus_addr[6:0] == 7'h54)),
        .hdma5_wr_i         (cgb_mode && cpu_io_wr && (bus_addr[6:0] == 7'h55)),
        .reg_wdata_i        (bus_wdata),
        .oam_dma_rdata_o    (oam_dma_rdata),
        .hdma5_rdata_o      (hdma5_rdata),
        .ppu_hblank_pulse_i (ppu_hblank_pulse),
        .ppu_in_hblank_i    (ppu_in_hblank),
        .cpu_bus_idle_i     (cpu_bus_idle),
        .dma_bus_active_o   (dma_bus_active),
        .dma_addr_o         (dma_addr),
        .dma_rd_o           (dma_rd),
        .dma_wr_o           (dma_wr),
        .dma_wdata_o        (dma_wdata),
        .mem_rdata_i        (bus_rdata),
        .mem_ready_i        (cartridge_ready_i)
    );

    wire dmg_unused_reg = !cgb_mode &&
        (bus_addr[6:0] == 7'h4D || bus_addr[6:0] == 7'h4F ||
         (bus_addr[6:0] >= 7'h51 && bus_addr[6:0] <= 7'h56) ||
         (bus_addr[6:0] >= 7'h68 && bus_addr[6:0] <= 7'h6C) ||
         bus_addr[6:0] == 7'h70);

    // -------------------------------------------------------------------------
    // Read Data Mux (CPU & DMA)
    // -------------------------------------------------------------------------
    always_comb begin
        bus_rdata = 8'hFF;
        if (boot_rom_hit) begin
            bus_rdata = boot_stub_data;
        end else if (bus_addr <= 16'h7FFF) begin
            bus_rdata = cartridge_data_i;
        end else if (vram_sel) begin
            bus_rdata = vram_bus_access ? vram_cpu_out : 8'hFF;
        end else if (cart_ram_sel) begin
            bus_rdata = cart_ram_open ? cart_ram_out : (use_mbc3 ? mbc3_rtc_data : 8'hFF);
        end else if (wram_sel) begin
            bus_rdata = wram_cpu_out;
        end else if (oam_sel) begin
            bus_rdata = oam_bus_access ? oam_cpu_out : 8'hFF;
        end else if (io_sel) begin
            if (bus_addr[6:0] == 7'h00)
                bus_rdata = {2'b11, joyp_sel, joyp_low4};
            else if (timer_sel)
                bus_rdata = timer_rdata;
            else if (bus_addr[6:0] == 7'h0F)
                bus_rdata = if_rdata;
            else if (apu_sel)
                bus_rdata = apu_rdata;
            else if (ppu_reg_sel)
                bus_rdata = ppu_reg_rdata;
            else if (bus_addr[6:0] == 7'h46)
                bus_rdata = oam_dma_rdata;
            else if (dmg_unused_reg)
                bus_rdata = 8'hFF;
            else if (bus_addr[6:0] == 7'h4D)
                bus_rdata = {double_speed, 6'b111111, key1_prepare};
            else if (bus_addr[6:0] == 7'h4F)
                bus_rdata = {7'b1111111, vbk_reg};
            else if (bus_addr[6:0] == 7'h55)
                bus_rdata = hdma5_rdata;
            else if (bus_addr[6:0] == 7'h70)
                bus_rdata = {5'b11111, svbk_reg};
            else
                bus_rdata = io_misc[bus_addr[6:0]];
        end else if (hram_sel) begin
            bus_rdata = hram[bus_addr[6:0]];
        end else if (ie_sel) begin
            bus_rdata = ie_rdata;
        end
    end

    // During GBse interrupt acknowledge (m1_o && iorq_o), present IRQ vector low byte
    assign cpu_din = irq_ack ? irq_vector : bus_rdata;

    // -------------------------------------------------------------------------
    // System Registers, HRAM, KEY1 Speed Switch, Boot ROM Disable
    // -------------------------------------------------------------------------
    always_ff @(posedge clk_i) begin
        if (!rst_n_i) begin
            boot_rom_enabled <= ENABLE_BOOT_STUB;
            vbk_reg          <= 1'b0;
            svbk_reg         <= 3'd0;
            joyp_sel         <= 2'b11;
            prev_joyp_low4   <= 4'hF;
            double_speed     <= 1'b0;
            key1_prepare     <= 1'b0;
            prev_cpu_stop    <= 1'b0;
            for (int i = 0; i < 128; i++) io_misc[i] <= 8'hFF;
            io_misc[7'h01] <= 8'h00; // SB
            io_misc[7'h02] <= 8'h7E; // SC
            for (int i = 0; i < 127; i++) hram[i] <= 8'h00;
        end else begin
            prev_joyp_low4 <= joyp_low4;

            if (cpu_ce_eff) begin
                prev_cpu_stop <= cpu_stop;
                if (cpu_stop && !prev_cpu_stop && key1_prepare) begin
                    double_speed <= ~double_speed;
                    key1_prepare <= 1'b0;
                end
            end

            if (bus_wr_pulse) begin
                if (io_sel && !dmg_unused_reg) begin
                    case (bus_addr[6:0])
                        7'h00: joyp_sel     <= bus_wdata[5:4];
                        7'h4D: key1_prepare <= bus_wdata[0];
                        7'h4F: vbk_reg      <= bus_wdata[0];
                        7'h50: if (bus_wdata != 8'h00) boot_rom_enabled <= 1'b0;
                        7'h70: svbk_reg     <= bus_wdata[2:0];
                        default: if (!apu_sel) io_misc[bus_addr[6:0]] <= bus_wdata;
                    endcase
                end else if (hram_sel) begin
                    hram[bus_addr[6:0]] <= bus_wdata;
                end
            end
        end
    end
endmodule
