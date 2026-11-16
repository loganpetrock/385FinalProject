`timescale 1ns / 1ps

module tb_latency_controller;

    // Testbench signals
    logic        clk_i;
    logic [15:0] addr_o;
    logic        rst_n;
    logic        DDR3_check;
    logic        wait_n;

    // Instantiate the Device Under Test (DUT)
    Latency_Controller dut (
        .clk_i(clk_i),
        .addr_o(addr_o),
        .rst_n(rst_n),
        .DDR3_check(DDR3_check),
        .wait_n(wait_n)
    );

    // Generate 100MHz Clock (10ns period)
    always #5 clk_i = ~clk_i;

    initial begin
        // Initialize signals
        clk_i      = 1'b0;
        rst_n      = 1'b0;
        addr_o     = 16'h0000;
        DDR3_check = 1'b0;

        // Test 1: Hold Reset active
        #20;
        $display("[%0t ns] Test 1: Asserting Reset (rst_n = 0). wait_n should be 1.", $time);
        
        // Test 2: Release Reset
        #20;
        rst_n = 1'b1;
        $display("[%0t ns] Test 2: Released Reset. wait_n is %b", $time, wait_n);

        // Test 3: Access an Internal Address (e.g., WRAM 0xC000) with DDR3_check low
        // Should NOT trigger a stall because it's outside 0x0000-0x7FFF
        #20;
        addr_o = 16'hC000;
        $display("[%0t ns] Test 3: Accessing internal WRAM (0xC000). wait_n should remain 1. Got: %b", $time, wait_n);

        // Test 4: Access a DDR3 Address (e.g., 0x1000) with DDR3_check LOW
        // Should trigger a stall (wait_n goes to 0)
        #20;
        addr_o = 16'h1000;
        DDR3_check = 1'b0;
        $display("[%0t ns] Test 4: Accessing DDR3 space (0x1000), unready. wait_n should drop to 0. Got: %b", $time, wait_n);

        // Test 5: External memory becomes ready (DDR3_check goes HIGH)
        // Should release the stall (wait_n goes back to 1)
        #20;
        DDR3_check = 1'b1;
        $display("[%0t ns] Test 5: DDR3 ready asserted. wait_n should return to 1. Got: %b", $time, wait_n);

        // Test 6: Return address to safe region / finish
        #20;
        addr_o = 16'hFF80; // HRAM
        DDR3_check = 1'b0;
        
        #40;
        $display("[%0t ns] Simulation finished.", $time);
        $finish;
    end

endmodule
