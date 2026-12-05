`timescale 1ns / 1ps

module tb_gb_uart_rom_source;
    localparam int CLK_HZ = 10_000_000;
    localparam int BAUD = 1_000_000;
    localparam int CLKS_PER_BIT = CLK_HZ / BAUD;

    logic clk = 0;
    logic rst = 1;
    logic calib = 1;
    logic uart_rx = 1;
    logic load_start;
    logic load_valid;
    logic load_ready = 1;
    logic [7:0] load_byte;
    logic load_last;
    logic done;
    logic error;
    integer starts = 0;
    integer accepted = 0;
    byte expected [0:4];

    always #50 clk = ~clk;

    gb_uart_rom_source #(.CLK_HZ(CLK_HZ), .BAUD(BAUD)) dut (
        .clk_i(clk), .rst_i(rst), .init_calib_complete_i(calib),
        .uart_rx_i(uart_rx), .load_start_o(load_start),
        .load_byte_valid_o(load_valid), .load_byte_ready_i(load_ready),
        .load_byte_o(load_byte), .load_byte_last_o(load_last),
        .source_done_o(done), .protocol_error_o(error)
    );

    task automatic send_uart_byte(input byte value);
        integer bit_index;
        begin
            uart_rx = 0;
            repeat (CLKS_PER_BIT) @(posedge clk);
            for (bit_index = 0; bit_index < 8; bit_index++) begin
                uart_rx = value[bit_index];
                repeat (CLKS_PER_BIT) @(posedge clk);
            end
            uart_rx = 1;
            repeat (CLKS_PER_BIT) @(posedge clk);
        end
    endtask

    always_ff @(posedge clk) begin
        if (load_start) starts <= starts + 1;
        if (load_valid && load_ready) begin
            $display("Accepted byte %0d = %02h at %0t", accepted, load_byte, $time);
            assert (load_byte == expected[accepted])
                else $fatal(1, "Byte %0d was %02h, expected %02h",
                            accepted, load_byte, expected[accepted]);
            assert (load_last == (accepted == 4))
                else $fatal(1, "Incorrect last flag on byte %0d", accepted);
            accepted <= accepted + 1;
        end
    end

    initial begin
        expected[0] = 8'h10; expected[1] = 8'h20; expected[2] = 8'h30;
        expected[3] = 8'h40; expected[4] = 8'h50;
        repeat (5) @(posedge clk);
        rst = 0;
        repeat (5) @(posedge clk);
        send_uart_byte("G"); send_uart_byte("B");
        send_uart_byte("R"); send_uart_byte("M");
        send_uart_byte(8'd5); send_uart_byte(8'd0);
        send_uart_byte(8'd0); send_uart_byte(8'd0);
        repeat (20) @(posedge clk);
        send_uart_byte(expected[0]); send_uart_byte(expected[1]);
        wait (accepted == 2);
        @(negedge clk);
        load_ready = 0;
        send_uart_byte(expected[2]);
        repeat (30) @(posedge clk);
        @(negedge clk);
        load_ready = 1;
        wait (accepted == 3);
        send_uart_byte(expected[3]); send_uart_byte(expected[4]);
        repeat (30) @(posedge clk);
        assert (done && !error) else $fatal(1, "Source did not finish cleanly");
        assert (starts == 1) else $fatal(1, "Expected one start, got %0d", starts);
        assert (accepted == 5) else $fatal(1, "Expected five bytes, got %0d", accepted);
        $display("PASS: UART ROM source framed and streamed all bytes");
        $finish;
    end

    initial begin
        repeat (2000) @(posedge clk);
        $fatal(1, "Timeout: accepted=%0d state=%0d error=%0b buffer=%0b rxstate=%0d",
               accepted, dut.source_state, error, dut.byte_buffer_valid,
               dut.rx_state);
    end
endmodule
