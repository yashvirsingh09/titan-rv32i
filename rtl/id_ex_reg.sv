// ==============================================================================
// Project: Titan-RV32I Core
// Module:  id_ex_reg
// Standard: IEEE 1800-2012 SystemVerilog
// Description: Pipeline register between Instruction Decode and Execute stages.
// ==============================================================================

`timescale 1ns / 1ps
import rv32i_pkg::*;

module id_ex_reg (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        flush,
    // Inputs from Decode Stage
    input  logic [31:0]   id_pc,
    input  logic [31:0]   id_rs1_data,
    input  logic [31:0]   id_rs2_data,
    input  logic [31:0]   id_imm,
    input  logic [4:0]    id_rs1,
    input  logic [4:0]    id_rs2,
    input  logic [4:0]    id_rd,
    input  alu_op_e       id_alu_ctrl,
    input  logic          id_alu_src_a,
    input  logic          id_alu_src_b,
    input  logic          id_reg_write,
    input  logic          id_mem_read,
    input  logic          id_mem_write,
    input  wb_sel_e       id_wb_sel,
    input  logic          id_is_branch,
    input  logic          id_is_jal,
    input  logic          id_is_jalr,
    input  branch_type_e  id_branch_type,
    input  logic [2:0]    id_mem_funct3,
    // Outputs to Execute Stage
    output logic [31:0]   ex_pc,
    output logic [31:0]   ex_rs1_data,
    output logic [31:0]   ex_rs2_data,
    output logic [31:0]   ex_imm,
    output logic [4:0]    ex_rs1,
    output logic [4:0]    ex_rs2,
    output logic [4:0]    ex_rd,
    output alu_op_e       ex_alu_ctrl,
    output logic          ex_alu_src_a,
    output logic          ex_alu_src_b,
    output logic          ex_reg_write,
    output logic          ex_mem_read,
    output logic          ex_mem_write,
    output wb_sel_e       ex_wb_sel,
    output logic          ex_is_branch,
    output logic          ex_is_jal,
    output logic          ex_is_jalr,
    output branch_type_e  ex_branch_type,
    output logic [2:0]    ex_mem_funct3
);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ex_pc          <= 32'd0;
            ex_rs1_data    <= 32'd0;
            ex_rs2_data    <= 32'd0;
            ex_imm         <= 32'd0;
            ex_rs1         <= 5'd0;
            ex_rs2         <= 5'd0;
            ex_rd          <= 5'd0;
            ex_alu_ctrl    <= ALU_ADD;
            ex_alu_src_a   <= 1'b0;
            ex_alu_src_b   <= 1'b0;
            ex_reg_write   <= 1'b0;
            ex_mem_read    <= 1'b0;
            ex_mem_write   <= 1'b0;
            ex_wb_sel      <= WB_SEL_ALU;
            ex_is_branch   <= 1'b0;
            ex_is_jal      <= 1'b0;
            ex_is_jalr     <= 1'b0;
            ex_branch_type <= BR_BEQ;
            ex_mem_funct3  <= 3'd0;
        end else if (flush) begin
            ex_pc          <= 32'd0;
            ex_rs1_data    <= 32'd0;
            ex_rs2_data    <= 32'd0;
            ex_imm         <= 32'd0;
            ex_rs1         <= 5'd0;
            ex_rs2         <= 5'd0;
            ex_rd          <= 5'd0;
            ex_alu_ctrl    <= ALU_ADD;
            ex_alu_src_a   <= 1'b0;
            ex_alu_src_b   <= 1'b0;
            ex_reg_write   <= 1'b0;
            ex_mem_read    <= 1'b0;
            ex_mem_write   <= 1'b0;
            ex_wb_sel      <= WB_SEL_ALU;
            ex_is_branch   <= 1'b0;
            ex_is_jal      <= 1'b0;
            ex_is_jalr     <= 1'b0;
            ex_branch_type <= BR_BEQ;
            ex_mem_funct3  <= 3'd0;
        end else begin
            ex_pc          <= id_pc;
            ex_rs1_data    <= id_rs1_data;
            ex_rs2_data    <= id_rs2_data;
            ex_imm         <= id_imm;
            ex_rs1         <= id_rs1;
            ex_rs2         <= id_rs2;
            ex_rd          <= id_rd;
            ex_alu_ctrl    <= id_alu_ctrl;
            ex_alu_src_a   <= id_alu_src_a;
            ex_alu_src_b   <= id_alu_src_b;
            ex_reg_write   <= id_reg_write;
            ex_mem_read    <= id_mem_read;
            ex_mem_write   <= id_mem_write;
            ex_wb_sel      <= id_wb_sel;
            ex_is_branch   <= id_is_branch;
            ex_is_jal      <= id_is_jal;
            ex_is_jalr     <= id_is_jalr;
            ex_branch_type <= id_branch_type;
            ex_mem_funct3  <= id_mem_funct3;
        end
    end

endmodule : id_ex_reg
