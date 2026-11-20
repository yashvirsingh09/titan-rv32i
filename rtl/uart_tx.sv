// ==============================================================================
// Project: Titan-RV32I SoC
// Module:  uart_tx
// Standard: IEEE 1800-2012 SystemVerilog
// Description: Synthesizable 8N1 UART serial transmitter with configurable clock
//              divider and busy polling status flag.
// ==============================================================================

`timescale 1ns / 1ps

module uart_tx #(
    parameter logic [15:0] DEFAULT_BAUD_DIV = 16'd8
)(
    input  logic        clk,
    input  logic        rst_n,
    input  logic        tx_start,
    input  logic [7:0]  tx_data,
    input  logic        div_we,
    input  logic [15:0] div_wdata,
    output logic [15:0] baud_div,
    output logic        tx_busy,
    output logic        uart_tx_pin
);

    typedef enum logic [1:0] {
        TX_IDLE  = 2'd0,
        TX_START = 2'd1,
        TX_DATA  = 2'd2,
        TX_STOP  = 2'd3
    } uart_state_e;

    uart_state_e state;
    logic [15:0] div_reg;
    logic [15:0] clk_cnt;
    logic [2:0]  bit_idx;
    logic [7:0]  shift_reg;

    assign baud_div = div_reg;
    assign tx_busy  = (state != TX_IDLE);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state       <= TX_IDLE;
            div_reg     <= DEFAULT_BAUD_DIV;
            clk_cnt     <= 16'd0;
            bit_idx     <= 3'd0;
            shift_reg   <= 8'h00;
            uart_tx_pin <= 1'b1; // Idle line high
        end else begin
            if (div_we) begin
                div_reg <= (div_wdata < 16'd2) ? 16'd2 : div_wdata;
            end

            case (state)
                TX_IDLE: begin
                    uart_tx_pin <= 1'b1;
                    clk_cnt     <= 16'd0;
                    bit_idx     <= 3'd0;
                    if (tx_start) begin
                        shift_reg   <= tx_data;
                        state       <= TX_START;
                        uart_tx_pin <= 1'b0; // Start bit
                    end
                end

                TX_START: begin
                    if (clk_cnt >= (div_reg - 16'd1)) begin
                        clk_cnt     <= 16'd0;
                        state       <= TX_DATA;
                        uart_tx_pin <= shift_reg[0];
                    end else begin
                        clk_cnt <= clk_cnt + 16'd1;
                    end
                end

                TX_DATA: begin
                    if (clk_cnt >= (div_reg - 16'd1)) begin
                        clk_cnt <= 16'd0;
                        if (bit_idx == 3'd7) begin
                            state       <= TX_STOP;
                            uart_tx_pin <= 1'b1; // Stop bit
                        end else begin
                            bit_idx     <= bit_idx + 3'd1;
                            shift_reg   <= {1'b0, shift_reg[7:1]};
                            uart_tx_pin <= shift_reg[1];
                        end
                    end else begin
                        clk_cnt <= clk_cnt + 16'd1;
                    end
                end

                TX_STOP: begin
                    if (clk_cnt >= (div_reg - 16'd1)) begin
                        clk_cnt <= 16'd0;
                        state   <= TX_IDLE;
                    end else begin
                        clk_cnt <= clk_cnt + 16'd1;
                    end
                end

                default: state <= TX_IDLE;
            endcase
        end
    end

endmodule : uart_tx
