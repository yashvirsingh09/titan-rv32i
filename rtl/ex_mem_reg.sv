// ==============================================================================
// Project: Titan-RV32I Core
// Module:  ex_mem_reg
// Standard: IEEE 1800-2012 SystemVerilog
// Description: Execute-to-Memory pipeline register supporting global bus stall
//              and true PC/valid propagation.
// ==============================================================================

`timescale 1ns / 1ps
import rv32i_pkg::*;

module ex_mem_reg (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        global_stall,
    // Inputs from Execute Stage
    input  logic        ex_valid,
    input  logic [31:0] ex_pc,
    input  logic [31:0] ex_result,
    input  logic [1:0]  ex_byte_offset,
    input  logic [4:0]  ex_rd,
    input  logic        ex_reg_write,
    input  logic        ex_mem_read,
    input  wb_sel_e     ex_wb_sel,
    input  logic [2:0]  ex_mem_funct3,
    // Outputs to Memory Stage
    output logic        mem_valid,
    output logic [31:0] mem_pc,
    output logic [31:0] mem_result,
    output logic [1:0]  mem_byte_offset,
    output logic [4:0]  mem_rd,
    output logic        mem_reg_write,
    output logic        mem_mem_read,
    output wb_sel_e     mem_wb_sel,
    output logic [2:0]  mem_mem_funct3
);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mem_valid       <= 1'b0;
            mem_pc          <= 32'd0;
            mem_result      <= 32'd0;
            mem_byte_offset <= 2'd0;
            mem_rd          <= 5'd0;
            mem_reg_write   <= 1'b0;
            mem_mem_read    <= 1'b0;
            mem_wb_sel      <= WB_SEL_ALU;
            mem_mem_funct3  <= 3'd0;
        end else if (!global_stall) begin
            mem_valid       <= ex_valid;
            mem_pc          <= ex_pc;
            mem_result      <= ex_result;
            mem_byte_offset <= ex_byte_offset;
            mem_rd          <= ex_rd;
            mem_reg_write   <= ex_reg_write;
            mem_mem_read    <= ex_mem_read;
            mem_wb_sel      <= ex_wb_sel;
            mem_mem_funct3  <= ex_mem_funct3;
        end
    end

endmodule : ex_mem_reg
