// ==============================================================================
// Project: Titan-RV32I Core
// Module:  branch_unit
// Standard: IEEE 1800-2012 SystemVerilog
// Description: Branch condition evaluation for BEQ, BNE, BLT, BGE, BLTU, BGEU, JAL, JALR.
// ==============================================================================

`timescale 1ns / 1ps
import rv32i_pkg::*;

module branch_unit (
    input  logic [31:0]   op_a,
    input  logic [31:0]   op_b,
    input  branch_type_e  branch_type,
    input  logic          is_branch,
    input  logic          is_jal,
    input  logic          is_jalr,
    output logic          branch_taken
);

    logic signed [31:0] signed_a;
    logic signed [31:0] signed_b;
    logic               condition_met;

    assign signed_a = op_a;
    assign signed_b = op_b;

    always_comb begin
        case (branch_type)
            BR_BEQ:  condition_met = (op_a == op_b);
            BR_BNE:  condition_met = (op_a != op_b);
            BR_BLT:  condition_met = (signed_a < signed_b);
            BR_BGE:  condition_met = (signed_a >= signed_b);
            BR_BLTU: condition_met = (op_a < op_b);
            BR_BGEU: condition_met = (op_a >= op_b);
            default: condition_met = 1'b0;
        endcase
    end

    // Branch taken if conditional branch met, or if it is unconditional JAL/JALR
    assign branch_taken = (is_branch && condition_met) || is_jal || is_jalr;

endmodule : branch_unit
