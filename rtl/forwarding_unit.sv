// ==============================================================================
// Project: Titan-RV32I Core
// Module:  forwarding_unit
// Standard: IEEE 1800-2012 SystemVerilog
// Description: Bypasses RAW data hazards from EX/MEM (ALU/CSR/PC+4) and MEM/WB
//              into EX stage operands, blocking EX/MEM bypass on memory loads.
// ==============================================================================

`timescale 1ns / 1ps
import rv32i_pkg::*;

module forwarding_unit (
    input  logic [4:0]  id_ex_rs1,
    input  logic [4:0]  id_ex_rs2,
    input  logic [4:0]  ex_mem_rd,
    input  logic        ex_mem_reg_write,
    input  logic        ex_mem_mem_read,
    input  logic [4:0]  mem_wb_rd,
    input  logic        mem_wb_reg_write,
    output forward_e    forward_a,
    output forward_e    forward_b
);

    always_comb begin
        if (ex_mem_reg_write && !ex_mem_mem_read && (ex_mem_rd != 5'd0) && (ex_mem_rd == id_ex_rs1)) begin
            forward_a = FWD_MEM;
        end else if (mem_wb_reg_write && (mem_wb_rd != 5'd0) && (mem_wb_rd == id_ex_rs1)) begin
            forward_a = FWD_WB;
        end else begin
            forward_a = FWD_NONE;
        end
    end

    always_comb begin
        if (ex_mem_reg_write && !ex_mem_mem_read && (ex_mem_rd != 5'd0) && (ex_mem_rd == id_ex_rs2)) begin
            forward_b = FWD_MEM;
        end else if (mem_wb_reg_write && (mem_wb_rd != 5'd0) && (mem_wb_rd == id_ex_rs2)) begin
            forward_b = FWD_WB;
        end else begin
            forward_b = FWD_NONE;
        end
    end

endmodule : forwarding_unit
