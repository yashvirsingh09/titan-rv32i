// ==============================================================================
// Project: Titan-RV32I Core
// Module:  ex_mem_reg
// Standard: IEEE 1800-2012 SystemVerilog
// Description: Pipeline register between Execute and Memory stages.
//              Propagates control signals, store data, addresses, rs2, and true PC.
// ==============================================================================

`timescale 1ns / 1ps
import rv32i_pkg::*;

module ex_mem_reg (
    input  logic        clk,
    input  logic        rst_n,
    // Inputs from Execute Stage
    input  logic [31:0] ex_pc,
    input  logic [31:0] ex_alu_result,
    input  logic [31:0] ex_store_data,
    input  logic [4:0]  ex_rs2,
    input  logic [4:0]  ex_rd,
    input  logic        ex_reg_write,
    input  logic        ex_mem_read,
    input  logic        ex_mem_write,
    input  wb_sel_e     ex_wb_sel,
    input  logic [2:0]  ex_mem_funct3,
    input  logic [31:0] ex_pc_plus_4,
    // Outputs to Memory Stage
    output logic [31:0] mem_pc,
    output logic [31:0] mem_alu_result,
    output logic [31:0] mem_store_data,
    output logic [4:0]  mem_rs2,
    output logic [4:0]  mem_rd,
    output logic        mem_reg_write,
    output logic        mem_mem_read,
    output logic        mem_mem_write,
    output wb_sel_e     mem_wb_sel,
    output logic [2:0]  mem_mem_funct3,
    output logic [31:0] mem_pc_plus_4
);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mem_pc          <= 32'd0;
            mem_alu_result  <= 32'd0;
            mem_store_data  <= 32'd0;
            mem_rs2         <= 5'd0;
            mem_rd          <= 5'd0;
            mem_reg_write   <= 1'b0;
            mem_mem_read    <= 1'b0;
            mem_mem_write   <= 1'b0;
            mem_wb_sel      <= WB_SEL_ALU;
            mem_mem_funct3  <= 3'd0;
            mem_pc_plus_4   <= 32'd0;
        end else begin
            mem_pc          <= ex_pc;
            mem_alu_result  <= ex_alu_result;
            mem_store_data  <= ex_store_data;
            mem_rs2         <= ex_rs2;
            mem_rd          <= ex_rd;
            mem_reg_write   <= ex_reg_write;
            mem_mem_read    <= ex_mem_read;
            mem_mem_write   <= ex_mem_write;
            mem_wb_sel      <= ex_wb_sel;
            mem_mem_funct3  <= ex_mem_funct3;
            mem_pc_plus_4   <= ex_pc_plus_4;
        end
    end

endmodule : ex_mem_reg
