`timescale 1ns / 1ps

module tb_gb_cartridge_rom_bridge;
    logic clk = 1'b0;
    logic rst_n = 1'b0;

    logic cpu_read = 1'b0;
    logic [23:0] cpu_addr = 24'h0;
    logic [7:0] cpu_data;
    logic cpu_ready;
    logic cpu_error;

    logic req_valid;
    logic req_ready = 1'b0;
    logic [23:0] req_addr;
    logic rsp_valid = 1'b0;
    logic [7:0] rsp_data = 8'h00;
    logic rsp_error = 1'b0;

    integer accepted_requests = 0;
    integer random_index;
    integer request_delay;
    integer response_delay;
    logic [23:0] last_accepted_addr = 24'h0;
    logic [23:0] random_addr;
    logic [7:0] random_data;
    logic [31:0] prng_state;

    always #5 clk = ~clk;

    function automatic logic [31:0] lfsr_next(input logic [31:0] value);
        lfsr_next = {value[30:0],
                     value[31] ^ value[21] ^ value[1] ^ value[0]};
    endfunction

    gb_cartridge_rom_bridge dut (
        .clk_i          (clk),
        .rst_n_i        (rst_n),
        .cpu_read_i     (cpu_read),
        .cpu_rom_addr_i (cpu_addr),
        .cpu_data_o     (cpu_data),
        .cpu_ready_o    (cpu_ready),
        .cpu_error_o    (cpu_error),
        .req_valid_o    (req_valid),
        .req_ready_i    (req_ready),
        .req_addr_o     (req_addr),
        .rsp_valid_i    (rsp_valid),
        .rsp_data_i     (rsp_data),
        .rsp_error_i    (rsp_error)
    );

    always @(posedge clk) begin
        if (rst_n && req_valid && req_ready) begin
            accepted_requests <= accepted_requests + 1;
            last_accepted_addr <= req_addr;
        end
    end

    task automatic start_read(input logic [23:0] address);
        @(negedge clk);
        cpu_addr = address;
        cpu_read = 1'b1;
    endtask

    task automatic end_read;
        @(negedge clk);
        cpu_read = 1'b0;
    endtask

    task automatic accept_request;
        wait (req_valid === 1'b1);
        @(negedge clk);
        req_ready = 1'b1;
        @(posedge clk);
        #1;
        @(negedge clk);
        req_ready = 1'b0;
    endtask

    task automatic send_response(
        input logic [7:0] data,
        input logic       error
    );
        @(negedge clk);
        rsp_data  = data;
        rsp_error = error;
        rsp_valid = 1'b1;
        @(posedge clk);
        #1;
        @(negedge clk);
        rsp_valid = 1'b0;
        rsp_error = 1'b0;
    endtask

    task automatic expect_ready(
        input logic [7:0] expected_data,
        input logic       expected_error,
        input string      test_name
    );
        wait (cpu_ready === 1'b1);
        #1;
        assert (cpu_data === expected_data)
            else $fatal(1, "%s data: expected %02h, got %02h",
                        test_name, expected_data, cpu_data);
        assert (cpu_error === expected_error)
            else $fatal(1, "%s error: expected %0b, got %0b",
                        test_name, expected_error, cpu_error);
    endtask

    initial begin
        repeat (3) @(posedge clk);
        rst_n = 1'b1;

        // A level-held CPU read must create one request even with arbitrary
        // request and response latency.
        start_read(24'h001234);
        wait (req_valid);
        repeat (3) begin
            @(posedge clk);
            assert (req_valid && !cpu_ready)
                else $fatal(1, "Held request changed before acceptance");
        end
        accept_request();
        assert (accepted_requests == 1 && last_accepted_addr == 24'h001234)
            else $fatal(1, "First request handshake mismatch");
        repeat (4) begin
            @(posedge clk);
            assert (!req_valid && !cpu_ready)
                else $fatal(1, "Bridge did not wait cleanly for response");
        end
        send_response(8'hA5, 1'b0);
        expect_ready(8'hA5, 1'b0, "delayed response");
        repeat (3) @(posedge clk);
        assert (accepted_requests == 1 && cpu_ready && cpu_data == 8'hA5)
            else $fatal(1, "Response was not held without duplicate request");

        // A changed address while read remains asserted is a new bus cycle;
        // ready must drop immediately and exactly one new request must follow.
        @(negedge clk);
        cpu_addr = 24'h001235;
        #1;
        assert (!cpu_ready)
            else $fatal(1, "Ready remained asserted for a new address");
        accept_request();
        assert (accepted_requests == 2 && last_accepted_addr == 24'h001235)
            else $fatal(1, "Back-to-back request mismatch");
        send_response(8'h5A, 1'b0);
        expect_ready(8'h5A, 1'b0, "back-to-back response");
        end_read();
        @(posedge clk);
        #1;
        assert (!cpu_ready)
            else $fatal(1, "Ready did not clear after CPU ended read");

        // Cancellation before request acceptance must not create a transfer.
        start_read(24'h00CAFE);
        wait (req_valid);
        end_read();
        #1;
        assert (!req_valid)
            else $fatal(1, "Cancelled request remained valid");
        repeat (3) @(posedge clk);
        assert (accepted_requests == 2)
            else $fatal(1, "Cancelled request was accepted");

        // Reset while a response is outstanding discards the late response.
        start_read(24'h000777);
        accept_request();
        assert (accepted_requests == 3)
            else $fatal(1, "Outstanding-reset request was not accepted");
        @(negedge clk);
        rst_n = 1'b0;
        cpu_read = 1'b0;
        repeat (2) @(posedge clk);
        rst_n = 1'b1;
        send_response(8'h77, 1'b0);
        repeat (2) @(posedge clk);
        assert (!cpu_ready)
            else $fatal(1, "Late response survived bridge reset");

        // Controller errors travel with the held response byte.
        start_read(24'hABCDEF);
        accept_request();
        send_response(8'hEE, 1'b1);
        expect_ready(8'hEE, 1'b1, "error response");
        end_read();

        // A BRAM-like target may accept and respond in the same cycle.
        start_read(24'h000042);
        wait (req_valid);
        @(negedge clk);
        req_ready = 1'b1;
        rsp_valid = 1'b1;
        rsp_data  = 8'h42;
        rsp_error = 1'b0;
        @(posedge clk);
        #1;
        req_ready = 1'b0;
        rsp_valid = 1'b0;
        expect_ready(8'h42, 1'b0, "same-cycle response");
        assert (accepted_requests == 5)
            else $fatal(1, "Expected five accepted requests, got %0d",
                        accepted_requests);
        end_read();
        @(posedge clk);

        // Exercise controller backpressure and response latency across many
        // independent reads. The fixed seed keeps failures reproducible.
        prng_state = 32'h385D_DA73;
        for (random_index = 0; random_index < 32; random_index++) begin
            prng_state    = lfsr_next(prng_state);
            random_addr   = prng_state[23:0];
            random_data   = random_addr[7:0] ^ random_addr[15:8] ^
                            random_addr[23:16] ^ 8'hA5;
            prng_state     = lfsr_next(prng_state);
            request_delay  = prng_state[2:0] % 6;
            prng_state     = lfsr_next(prng_state);
            response_delay = prng_state[3:0] % 9;

            start_read(random_addr);
            wait (req_valid);
            repeat (request_delay) begin
                @(posedge clk);
                assert (req_valid && req_addr == random_addr && !cpu_ready)
                    else $fatal(1, "Random request %0d was not held", random_index);
            end
            accept_request();
            assert (accepted_requests == 6 + random_index)
                else $fatal(1, "Random request %0d duplicated or disappeared",
                            random_index);

            repeat (response_delay) begin
                @(posedge clk);
                assert (!req_valid && !cpu_ready)
                    else $fatal(1, "Random response %0d wait-state failure",
                                random_index);
            end
            send_response(random_data, 1'b0);
            expect_ready(random_data, 1'b0, "randomized response");
            end_read();
            @(posedge clk);
        end

        assert (accepted_requests == 37)
            else $fatal(1, "Expected 37 total accepted requests, got %0d",
                        accepted_requests);
        $display("PASS: cartridge ROM bridge completed directed and 32 randomized transactions");
        $finish;
    end

    initial begin
        #10000;
        $fatal(1, "Timeout in cartridge ROM bridge regression");
    end
endmodule
