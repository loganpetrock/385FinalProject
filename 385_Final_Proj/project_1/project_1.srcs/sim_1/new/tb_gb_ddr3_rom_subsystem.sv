`timescale 1ns / 1ps

module tb_gb_ddr3_rom_subsystem;
    logic cpu_clk = 1'b0;
    logic ui_clk  = 1'b0;
    logic cpu_rst_n = 1'b0;
    logic ui_clk_sync_rst = 1'b1;
    logic init_calib_complete = 1'b0;

    logic        cpu_read = 1'b0;
    logic [23:0] cpu_addr = '0;
    logic [7:0]  cpu_data;
    logic        cpu_ready;
    logic        cpu_error;
    logic        cpu_ddr_available;

    logic [26:0] app_addr;
    logic [2:0]  app_cmd;
    logic        app_en;
    logic        app_rdy = 1'b0;
    logic [63:0] app_rd_data = '0;
    logic        app_rd_data_valid = 1'b0;
    logic        app_rd_data_end = 1'b0;

    logic [31:0] prng = 32'h385D_DA73;
    logic        force_backpressure = 1'b0;
    logic        inject_short_burst = 1'b0;
    logic [1:0]  model_state = 2'd0;
    integer      delay_count = 0;
    integer      command_count = 0;
    logic [26:0] accepted_app_addr = '0;

    always #5 cpu_clk = ~cpu_clk;
    always #3 ui_clk  = ~ui_clk;

    function automatic logic [31:0] lfsr_next(input logic [31:0] value);
        lfsr_next = {value[30:0],
                     value[31] ^ value[21] ^ value[1] ^ value[0]};
    endfunction

    function automatic logic [7:0] expected_byte(input logic [23:0] address);
        expected_byte = address[7:0] ^ address[15:8] ^
                        address[23:16] ^ 8'hA5;
    endfunction

    function automatic logic [63:0] make_beat(
        input logic [23:0] burst_base,
        input integer      byte_offset
    );
        logic [63:0] result;
        integer byte_number;
        begin
            result = '0;
            for (byte_number = 0; byte_number < 8;
                 byte_number = byte_number + 1)
                result[byte_number * 8 +: 8] =
                    expected_byte(burst_base + byte_offset + byte_number);
            make_beat = result;
        end
    endfunction

    gb_ddr3_rom_subsystem dut (
        .cpu_clk_i                 (cpu_clk),
        .cpu_rst_n_i               (cpu_rst_n),
        .cpu_read_i                (cpu_read),
        .cpu_rom_addr_i            (cpu_addr),
        .cpu_data_o                (cpu_data),
        .cpu_ready_o               (cpu_ready),
        .cpu_error_o               (cpu_error),
        .cpu_ddr_available_o       (cpu_ddr_available),
        .ui_clk_i                  (ui_clk),
        .ui_clk_sync_rst_i         (ui_clk_sync_rst),
        .init_calib_complete_i     (init_calib_complete),
        .rom_ready_i               (1'b1),
        .app_addr_o                (app_addr),
        .app_cmd_o                 (app_cmd),
        .app_en_o                  (app_en),
        .app_rdy_i                 (app_rdy),
        .app_rd_data_i             (app_rd_data),
        .app_rd_data_valid_i       (app_rd_data_valid),
        .app_rd_data_end_i         (app_rd_data_end)
    );

    // Behavioral model of the relevant MIG read-side contract. It applies
    // deterministic backpressure and variable return latency, then emits two
    // low-address-first 64-bit beats for each accepted BL8 read command.
    always @(posedge ui_clk) begin
        app_rd_data_valid <= 1'b0;
        app_rd_data_end   <= 1'b0;

        if (ui_clk_sync_rst || !init_calib_complete) begin
            app_rdy      <= 1'b0;
            model_state  <= 2'd0;
            delay_count  <= 0;
        end else begin
            prng     <= lfsr_next(prng);
            app_rdy  <= !force_backpressure && (prng[0] || prng[3]);

            case (model_state)
                2'd0: begin
                    if (app_en && app_rdy) begin
                        assert (app_cmd == 3'b001)
                            else $fatal(1, "MIG command was not READ");
                        assert (app_addr[2:0] == 3'b000)
                            else $fatal(1, "MIG address was not BL8 aligned");
                        accepted_app_addr <= app_addr;
                        command_count     <= command_count + 1;
                        delay_count       <= 1 + (prng[6:4] % 5);
                        model_state       <= 2'd1;
                    end
                end

                2'd1: begin
                    if (delay_count != 0) begin
                        delay_count <= delay_count - 1;
                    end else begin
                        app_rd_data <= make_beat(
                            {accepted_app_addr[22:0], 1'b0}, 0);
                        app_rd_data_valid <= 1'b1;
                        app_rd_data_end   <= inject_short_burst;
                        if (inject_short_burst) begin
                            inject_short_burst <= 1'b0;
                            model_state <= 2'd0;
                        end else begin
                            delay_count <= prng[8:7] % 3;
                            model_state <= 2'd2;
                        end
                    end
                end

                2'd2: begin
                    if (delay_count != 0) begin
                        delay_count <= delay_count - 1;
                    end else begin
                        app_rd_data <= make_beat(
                            {accepted_app_addr[22:0], 1'b0}, 8);
                        app_rd_data_valid <= 1'b1;
                        app_rd_data_end   <= 1'b1;
                        model_state      <= 2'd0;
                    end
                end

                default: model_state <= 2'd0;
            endcase
        end
    end

    task automatic start_read(input logic [23:0] address);
        @(negedge cpu_clk);
        cpu_addr = address;
        cpu_read = 1'b1;
    endtask

    task automatic finish_read;
        @(negedge cpu_clk);
        cpu_read = 1'b0;
        repeat (2) @(posedge cpu_clk);
    endtask

    task automatic expect_read(
        input logic [23:0] address,
        input logic [7:0]  wanted_data,
        input logic        wanted_error
    );
        integer timeout;
        integer commands_when_ready;
        begin
            start_read(address);
            timeout = 0;
            while (!cpu_ready && timeout < 500) begin
                @(posedge cpu_clk);
                timeout = timeout + 1;
            end
            assert (cpu_ready)
                else $fatal(1, "Timed out reading byte address %06h", address);
            #1;
            assert (cpu_data == wanted_data)
                else $fatal(1, "Read %06h: expected %02h, got %02h",
                            address, wanted_data, cpu_data);
            assert (cpu_error == wanted_error)
                else $fatal(1, "Read %06h: expected error %0b, got %0b",
                            address, wanted_error, cpu_error);

            // The CPU may hold its bus cycle after WAIT is released. Data and
            // ready must stay stable without issuing another MIG command.
            commands_when_ready = command_count;
            repeat (3) begin
                @(posedge cpu_clk);
                assert (cpu_ready && cpu_data == wanted_data &&
                        cpu_error == wanted_error)
                    else $fatal(1, "Held CPU response changed at %06h", address);
                assert (command_count == commands_when_ready)
                    else $fatal(1, "Held CPU read duplicated a MIG command");
            end
            finish_read();
        end
    endtask

    integer byte_index;
    integer commands_before_loss;
    initial begin
        repeat (4) @(posedge cpu_clk);
        cpu_rst_n = 1'b1;
        repeat (3) @(posedge ui_clk);
        ui_clk_sync_rst = 1'b0;

        // A CPU request may already be waiting while MIG calibrates.
        start_read(24'h001230);
        repeat (5) @(posedge cpu_clk);
        assert (!cpu_ready && !cpu_ddr_available && !app_en)
            else $fatal(1, "DDR path ran before calibration");
        init_calib_complete = 1'b1;
        wait (cpu_ddr_available);
        wait (cpu_ready);
        #1;
        assert (cpu_data == expected_byte(24'h001230) && !cpu_error)
            else $fatal(1, "Pending request failed after calibration");
        finish_read();
        assert (command_count == 1)
            else $fatal(1, "Initial request count mismatch");

        // All sixteen bytes in the same burst must hit the one-line cache.
        for (byte_index = 0; byte_index < 16; byte_index = byte_index + 1)
            expect_read(24'h001230 + byte_index,
                        expected_byte(24'h001230 + byte_index), 1'b0);
        assert (command_count == 1)
            else $fatal(1, "Same-line reads should all hit the burst cache");

        // A different 16-byte line creates exactly one new aligned command.
        expect_read(24'h02A34E, expected_byte(24'h02A34E), 1'b0);
        assert (command_count == 2)
            else $fatal(1, "Different burst did not create one command");

        // Protocol errors are returned explicitly and are not cached.
        inject_short_burst = 1'b1;
        expect_read(24'h055551, 8'hFF, 1'b1);
        assert (command_count == 3)
            else $fatal(1, "Malformed-burst command count mismatch");
        expect_read(24'h055551, expected_byte(24'h055551), 1'b0);
        assert (command_count == 4)
            else $fatal(1, "Malformed burst was incorrectly cached");

        // Calibration loss abandons an unaccepted request without a phantom
        // transaction. A fresh request must work after recalibration.
        force_backpressure = 1'b1;
        commands_before_loss = command_count;
        start_read(24'h0F0012);
        wait (app_en);
        init_calib_complete = 1'b0;
        repeat (5) @(posedge cpu_clk);
        assert (!cpu_ddr_available && !cpu_ready)
            else $fatal(1, "CPU path remained available after calibration loss");
        finish_read();
        assert (command_count == commands_before_loss)
            else $fatal(1, "Unaccepted command survived calibration loss");

        force_backpressure = 1'b0;
        init_calib_complete = 1'b1;
        wait (cpu_ddr_available);
        expect_read(24'h0F0012, expected_byte(24'h0F0012), 1'b0);
        assert (command_count == commands_before_loss + 1)
            else $fatal(1, "Recovery request count mismatch");

        $display("PASS: DDR3 ROM subsystem crossed clocks, aligned bursts, cached bytes, and recovered from calibration loss");
        $finish;
    end

    initial begin
        #200000;
        $fatal(1, "Timeout in DDR3 ROM subsystem regression");
    end
endmodule
