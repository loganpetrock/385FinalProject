`timescale 1ns / 1ps

module tb_gb_ddr3_rom_image_controller;
    logic cpu_clk = 1'b0;
    logic ui_clk = 1'b0;
    always #5 cpu_clk = ~cpu_clk;
    always #3 ui_clk = ~ui_clk;

    logic cpu_rst_n = 1'b0;
    logic ui_rst = 1'b1;
    logic calib = 1'b0;
    logic cpu_read = 1'b0;
    logic [23:0] cpu_addr = '0;
    logic [7:0] cpu_data;
    logic cpu_ready;
    logic cpu_error;
    logic cpu_available;

    logic load_start = 1'b0;
    logic load_valid = 1'b0;
    logic load_ready;
    logic [7:0] load_data = '0;
    logic load_last = 1'b0;
    logic load_busy;
    logic load_done;
    logic load_error;

    logic [26:0] app_addr;
    logic [2:0] app_cmd;
    logic app_en;
    logic app_rdy = 1'b0;
    logic [63:0] app_wdf_data;
    logic app_wdf_end;
    logic [7:0] app_wdf_mask;
    logic app_wdf_wren;
    logic app_wdf_rdy = 1'b0;
    logic [63:0] app_rd_data = '0;
    logic app_rd_valid = 1'b0;
    logic app_rd_end = 1'b0;

    logic [7:0] memory [0:255];
    logic [26:0] write_addr;
    logic [63:0] first_write_data;
    logic [7:0] first_write_mask;
    logic first_write_seen;
    logic [26:0] read_addr;
    logic read_pending;
    logic read_second_beat;
    logic [2:0] read_delay;
    logic [7:0] lfsr = 8'hA7;
    integer write_commands;
    integer read_commands;
    integer model_i;
    integer i;
    integer timeout;

    gb_ddr3_rom_image_controller dut (
        .cpu_clk_i(cpu_clk),
        .cpu_rst_n_i(cpu_rst_n),
        .cpu_read_i(cpu_read),
        .cpu_rom_addr_i(cpu_addr),
        .cpu_data_o(cpu_data),
        .cpu_ready_o(cpu_ready),
        .cpu_error_o(cpu_error),
        .cpu_ddr_available_o(cpu_available),
        .ui_clk_i(ui_clk),
        .ui_clk_sync_rst_i(ui_rst),
        .init_calib_complete_i(calib),
        .load_start_i(load_start),
        .load_byte_valid_i(load_valid),
        .load_byte_ready_o(load_ready),
        .load_byte_i(load_data),
        .load_byte_last_i(load_last),
        .load_busy_o(load_busy),
        .load_done_o(load_done),
        .load_error_o(load_error),
        .app_addr_o(app_addr),
        .app_cmd_o(app_cmd),
        .app_en_o(app_en),
        .app_rdy_i(app_rdy),
        .app_wdf_data_o(app_wdf_data),
        .app_wdf_end_o(app_wdf_end),
        .app_wdf_mask_o(app_wdf_mask),
        .app_wdf_wren_o(app_wdf_wren),
        .app_wdf_rdy_i(app_wdf_rdy),
        .app_rd_data_i(app_rd_data),
        .app_rd_data_valid_i(app_rd_valid),
        .app_rd_data_end_i(app_rd_end)
    );

    function automatic logic [7:0] image_byte(input integer index);
        image_byte = 8'h31 + (index * 8'h0D);
    endfunction

    task automatic send_image_byte(input integer index, input logic is_last);
        begin
            @(negedge ui_clk);
            load_data  = image_byte(index);
            load_last  = is_last;
            load_valid = 1'b1;
            do @(posedge ui_clk); while (!load_ready);
            @(negedge ui_clk);
            load_valid = 1'b0;
            load_last  = 1'b0;
        end
    endtask

    task automatic check_cpu_byte(input integer index);
        begin
            @(negedge cpu_clk);
            cpu_addr = index[23:0];
            cpu_read = 1'b1;
            timeout = 0;
            while (!cpu_ready && timeout < 200) begin
                @(posedge cpu_clk);
                timeout = timeout + 1;
            end
            if (!cpu_ready)
                $fatal(1, "CPU read %0d timed out", index);
            if (cpu_error)
                $fatal(1, "CPU read %0d returned an error", index);
            if (cpu_data !== image_byte(index))
                $fatal(1, "CPU read %0d expected %02h got %02h",
                       index, image_byte(index), cpu_data);
            @(negedge cpu_clk);
            cpu_read = 1'b0;
            @(posedge cpu_clk);
        end
    endtask

    // Behavioral native-UI memory with changing ready signals and delayed
    // two-beat reads.
    always_ff @(posedge ui_clk) begin
        if (ui_rst) begin
            lfsr             <= 8'hA7;
            app_rdy          <= 1'b0;
            app_wdf_rdy      <= 1'b0;
            app_rd_data      <= '0;
            app_rd_valid     <= 1'b0;
            app_rd_end       <= 1'b0;
            write_addr       <= '0;
            first_write_data <= '0;
            first_write_mask <= '0;
            first_write_seen <= 1'b0;
            read_addr        <= '0;
            read_pending     <= 1'b0;
            read_second_beat <= 1'b0;
            read_delay       <= '0;
            write_commands   <= 0;
            read_commands    <= 0;
        end else begin
            lfsr <= {lfsr[6:0], lfsr[7] ^ lfsr[5] ^ lfsr[4] ^ lfsr[3]};
            app_rdy     <= lfsr[0] | lfsr[2];
            app_wdf_rdy <= lfsr[1] | lfsr[4];
            app_rd_valid <= 1'b0;
            app_rd_end   <= 1'b0;

            if (app_en && app_rdy) begin
                if (app_cmd == 3'b000) begin
                    write_addr <= app_addr;
                    write_commands <= write_commands + 1;
                end else if (app_cmd == 3'b001) begin
                    read_addr <= app_addr;
                    read_pending <= 1'b1;
                    read_second_beat <= 1'b0;
                    read_delay <= {1'b0, lfsr[6:5]} + 1'b1;
                    read_commands <= read_commands + 1;
                end else begin
                    $fatal(1, "Unexpected MIG command %b", app_cmd);
                end
            end

            if (app_wdf_wren && app_wdf_rdy) begin
                if (!app_wdf_end) begin
                    first_write_data <= app_wdf_data;
                    first_write_mask <= app_wdf_mask;
                    first_write_seen <= 1'b1;
                end else begin
                    if (!first_write_seen)
                        $fatal(1, "Second write beat arrived before first beat");
                    for (model_i = 0; model_i < 8; model_i = model_i + 1) begin
                        if (!first_write_mask[model_i])
                            memory[(write_addr << 1) + model_i] <=
                                first_write_data[model_i * 8 +: 8];
                        if (!app_wdf_mask[model_i])
                            memory[(write_addr << 1) + model_i + 8] <=
                                app_wdf_data[model_i * 8 +: 8];
                    end
                    first_write_seen <= 1'b0;
                end
            end

            if (read_pending) begin
                if (read_delay != 0) begin
                    read_delay <= read_delay - 1'b1;
                end else if (!read_second_beat) begin
                    for (model_i = 0; model_i < 8; model_i = model_i + 1)
                        app_rd_data[model_i * 8 +: 8] <=
                            memory[(read_addr << 1) + model_i];
                    app_rd_valid <= 1'b1;
                    app_rd_end <= 1'b0;
                    read_second_beat <= 1'b1;
                end else begin
                    for (model_i = 0; model_i < 8; model_i = model_i + 1)
                        app_rd_data[model_i * 8 +: 8] <=
                            memory[(read_addr << 1) + model_i + 8];
                    app_rd_valid <= 1'b1;
                    app_rd_end <= 1'b1;
                    read_pending <= 1'b0;
                end
            end
        end
    end

    initial begin
        for (i = 0; i < 256; i = i + 1)
            memory[i] = 8'hAA;
        repeat (4) @(posedge cpu_clk);
        cpu_rst_n = 1'b1;
        repeat (3) @(posedge ui_clk);
        ui_rst = 1'b0;
        calib = 1'b1;

        repeat (5) @(posedge cpu_clk);
        if (cpu_available || cpu_ready)
            $fatal(1, "CPU path became available before ROM loading");

        @(negedge ui_clk);
        load_start = 1'b1;
        @(negedge ui_clk);
        load_start = 1'b0;

        for (i = 0; i < 35; i = i + 1)
            send_image_byte(i, i == 34);

        timeout = 0;
        while (!load_done && timeout < 500) begin
            @(posedge ui_clk);
            timeout = timeout + 1;
        end
        if (!load_done || load_error)
            $fatal(1, "ROM loader did not complete successfully");
        if (write_commands != 3)
            $fatal(1, "Expected 3 DDR write commands, got %0d", write_commands);

        repeat (5) @(posedge cpu_clk);
        if (!cpu_available)
            $fatal(1, "CPU path did not become available after loading");

        for (i = 0; i < 35; i = i + 1) begin
            if (memory[i] !== image_byte(i))
                $fatal(1, "DDR byte %0d expected %02h got %02h",
                       i, image_byte(i), memory[i]);
        end
        for (i = 35; i < 48; i = i + 1) begin
            if (memory[i] !== 8'hAA)
                $fatal(1, "Partial-burst mask overwrote byte %0d", i);
        end

        for (i = 0; i < 35; i = i + 1)
            check_cpu_byte(i);
        if (read_commands != 3)
            $fatal(1, "Expected 3 cached DDR reads, got %0d", read_commands);

        $display("PASS: streamed 35-byte ROM into three masked DDR bursts and read it through the cached CPU path");
        $finish;
    end
endmodule
