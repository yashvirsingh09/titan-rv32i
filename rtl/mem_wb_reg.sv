// ==============================================================================
// Project: Titan-RV32I Core
// Module:  mem_wb_reg
// Standard: IEEE 1800-2012 SystemVerilog
// Description: Pipeline register between Memory and Writeback stages.
//              Propagates results, control signals, and true PC.
// ==============================================================================

`timescale 1ns / 1ps
import rv32i_pkg::*;

module mem_wb_reg (
    input  logic        clk,
    input  logic        rst_n,
    // Inputs from Memory Stage
    input  logic [31:0] mem_pc,
    input  logic [31:0] mem_alu_result,
    input  logic [31:0] mem_load_data,
    input  logic [31:0] mem_pc_plus_4,
    input  logic [4:0]  mem_rd,
    input  logic        mem_reg_write,
    input  wb_sel_e     mem_wb_sel,
    // Outputs to Writeback Stage
    output logic [31:0] wb_pc,
    output logic [31:0] wb_alu_result,
    output logic [31:0] wb_load_data,
    output logic [31:0] wb_pc_plus_4,
    output logic [4:0]  wb_rd,
    output logic        wb_reg_write,
    output wb_sel_e     wb_wb_sel
);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wb_pc         <= 32'd0;
            wb_alu_result <= 32'd0;
            wb_load_data  <= 32'd0;
            wb_pc_plus_4  <= 32'd0;
            wb_rd         <= 5'd0;
            wb_reg_write  <= 1'b0;
            wb_wb_sel     <= WB_SEL_ALU;
        end else begin
            wb_pc         <= mem_pc;
            wb_alu_result <= mem_alu_result;
            wb_load_data  <= mem_load_data;
            wb_pc_plus_4  <= mem_pc_plus_4;
            wb_rd         <= mem_rd;
            wb_reg_write  <= mem_reg_write;
            wb_wb_sel     <= mem_wb_sel;
        end
    end

endmodule : mem_wb_reg
