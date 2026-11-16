`timescale 1ns / 1ps

// 1280x720 progressive timing generator.
// A 74.25 MHz pixel clock produces the standard 720p60 timing rate.
module video_timing_720p (
    input  logic        pixel_clk_i,
    input  logic        reset_i,
    output logic [10:0] pixel_x_o,
    output logic [9:0]  pixel_y_o,
    output logic        hsync_o,
    output logic        vsync_o,
    output logic        active_video_o,
    output logic        frame_start_o
);

    localparam int H_ACTIVE = 1280;
    localparam int H_FRONT  = 110;
    localparam int H_SYNC   = 40;
    localparam int H_BACK   = 220;
    localparam int H_TOTAL  = H_ACTIVE + H_FRONT + H_SYNC + H_BACK;

    localparam int V_ACTIVE = 720;
    localparam int V_FRONT  = 5;
    localparam int V_SYNC   = 5;
    localparam int V_BACK   = 20;
    localparam int V_TOTAL  = V_ACTIVE + V_FRONT + V_SYNC + V_BACK;

    logic [10:0] h_count;
    logic [9:0]  v_count;

    always_ff @(posedge pixel_clk_i) begin
        if (reset_i) begin
            h_count <= '0;
            v_count <= '0;
        end else if (h_count == H_TOTAL - 1) begin
            h_count <= '0;
            if (v_count == V_TOTAL - 1)
                v_count <= '0;
            else
                v_count <= v_count + 1'b1;
        end else begin
            h_count <= h_count + 1'b1;
        end
    end

    always_comb begin
        pixel_x_o = h_count;
        pixel_y_o = v_count;

        active_video_o = (h_count < H_ACTIVE) && (v_count < V_ACTIVE);

        // CTA-861 720p uses positive horizontal and vertical sync polarity.
        hsync_o = (h_count >= H_ACTIVE + H_FRONT) &&
                  (h_count <  H_ACTIVE + H_FRONT + H_SYNC);
        vsync_o = (v_count >= V_ACTIVE + V_FRONT) &&
                  (v_count <  V_ACTIVE + V_FRONT + V_SYNC);

        frame_start_o = (h_count == 0) && (v_count == 0);
    end

endmodule
