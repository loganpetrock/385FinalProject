`timescale 1ns / 1ps

module tb_latency_controller;

    logic [15:0] addr_i;
    logic        rst_n_i;
    logic        mreq_i;
    logic        rd_i;
    logic        ddr_ready_i;
    logic        wait_n_o;

    int tests_run = 0;

    Latency_Controller dut (
        .addr_i      (addr_i),
        .rst_n_i     (rst_n_i),
        .mreq_i      (mreq_i),
        .rd_i        (rd_i),
        .ddr_ready_i (ddr_ready_i),
        .wait_n_o    (wait_n_o)
    );

    task automatic check_wait(
        input logic [15:0] test_addr,
        input logic        test_rst_n,
        input logic        test_mreq,
        input logic        test_rd,
        input logic        test_ready,
        input logic        expected_wait_n,
        input int          test_id
    );
        begin
            addr_i      = test_addr;
            rst_n_i     = test_rst_n;
            mreq_i      = test_mreq;
            rd_i        = test_rd;
            ddr_ready_i = test_ready;
            #1;

            tests_run++;
            assert (wait_n_o === expected_wait_n)
                else $fatal(1,
                    "FAIL test %0d: addr=%h rst_n=%b mreq=%b rd=%b ready=%b wait_n=%b expected=%b",
                    test_id, addr_i, rst_n_i, mreq_i, rd_i,
                    ddr_ready_i, wait_n_o, expected_wait_n);
        end
    endtask

    initial begin
        addr_i      = '0;
        rst_n_i     = 1'b0;
        mreq_i      = 1'b0;
        rd_i        = 1'b0;
        ddr_ready_i = 1'b0;

        check_wait(16'h0000, 1'b0, 1'b1, 1'b1, 1'b0, 1'b1, 1);
        check_wait(16'h0000, 1'b1, 1'b1, 1'b1, 1'b0, 1'b0, 2);
        check_wait(16'h7FFF, 1'b1, 1'b1, 1'b1, 1'b0, 1'b0, 3);
        check_wait(16'h4000, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 4);
        check_wait(16'h8000, 1'b1, 1'b1, 1'b1, 1'b0, 1'b1, 5);
        check_wait(16'hC000, 1'b1, 1'b1, 1'b1, 1'b0, 1'b1, 6);
        check_wait(16'h1000, 1'b1, 1'b0, 1'b1, 1'b0, 1'b1, 7);
        check_wait(16'h1000, 1'b1, 1'b1, 1'b0, 1'b0, 1'b1, 8);

        // Prove that ready changes affect WAIT_n immediately rather than one
        // clock later; this is the behavior required at the T80 sampling edge.
        addr_i      = 16'h1234;
        rst_n_i     = 1'b1;
        mreq_i      = 1'b1;
        rd_i        = 1'b1;
        ddr_ready_i = 1'b0;
        #1;
        assert (wait_n_o === 1'b0)
            else $fatal(1, "FAIL: active unready read did not assert WAIT_n");
        ddr_ready_i = 1'b1;
        #1;
        tests_run++;
        assert (wait_n_o === 1'b1)
            else $fatal(1, "FAIL: ready did not release WAIT_n combinationally");

        $display("PASS: Latency_Controller passed %0d checks", tests_run);
        $finish;
    end

endmodule
