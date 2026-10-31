// ==============================================================================
// Project: Titan-RV32I Core
// Module:  forwarding_unit
// Standard: IEEE 1800-2012 SystemVerilog
// Description: Bypasses data hazards by forwarding results from EX/MEM and MEM/WB
//              stages directly into the ALU input multiplexers.
// ==============================================================================

`timescale 1ns / 1ps
import rv32i_pkg::*;

module forwarding_unit (
    input  logic [4:0]  id_ex_rs1,
    input  logic [4:0]  id_ex_rs2,
    input  logic [4:0]  ex_mem_rd,
    input  logic        ex_mem_reg_write,
    input  logic        ex_mem_mem_read,  // High if EX/MEM instruction is a LOAD
    input  logic [4:0]  mem_wb_rd,
    input  logic        mem_wb_reg_write,
    output forward_e    forward_a,
    output forward_e    forward_b
);

    // Forwarding logic for Operand A
    always_comb begin
        if (ex_mem_reg_write && !ex_mem_mem_read && (ex_mem_rd != 5'd0) && (ex_mem_rd == id_ex_rs1)) begin
            // 1-Cycle EX Hazard: Forward from EX/MEM pipeline stage (ALU computation)
            forward_a = FWD_MEM;
        end else if (mem_wb_reg_write && (mem_wb_rd != 5'd0) && (mem_wb_rd == id_ex_rs1)) begin
            // 2-Cycle MEM Hazard: Forward from MEM/WB pipeline stage (ALU or Load result)
            forward_a = FWD_WB;
        end else begin
            // No hazard: Read decoded value directly from ID/EX register
            forward_a = FWD_NONE;
        end
    end

    // Forwarding logic for Operand B
    always_comb begin
        if (ex_mem_reg_write && !ex_mem_mem_read && (ex_mem_rd != 5'd0) && (ex_mem_rd == id_ex_rs2)) begin
            // 1-Cycle EX Hazard: Forward from EX/MEM pipeline stage (ALU computation)
            forward_b = FWD_MEM;
        end else if (mem_wb_reg_write && (mem_wb_rd != 5'd0) && (mem_wb_rd == id_ex_rs2)) begin
            // 2-Cycle MEM Hazard: Forward from MEM/WB pipeline stage (ALU or Load result)
            forward_b = FWD_WB;
        end else begin
            // No hazard: Read decoded value directly from ID/EX register
            forward_b = FWD_NONE;
        end
    end

endmodule : forwarding_unit
