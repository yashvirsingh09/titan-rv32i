// ==============================================================================
// Project: Titan-RV32I Core
// Module:  fetch_stage
// Standard: IEEE 1800-2012 SystemVerilog
// Description: Program Counter generation with branch/jump redirection and stall control.
// ==============================================================================

`timescale 1ns / 1ps

module fetch_stage (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        pc_stall,
    input  logic        branch_taken,
    input  logic [31:0] branch_target,
    output logic [31:0] pc,
    output logic [31:0] pc_plus_4,
    // Instruction Memory Interface
    output logic [31:0] imem_addr
);

    logic [31:0] next_pc;

    assign pc_plus_4  = pc + 32'd4;
    assign imem_addr  = pc;

    always_comb begin
        if (branch_taken) begin
            next_pc = branch_target;
        end else if (pc_stall) begin
            next_pc = pc; // Freeze PC during load-use hazard
        end else begin
            next_pc = pc_plus_4;
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pc <= 32'h00000000; // Reset vector
        end else begin
            pc <= next_pc;
        end
    end

endmodule : fetch_stage
