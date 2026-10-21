// ==============================================================================
// Project: Titan-RV32I Core
// Module:  if_id_reg
// Standard: IEEE 1800-2012 SystemVerilog
// Description: Pipeline register between Instruction Fetch and Instruction Decode.
//              Supports synchronous stalling (hold) and flushing (zero/bubble).
// ==============================================================================

`timescale 1ns / 1ps

module if_id_reg (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        stall,
    input  logic        flush,
    // Inputs from Fetch Stage
    input  logic [31:0] if_pc,
    input  logic [31:0] if_instr,
    // Outputs to Decode Stage
    output logic [31:0] id_pc,
    output logic [31:0] id_instr
);

    // RISC-V NOP instruction: addi x0, x0, 0 (0x00000013)
    localparam logic [31:0] NOP_INSTR = 32'h00000013;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            id_pc    <= 32'd0;
            id_instr <= NOP_INSTR;
        end else if (flush) begin
            id_pc    <= 32'd0;
            id_instr <= NOP_INSTR;
        end else if (!stall) begin
            id_pc    <= if_pc;
            id_instr <= if_instr;
        end
        // If stall is 1, maintain current values (registers hold state)
    end

endmodule : if_id_reg
