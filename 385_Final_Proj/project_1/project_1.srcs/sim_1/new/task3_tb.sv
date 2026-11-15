`timescale 1ns / 1ps

module Memory_Wrapper_tb();

    // Inputs to DUT
    logic clk_i;
    logic [15:0] addr_o;
    logic [7:0]  data_i;
    logic rd_o;
    logic wr_o;

    // Outputs from DUT
    logic [7:0]  data_o;

    // Instantiate the Device Under Test (DUT)
    Memory_Wrapper uut (
        .clk_i(clk_i),
        .addr_o(addr_o),
        .data_i(data_i),
        .data_o(data_o),
        .rd_o(rd_o),
        .wr_o(wr_o)
    );

    // Generate free-running master clock (10ns period -> 100 MHz)
    initial begin
        clk_i = 1'b0;
        forever #5 clk_i = ~clk_i;
    end

    // Test stimulus sequence with propagation delays
    initial begin
        // Initialize signals
        addr_o = 16'h0000;
        data_i = 8'h00;
        rd_o   = 1'b0;
        wr_o   = 1'b0;
        @(posedge clk_i);
        @(posedge clk_i);

        // --- TEST 1: WRAM Write & Read (`0xC000`) ---
        $display("Testing WRAM...");
        #1;
        addr_o = 16'hC000;
        data_i = 8'h42;
        wr_o   = 1'b1;
        @(posedge clk_i);
        
        #1;
        wr_o   = 1'b0; // End write cycle
        @(posedge clk_i);

        #1;
        addr_o = 16'hC000;
        rd_o   = 1'b1;
        @(posedge clk_i); // 1-cycle BRAM read latency
        @(posedge clk_i);
        $display("WRAM Read Data: 0x%h (Expected: 0x42)", data_o);
        rd_o   = 1'b0;

        // --- TEST 2: HRAM Write & Read (`0xFF80`) ---
        $display("Testing HRAM...");
        #1;
        addr_o = 16'hFF80;
        data_i = 8'hA5;
        wr_o   = 1'b1;
        @(posedge clk_i);
        
        #1;
        wr_o   = 1'b0;
        @(posedge clk_i);

        #1;
        addr_o = 16'hFF80;
        rd_o   = 1'b1;
        @(posedge clk_i);
        $display("HRAM Read Data: 0x%h (Expected: 0xA5)", data_o);
        rd_o   = 1'b0;

        // --- TEST 3: IE Register Write & Read (`0xFFFF`) ---
        $display("Testing IE Register...");
        #1;
        addr_o = 16'hFFFF;
        data_i = 8'h0F;
        wr_o   = 1'b1;
        @(posedge clk_i);
        
        #1;
        wr_o   = 1'b0;
        @(posedge clk_i);

        #1;
        addr_o = 16'hFFFF;
        rd_o   = 1'b1;
        @(posedge clk_i);
        $display("IE Read Data: 0x%h (Expected: 0x0F)", data_o);
        rd_o   = 1'b0;

        #20;
        $display("Simulation complete!");
        $finish;
    end

endmodule