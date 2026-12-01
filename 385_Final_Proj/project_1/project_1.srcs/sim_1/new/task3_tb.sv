`timescale 1ns / 1ps

module Memory_Wrapper_tb();

    logic        clk_i;
    logic        rst_n_i;
    logic [15:0] addr_o;
    logic [7:0]  data_i;
    logic [7:0]  data_o;
    logic        rd_o;
    logic        wr_o;
    logic        mreq_i;
    logic [7:0]  buttons_pressed_low;
    logic [15:0] ppu_addr_o;
    // CPU/PPU integration: drives the new explicit Port A request input.
    logic        ppu_rd_i;
    logic [7:0]  ppu_data_o;
    logic        ddr3_r_o;

    int tests_run;

    Memory_Wrapper uut (
        .rst_n_i(rst_n_i),
        .cpu_clk_i(clk_i),
        .ppu_clk_i(clk_i),
        .ppu_rd_i(ppu_rd_i),
        .addr_o (addr_o),
        .ppu_addr_o(ppu_addr_o),
        .data_i (data_i),
        .data_o (data_o),
        .ppu_data_o(ppu_data_o),
        .rd_o   (rd_o),
        .wr_o   (wr_o),
        .mreq_i (mreq_i),
        .buttons_pressed_low(buttons_pressed_low),
        .ddr3_r_o(ddr3_r_o)
    );

    // 100 MHz master clock.
    initial begin
        clk_i = 1'b0;
        forever #5 clk_i = ~clk_i;
    end

    // Drive writes on the falling edge so address, data, and write enable are
    // stable before the memory samples them on the following rising edge.
    task automatic write_byte(
        input logic [15:0] address,
        input logic [7:0]  value
    );
        @(negedge clk_i);
        addr_o = address;
        data_i = value;
        rd_o   = 1'b0;
        wr_o   = 1'b1;

        @(posedge clk_i);
        #1;

        @(negedge clk_i);
        wr_o = 1'b0;
    endtask

    // VRAM port A is reserved for the PPU and uses Game Boy addresses in the
    // 0x8000-0x9FFF range. Its synchronous data appears after a rising edge.
    task automatic expect_ppu_vram_byte(
        input logic [15:0] address,
        input logic [7:0]  expected
    );
        @(negedge clk_i);
        ppu_addr_o = address;
        ppu_rd_i = 1'b1;

        @(posedge clk_i);
        #1;

        tests_run++;
        assert (ppu_data_o === expected)
            else $fatal(
                1,
                "PPU VRAM read failed at 0x%04h: expected 0x%02h, received 0x%02h",
                address,
                expected,
                ppu_data_o
            );

        @(negedge clk_i);
        ppu_rd_i = 1'b0;
    endtask

    // The test ROM is a synchronous BRAM. Its data is visible after the
    // first rising edge and the wrapper releases its ready signal after the
    // second, matching the latency used by CPU_top.
    task automatic expect_rom_byte(
        input logic [15:0] address,
        input logic [7:0]  expected
    );
        @(negedge clk_i);
        addr_o = address;
        rd_o   = 1'b1;
        wr_o   = 1'b0;

        @(posedge clk_i);
        #1;
        assert (data_o === expected)
            else $fatal(1,
                "Test ROM read failed at 0x%04h: expected 0x%02h, received 0x%02h",
                address, expected, data_o);
        assert (ddr3_r_o === 1'b0)
            else $fatal(1, "Test ROM ready asserted too early at 0x%04h", address);

        @(posedge clk_i);
        #1;
        tests_run++;
        assert (ddr3_r_o === 1'b1)
            else $fatal(1, "Test ROM ready did not assert at 0x%04h", address);

        @(negedge clk_i);
        rd_o = 1'b0;

        // Account for both stages of the wrapper's ready pipeline returning
        // to idle before beginning another ROM transaction.
        repeat (2) @(posedge clk_i);
        #1;
        assert (ddr3_r_o === 1'b0)
            else $fatal(1, "Test ROM ready did not return low after a read");
    endtask

    // All implemented regions are checked after one rising edge. This covers
    // the one-cycle BRAM latency and is also valid for the combinational reads
    // from IO, HRAM, and IE.
    task automatic expect_byte(
        input logic [15:0] address,
        input logic [7:0]  expected,
        input string       region_name
    );
        @(negedge clk_i);
        addr_o = address;
        rd_o   = 1'b1;
        wr_o   = 1'b0;

        @(posedge clk_i);
        #1;

        tests_run++;
        assert (data_o === expected)
            else $fatal(
                1,
                "%s read failed at 0x%04h: expected 0x%02h, received 0x%02h",
                region_name,
                address,
                expected,
                data_o
            );

        @(negedge clk_i);
        rd_o = 1'b0;
    endtask

    initial begin
        addr_o    = 16'h0000;
        data_i    = 8'h00;
        rd_o      = 1'b0;
        wr_o      = 1'b0;
        mreq_i    = 1'b1;
        buttons_pressed_low = 8'hFF;
        ppu_addr_o = 16'h0000;
        ppu_rd_i = 1'b0;
        rst_n_i   = 1'b0;
        tests_run = 0;

        repeat (2) @(posedge clk_i);
        #1;
        assert (ddr3_r_o === 1'b0)
            else $fatal(1, "ROM ready was not reset");
        rst_n_i = 1'b1;

        // Check both boundaries of each BRAM-backed address region.
        write_byte(16'h8000, 8'h81);
        write_byte(16'h9FFF, 8'h9F);
        expect_byte(16'h8000, 8'h81, "VRAM");
        expect_byte(16'h9FFF, 8'h9F, "VRAM");
        expect_ppu_vram_byte(16'h8000, 8'h81);
        expect_ppu_vram_byte(16'h9FFF, 8'h9F);

        write_byte(16'hC000, 8'h42);
        write_byte(16'hDFFF, 8'hDF);
        expect_byte(16'hC000, 8'h42, "WRAM");
        expect_byte(16'hDFFF, 8'hDF, "WRAM");

        write_byte(16'hFE00, 8'hE0);
        write_byte(16'hFE9F, 8'hE9);
        expect_byte(16'hFE00, 8'hE0, "OAM");
        expect_byte(16'hFE9F, 8'hE9, "OAM");

        // JOYP returns active-low inputs in Pan Docs bit order. Use a pattern
        // that distinguishes the action and direction rows:
        // {Start, Select, B, A, Down, Up, Left, Right} = 0110_1001.
        buttons_pressed_low = 8'b0110_1001;
        expect_byte(16'hFF00, 8'hFF, "JOYP reset/no row selected");
        write_byte(16'hFF00, 8'h10); // P15 low: action buttons
        expect_byte(16'hFF00, 8'hD6, "JOYP action row");
        write_byte(16'hFF00, 8'h20); // P14 low: directions
        expect_byte(16'hFF00, 8'hE9, "JOYP direction row");
        write_byte(16'hFF00, 8'h00); // both rows selected
        expect_byte(16'hFF00, 8'hC0, "JOYP both rows");
        write_byte(16'hFF00, 8'h3F); // low nibble is read-only
        expect_byte(16'hFF00, 8'hFF, "JOYP no row selected");

        // Check the other boundary of the register-backed IO region.
        write_byte(16'hFF7F, 8'h7F);
        expect_byte(16'hFF7F, 8'h7F, "IO");

        write_byte(16'hFF80, 8'hA5);
        write_byte(16'hFFFE, 8'hFE);
        expect_byte(16'hFF80, 8'hA5, "HRAM");
        expect_byte(16'hFFFE, 8'hFE, "HRAM");

        write_byte(16'hFFFF, 8'h0F);
        expect_byte(16'hFFFF, 8'h0F, "IE");

        // Verify the first and last bytes of the checkpoint program along
        // with the ROM-ready latency added by the integration.
        expect_rom_byte(16'h0000, 8'h3E);
        expect_rom_byte(16'h000A, 8'hFE);
        expect_byte(16'hA000, 8'h00, "Unmapped cartridge RAM");
        expect_byte(16'hFEA0, 8'h00, "Unusable region");

        // MREQ must qualify register-backed writes.
        mreq_i = 1'b0;
        write_byte(16'hFF80, 8'h3C);
        mreq_i = 1'b1;
        expect_byte(16'hFF80, 8'hA5, "MREQ-qualified HRAM");

        // An unqualified ROM read must return the wrapper default, not the
        // external-memory placeholder value.
        @(negedge clk_i);
        addr_o = 16'h0000;
        rd_o   = 1'b1;
        mreq_i = 1'b0;
        #1;
        tests_run++;
        assert (data_o === 8'h00)
            else $fatal(1, "Unqualified ROM read returned %02h", data_o);
        rd_o   = 1'b0;
        mreq_i = 1'b1;

        $display("PASS: all %0d memory-wrapper checks succeeded", tests_run);
        $finish;
    end

endmodule
