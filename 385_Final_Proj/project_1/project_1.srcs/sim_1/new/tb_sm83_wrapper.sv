`timescale 1ns / 1ps

module tb_sm83_wrapper;

    // Testbench Signals
    logic        clk_i;
    logic        rst_n_i;
    logic [15:0] addr_o;
    logic [7:0]  data_i;
    logic [7:0]  data_o;
    logic        rd_o;
    logic        wr_o;
    logic        mreq_o;
    logic        iorq_o;
    logic        m1_o;
    logic        halt_o;
    logic        stop_o;

    // Instantiate Partner A's SM83 Wrapper
    sm83_wrapper uut (
        .clk_i    (clk_i),
        .rst_n_i  (rst_n_i),
        .clken_i  (1'b1),
        .wait_n_i (1'b1),
        .int_n_i  (1'b1),
        .addr_o   (addr_o),
        .data_i   (data_i),
        .data_o   (data_o),
        .rd_o     (rd_o),
        .wr_o     (wr_o),
        .mreq_o   (mreq_o),
        .iorq_o   (iorq_o),
        .m1_o     (m1_o),
        .halt_o   (halt_o),
        .stop_o   (stop_o)
    );

    // Clock Generation (100 MHz system clock -> 10ns period)
    always #5 clk_i = ~clk_i;

    // Simple Dummy Memory Model (Returns NOP 0x00 for any address read)
    // In a real game boy, 0x00 is a NOP instruction.
    always_comb begin
        data_i = 8'h00; // Default NOP
        // You can inject test opcodes here based on addr_o if desired!
    end

    // Reset and Simulation Sequence
    initial begin
        // Initialize signals
        clk_i = 0;
        rst_n_i = 0;
        
        // Hold reset for 50ns
        #50;
        rst_n_i = 1;
        
        // Let simulation run for 500ns to watch instruction fetches
        #500;
        $finish;
    end

endmodule
