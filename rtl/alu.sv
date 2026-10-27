// ==============================================================================
// Project: Titan-RV32I Core
// Module:  alu
// Standard: IEEE 1800-2012 SystemVerilog
// Description: Synthesizable 32-bit Arithmetic Logic Unit with zero/equality flag.
// ==============================================================================

`timescale 1ns / 1ps
import rv32i_pkg::*;

module alu (
    input  logic [31:0]   alu_op_a,
    input  logic [31:0]   alu_op_b,
    input  alu_op_e       alu_ctrl,
    output logic [31:0]   alu_result,
    output logic          alu_zero
);

    logic signed [31:0] signed_op_a;
    logic signed [31:0] signed_op_b;
    logic [4:0]         shamt;

    assign signed_op_a = alu_op_a;
    assign signed_op_b = alu_op_b;
    assign shamt       = alu_op_b[4:0];

    always_comb begin
        case (alu_ctrl)
            ALU_ADD:    alu_result = alu_op_a + alu_op_b;
            ALU_SUB:    alu_result = alu_op_a - alu_op_b;
            ALU_SLL:    alu_result = alu_op_a << shamt;
            ALU_SLT:    alu_result = (signed_op_a < signed_op_b) ? 32'd1 : 32'd0;
            ALU_SLTU:   alu_result = (alu_op_a < alu_op_b)       ? 32'd1 : 32'd0;
            ALU_XOR:    alu_result = alu_op_a ^ alu_op_b;
            ALU_SRL:    alu_result = alu_op_a >> shamt;
            ALU_SRA:    alu_result = signed_op_a >>> shamt;
            ALU_OR:     alu_result = alu_op_a | alu_op_b;
            ALU_AND:    alu_result = alu_op_a & alu_op_b;
            ALU_COPY_B: alu_result = alu_op_b; // Used for LUI
            default:    alu_result = 32'd0;
        endcase
    end

    assign alu_zero = (alu_result == 32'd0);

endmodule : alu
