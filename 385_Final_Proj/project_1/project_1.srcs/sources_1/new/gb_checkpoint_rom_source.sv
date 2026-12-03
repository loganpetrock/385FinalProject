`timescale 1ns / 1ps

// Synthesizable byte-stream source for the 160-byte interactive checkpoint
// ROM. This is the first concrete producer for gb_mig_rom_loader; the same
// ready/valid interface remains available for a future SD-card source.
module gb_checkpoint_rom_source (
    input  logic       ui_clk_i,
    input  logic       ui_rst_i,
    input  logic       init_calib_complete_i,
    output logic       load_start_o,
    output logic       load_byte_valid_o,
    input  logic       load_byte_ready_i,
    output logic [7:0] load_byte_o,
    output logic       load_byte_last_o,
    output logic       source_done_o
);
    localparam int ROM_BYTES = 160;

    typedef enum logic [1:0] {
        WAIT_CALIBRATION,
        START_LOAD,
        STREAM_BYTES,
        SOURCE_DONE
    } source_state_t;

    source_state_t state;
    logic [7:0] byte_index;
    logic [7:0] rom [0:ROM_BYTES-1];

    // Keep the hardware image explicit and version-controlled. The focused
    // regression compares all 160 entries against test_program.coe.
    initial begin
        rom[  0]=8'h21; rom[  1]=8'h10; rom[  2]=8'h80; rom[  3]=8'h06;
        rom[  4]=8'h08; rom[  5]=8'h3E; rom[  6]=8'hFF; rom[  7]=8'h22;
        rom[  8]=8'hAF; rom[  9]=8'h22; rom[ 10]=8'h05; rom[ 11]=8'h20;
        rom[ 12]=8'hF8; rom[ 13]=8'h21; rom[ 14]=8'h00; rom[ 15]=8'h98;
        rom[ 16]=8'h06; rom[ 17]=8'h12; rom[ 18]=8'hAF; rom[ 19]=8'h0E;
        rom[ 20]=8'h20; rom[ 21]=8'h22; rom[ 22]=8'h0D; rom[ 23]=8'h20;
        rom[ 24]=8'hFC; rom[ 25]=8'h05; rom[ 26]=8'h20; rom[ 27]=8'hF7;
        rom[ 28]=8'h11; rom[ 29]=8'h2A; rom[ 30]=8'h99; rom[ 31]=8'h3E;
        rom[ 32]=8'h01; rom[ 33]=8'h12; rom[ 34]=8'h3E; rom[ 35]=8'h20;
        rom[ 36]=8'hEA; rom[ 37]=8'h00; rom[ 38]=8'hFF; rom[ 39]=8'hFA;
        rom[ 40]=8'h00; rom[ 41]=8'hFF; rom[ 42]=8'hCB; rom[ 43]=8'h47;
        rom[ 44]=8'h28; rom[ 45]=8'h27; rom[ 46]=8'hCB; rom[ 47]=8'h4F;
        rom[ 48]=8'h28; rom[ 49]=8'h29; rom[ 50]=8'hCB; rom[ 51]=8'h57;
        rom[ 52]=8'h28; rom[ 53]=8'h2B; rom[ 54]=8'hCB; rom[ 55]=8'h5F;
        rom[ 56]=8'h28; rom[ 57]=8'h2D; rom[ 58]=8'h3E; rom[ 59]=8'h10;
        rom[ 60]=8'hEA; rom[ 61]=8'h00; rom[ 62]=8'hFF; rom[ 63]=8'hFA;
        rom[ 64]=8'h00; rom[ 65]=8'hFF; rom[ 66]=8'hCB; rom[ 67]=8'h47;
        rom[ 68]=8'h28; rom[ 69]=8'h27; rom[ 70]=8'hCB; rom[ 71]=8'h4F;
        rom[ 72]=8'h28; rom[ 73]=8'h29; rom[ 74]=8'hCB; rom[ 75]=8'h57;
        rom[ 76]=8'h28; rom[ 77]=8'h2B; rom[ 78]=8'hCB; rom[ 79]=8'h5F;
        rom[ 80]=8'h28; rom[ 81]=8'h2D; rom[ 82]=8'hC3; rom[ 83]=8'h22;
        rom[ 84]=8'h00; rom[ 85]=8'h01; rom[ 86]=8'h2B; rom[ 87]=8'h99;
        rom[ 88]=8'hC3; rom[ 89]=8'h85; rom[ 90]=8'h00; rom[ 91]=8'h01;
        rom[ 92]=8'h29; rom[ 93]=8'h99; rom[ 94]=8'hC3; rom[ 95]=8'h85;
        rom[ 96]=8'h00; rom[ 97]=8'h01; rom[ 98]=8'h0A; rom[ 99]=8'h99;
        rom[100]=8'hC3; rom[101]=8'h85; rom[102]=8'h00; rom[103]=8'h01;
        rom[104]=8'h4A; rom[105]=8'h99; rom[106]=8'hC3; rom[107]=8'h85;
        rom[108]=8'h00; rom[109]=8'h01; rom[110]=8'h21; rom[111]=8'h98;
        rom[112]=8'hC3; rom[113]=8'h85; rom[114]=8'h00; rom[115]=8'h01;
        rom[116]=8'h32; rom[117]=8'h98; rom[118]=8'hC3; rom[119]=8'h85;
        rom[120]=8'h00; rom[121]=8'h01; rom[122]=8'h01; rom[123]=8'h9A;
        rom[124]=8'hC3; rom[125]=8'h85; rom[126]=8'h00; rom[127]=8'h01;
        rom[128]=8'h12; rom[129]=8'h9A; rom[130]=8'hC3; rom[131]=8'h85;
        rom[132]=8'h00; rom[133]=8'hAF; rom[134]=8'h12; rom[135]=8'h50;
        rom[136]=8'h59; rom[137]=8'h3E; rom[138]=8'h01; rom[139]=8'h12;
        rom[140]=8'hC3; rom[141]=8'h8F; rom[142]=8'h00; rom[143]=8'h3E;
        rom[144]=8'h20; rom[145]=8'hEA; rom[146]=8'h00; rom[147]=8'hFF;
        rom[148]=8'hFA; rom[149]=8'h00; rom[150]=8'hFF; rom[151]=8'hE6;
        rom[152]=8'h0F; rom[153]=8'hFE; rom[154]=8'h0F; rom[155]=8'h20;
        rom[156]=8'hF2; rom[157]=8'hC3; rom[158]=8'h22; rom[159]=8'h00;
    end

    always_comb begin
        load_start_o      = (state == START_LOAD);
        load_byte_valid_o = (state == STREAM_BYTES);
        load_byte_o       = rom[byte_index];
        load_byte_last_o  = (state == STREAM_BYTES) &&
                            (byte_index == ROM_BYTES-1);
        source_done_o     = (state == SOURCE_DONE);
    end

    always_ff @(posedge ui_clk_i) begin
        if (ui_rst_i || !init_calib_complete_i) begin
            state      <= WAIT_CALIBRATION;
            byte_index <= '0;
        end else begin
            case (state)
                WAIT_CALIBRATION: begin
                    state      <= START_LOAD;
                    byte_index <= '0;
                end

                START_LOAD: begin
                    state <= STREAM_BYTES;
                end

                STREAM_BYTES: begin
                    if (load_byte_valid_o && load_byte_ready_i) begin
                        if (load_byte_last_o)
                            state <= SOURCE_DONE;
                        else
                            byte_index <= byte_index + 1'b1;
                    end
                end

                SOURCE_DONE: begin
                    state <= SOURCE_DONE;
                end

                default: begin
                    state      <= WAIT_CALIBRATION;
                    byte_index <= '0;
                end
            endcase
        end
    end
endmodule
