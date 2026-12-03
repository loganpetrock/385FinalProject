`timescale 1ns / 1ps

// One-entry, one-outstanding-transaction clock-domain crossing mailbox.
//
// Requests travel from s_clk_i to m_clk_i; responses travel in the opposite
// direction. Payload buses are held stable while a toggle crosses through
// three synchronizer stages. The payload itself has two settling stages, so
// it is stable for at least one destination clock before the toggle is used.
//
// Both resets must be asserted together when abandoning an in-flight
// transaction. gb_ddr3_rom_subsystem does this when MIG calibration is lost.
module gb_async_req_rsp_bridge #(
    parameter integer ADDR_WIDTH = 24,
    parameter integer DATA_WIDTH = 8
) (
    input  logic                  s_clk_i,
    input  logic                  s_rst_n_i,
    input  logic                  s_req_valid_i,
    output logic                  s_req_ready_o,
    input  logic [ADDR_WIDTH-1:0] s_req_addr_i,
    output logic                  s_rsp_valid_o,
    input  logic                  s_rsp_ready_i,
    output logic [DATA_WIDTH-1:0] s_rsp_data_o,
    output logic                  s_rsp_error_o,

    input  logic                  m_clk_i,
    input  logic                  m_rst_n_i,
    output logic                  m_req_valid_o,
    input  logic                  m_req_ready_i,
    output logic [ADDR_WIDTH-1:0] m_req_addr_o,
    input  logic                  m_rsp_valid_i,
    output logic                  m_rsp_ready_o,
    input  logic [DATA_WIDTH-1:0] m_rsp_data_i,
    input  logic                  m_rsp_error_i
);
    logic [ADDR_WIDTH-1:0] s_req_payload;
    logic                  s_req_toggle;
    logic                  m_req_ack_toggle;

    (* ASYNC_REG = "TRUE" *) logic [2:0] m_req_toggle_sync;
    (* ASYNC_REG = "TRUE" *) logic [1:0] m_req_payload_sync [ADDR_WIDTH-1:0];
    (* ASYNC_REG = "TRUE" *) logic [1:0] s_req_ack_sync;

    logic [DATA_WIDTH-1:0] m_rsp_payload;
    logic                  m_rsp_payload_error;
    logic                  m_rsp_toggle;
    logic                  s_rsp_ack_toggle;

    (* ASYNC_REG = "TRUE" *) logic [2:0] s_rsp_toggle_sync;
    (* ASYNC_REG = "TRUE" *) logic [1:0] s_rsp_payload_sync [DATA_WIDTH-1:0];
    (* ASYNC_REG = "TRUE" *) logic [1:0] s_rsp_error_sync;
    (* ASYNC_REG = "TRUE" *) logic [1:0] m_rsp_ack_sync;

    integer req_bit_index;
    integer rsp_bit_index;

    assign s_req_ready_o = s_rst_n_i &&
                           (s_req_toggle == s_req_ack_sync[1]);
    assign m_rsp_ready_o = m_rst_n_i &&
                           (m_rsp_toggle == m_rsp_ack_sync[1]);

    always_ff @(posedge s_clk_i or negedge s_rst_n_i) begin
        if (!s_rst_n_i) begin
            s_req_payload <= '0;
            s_req_toggle  <= 1'b0;
        end else if (s_req_valid_i && s_req_ready_o) begin
            s_req_payload <= s_req_addr_i;
            s_req_toggle  <= ~s_req_toggle;
        end
    end

    always_ff @(posedge m_clk_i or negedge m_rst_n_i) begin
        if (!m_rst_n_i) begin
            m_req_toggle_sync <= '0;
            m_req_valid_o     <= 1'b0;
            m_req_addr_o      <= '0;
            m_req_ack_toggle  <= 1'b0;
            for (req_bit_index = 0; req_bit_index < ADDR_WIDTH;
                 req_bit_index = req_bit_index + 1)
                m_req_payload_sync[req_bit_index] <= '0;
        end else begin
            m_req_toggle_sync <= {m_req_toggle_sync[1:0], s_req_toggle};
            for (req_bit_index = 0; req_bit_index < ADDR_WIDTH;
                 req_bit_index = req_bit_index + 1)
                m_req_payload_sync[req_bit_index] <=
                    {m_req_payload_sync[req_bit_index][0],
                     s_req_payload[req_bit_index]};

            if (!m_req_valid_o &&
                (m_req_toggle_sync[2] != m_req_ack_toggle)) begin
                for (req_bit_index = 0; req_bit_index < ADDR_WIDTH;
                     req_bit_index = req_bit_index + 1)
                    m_req_addr_o[req_bit_index] <=
                        m_req_payload_sync[req_bit_index][1];
                m_req_valid_o <= 1'b1;
            end else if (m_req_valid_o && m_req_ready_i) begin
                m_req_valid_o    <= 1'b0;
                m_req_ack_toggle <= m_req_toggle_sync[2];
            end
        end
    end

    always_ff @(posedge s_clk_i or negedge s_rst_n_i) begin
        if (!s_rst_n_i) begin
            s_req_ack_sync <= '0;
        end else begin
            s_req_ack_sync <= {s_req_ack_sync[0], m_req_ack_toggle};
        end
    end

    always_ff @(posedge m_clk_i or negedge m_rst_n_i) begin
        if (!m_rst_n_i) begin
            m_rsp_payload       <= '0;
            m_rsp_payload_error <= 1'b0;
            m_rsp_toggle        <= 1'b0;
        end else if (m_rsp_valid_i && m_rsp_ready_o) begin
            m_rsp_payload       <= m_rsp_data_i;
            m_rsp_payload_error <= m_rsp_error_i;
            m_rsp_toggle        <= ~m_rsp_toggle;
        end
    end

    always_ff @(posedge s_clk_i or negedge s_rst_n_i) begin
        if (!s_rst_n_i) begin
            s_rsp_toggle_sync <= '0;
            s_rsp_error_sync  <= '0;
            s_rsp_valid_o     <= 1'b0;
            s_rsp_data_o      <= '0;
            s_rsp_error_o     <= 1'b0;
            s_rsp_ack_toggle  <= 1'b0;
            for (rsp_bit_index = 0; rsp_bit_index < DATA_WIDTH;
                 rsp_bit_index = rsp_bit_index + 1)
                s_rsp_payload_sync[rsp_bit_index] <= '0;
        end else begin
            s_rsp_toggle_sync <= {s_rsp_toggle_sync[1:0], m_rsp_toggle};
            s_rsp_error_sync  <= {s_rsp_error_sync[0], m_rsp_payload_error};
            for (rsp_bit_index = 0; rsp_bit_index < DATA_WIDTH;
                 rsp_bit_index = rsp_bit_index + 1)
                s_rsp_payload_sync[rsp_bit_index] <=
                    {s_rsp_payload_sync[rsp_bit_index][0],
                     m_rsp_payload[rsp_bit_index]};

            if (!s_rsp_valid_o &&
                (s_rsp_toggle_sync[2] != s_rsp_ack_toggle)) begin
                for (rsp_bit_index = 0; rsp_bit_index < DATA_WIDTH;
                     rsp_bit_index = rsp_bit_index + 1)
                    s_rsp_data_o[rsp_bit_index] <=
                        s_rsp_payload_sync[rsp_bit_index][1];
                s_rsp_error_o <= s_rsp_error_sync[1];
                s_rsp_valid_o <= 1'b1;
            end else if (s_rsp_valid_o && s_rsp_ready_i) begin
                s_rsp_valid_o    <= 1'b0;
                s_rsp_ack_toggle <= s_rsp_toggle_sync[2];
            end
        end
    end

    always_ff @(posedge m_clk_i or negedge m_rst_n_i) begin
        if (!m_rst_n_i) begin
            m_rsp_ack_sync <= '0;
        end else begin
            m_rsp_ack_sync <= {m_rsp_ack_sync[0], s_rsp_ack_toggle};
        end
    end
endmodule
