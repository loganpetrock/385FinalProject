`timescale 1ns / 1ps

module tb_sm83_cart_wait;
    logic clk = 0;
    always #5 clk = !clk;
    logic rst_n = 0;
    logic [15:0] addr;
    logic [7:0] data_in, data_out;
    logic rd, wr, mreq, halt, wait_n;

    // Carry into H, then wrap back into the previous page using ADD HL,BC.
    // ADD HL is at $001F. The following INC HL crosses a cartridge cache
    // line while the previous opcode's internal NoRead is still asserted.
    localparam logic [7:0] ROM[0:35] = '{
        8'h21, 8'hF6, 8'hD0,         // LD HL,D0F6
        8'h7D, 8'hC6, 8'h10, 8'h6F,  // L += 16
        8'h7C, 8'hCE, 8'h00, 8'h67,  // H += carry
        8'h36, 8'h42,               // LD (HL),42
        8'h01, 8'hF0, 8'hFF,        // LD BC,FFF0
        8'h00, 8'h00, 8'h00, 8'h00, 8'h00,
        8'h00, 8'h00, 8'h00, 8'h00, 8'h00,
        8'h00, 8'h00, 8'h00, 8'h00, 8'h00,
        8'h09,                     // ADD HL,BC
        8'h23, 8'h36, 8'h43,        // INC HL; LD (HL),43
        8'h76                      // HALT
    };

    logic [15:0] pending_addr;
    logic read_seen;
    int unsigned cycles_left;
    wire rom_read = rd && mreq && addr < 16'h8000;
    always_ff @(posedge clk) begin
        if (!rst_n) begin
            read_seen <= 0;
            pending_addr <= 0;
            cycles_left <= 0;
        end else if (!rom_read) begin
            read_seen <= 0;
        end else if (!read_seen || addr != pending_addr) begin
            read_seen <= 1;
            pending_addr <= addr;
            cycles_left <= (addr[3:0] == 0) ? 3 : 1;
        end else if (cycles_left != 0) begin
            cycles_left <= cycles_left - 1;
        end
    end
    assign wait_n = !rom_read || (read_seen && addr == pending_addr && cycles_left == 0);
    assign data_in = addr <= 16'd35 && wait_n ? ROM[addr] : 8'h00;

    sm83_wrapper cpu (
        .clk_i(clk), .rst_n_i(rst_n), .clken_i(1'b1), .wait_n_i(wait_n),
        .int_n_i(1'b1), .addr_o(addr), .data_i(data_in), .data_o(data_out),
        .rd_o(rd), .wr_o(wr), .mreq_o(mreq), .iorq_o(), .m1_o(),
        .halt_o(halt), .stop_o()
    );

    int writes = 0;
    always @(negedge clk) if (rst_n && wr && mreq) begin
        case (writes)
            0: if ({addr, data_out} !== 24'hD10642) $fatal(1, "First write %h=%h", addr, data_out);
            1: if ({addr, data_out} !== 24'hD0F743) $fatal(1, "Second write %h=%h", addr, data_out);
            default: $fatal(1, "Unexpected write %h=%h", addr, data_out);
        endcase
        writes++;
    end
    initial begin
        repeat (5) @(negedge clk);
        rst_n = 1;
        repeat (400) @(negedge clk);
        if (!halt || writes != 2)
            $fatal(1, "CPU did not finish cartridge reads: HALT=%b writes=%0d", halt, writes);
        $display("PASS: opcode fetch after ADD HL honors cartridge wait states");
        $finish;
    end
endmodule
