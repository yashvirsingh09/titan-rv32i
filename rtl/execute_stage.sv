// ==============================================================================
// Project: Titan-RV32I Core
// Module:  execute_stage
// Standard: IEEE 1800-2012 SystemVerilog
// Description: Execute Stage containing ALU, branch evaluation, forwarding multiplexers,
//              and target address generation.
// ==============================================================================

`timescale 1ns / 1ps
import rv32i_pkg::*;

module execute_stage (
    // Inputs from ID/EX Register
    input  logic [31:0]   ex_pc,
    input  logic [31:0]   ex_rs1_data,
    input  logic [31:0]   ex_rs2_data,
    input  logic [31:0]   ex_imm,
    input  alu_op_e       ex_alu_ctrl,
    input  logic          ex_alu_src_a,
    input  logic          ex_alu_src_b,
    input  logic          ex_is_branch,
    input  logic          ex_is_jal,
    input  logic          ex_is_jalr,
    input  branch_type_e  ex_branch_type,
    // Forwarding inputs from subsequent stages
    input  forward_e      forward_a,
    input  forward_e      forward_b,
    input  logic [31:0]   ex_mem_alu_result,
    input  logic [31:0]   mem_wb_result,
    // Outputs to EX/MEM Register and Hazard/Branch units
    output logic [31:0]   ex_alu_result,
    output logic [31:0]   ex_store_data,
    output logic [31:0]   branch_target,
    output logic          branch_taken,
    output logic [31:0]   ex_pc_plus_4
);

    logic [31:0] fwd_op_a;
    logic [31:0] fwd_op_b;
    logic [31:0] alu_in_a;
    logic [31:0] alu_in_b;
    logic        alu_zero;

    // 1. Forwarding Mux for Operand A
    always_comb begin
        case (forward_a)
            FWD_MEM: fwd_op_a = ex_mem_alu_result;
            FWD_WB:  fwd_op_a = mem_wb_result;
            default: fwd_op_a = ex_rs1_data;
        endcase
    end

    // 2. Forwarding Mux for Operand B
    always_comb begin
        case (forward_b)
            FWD_MEM: fwd_op_b = ex_mem_alu_result;
            FWD_WB:  fwd_op_b = mem_wb_result;
            default: fwd_op_b = ex_rs2_data;
        endcase
    end

    // The data to be stored into memory (for SW/SH/SB) is the forwarded value of rs2
    assign ex_store_data = fwd_op_b;

    // 3. ALU Input Multiplexers
    assign alu_in_a = (ex_alu_src_a) ? ex_pc : fwd_op_a;
    assign alu_in_b = (ex_alu_src_b) ? ex_imm : fwd_op_b;

    // 4. Arithmetic Logic Unit Instance
    alu u_alu (
        .alu_op_a   (alu_in_a),
        .alu_op_b   (alu_in_b),
        .alu_ctrl   (ex_alu_ctrl),
        .alu_result (ex_alu_result),
        .alu_zero   (alu_zero)
    );

    // 5. Branch Condition Evaluator Instance
    branch_unit u_branch_unit (
        .op_a         (fwd_op_a),
        .op_b         (fwd_op_b),
        .branch_type  (ex_branch_type),
        .is_branch    (ex_is_branch),
        .is_jal       (ex_is_jal),
        .is_jalr      (ex_is_jalr),
        .branch_taken (branch_taken)
    );

    // 6. Branch / Jump Target Generation
    always_comb begin
        if (ex_is_jalr) begin
            // JALR: Target is (rs1 + imm) with least significant bit cleared to 0
            branch_target = (fwd_op_a + ex_imm) & ~32'd1;
        end else begin
            // Conditional branches and JAL: Target is PC + imm
            branch_target = ex_pc + ex_imm;
        end
    end

    // Link Address for function calls (return address = PC + 4)
    assign ex_pc_plus_4 = ex_pc + 32'd4;

endmodule : execute_stage
