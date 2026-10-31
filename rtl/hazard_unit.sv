// ==============================================================================
// Project: Titan-RV32I Core
// Module:  hazard_unit
// Standard: IEEE 1800-2012 SystemVerilog
// Description: Detects load-use dependencies and injects pipeline stalls (bubbles);
//              handles branch misprediction flushes.
// ==============================================================================

`timescale 1ns / 1ps

module hazard_unit (
    // Inputs from Decode stage (current instruction)
    input  logic [4:0]  if_id_rs1,
    input  logic [4:0]  if_id_rs2,
    input  logic        if_id_uses_rs1,
    input  logic        if_id_uses_rs2,
    // Inputs from Execute stage (previous instruction)
    input  logic [4:0]  id_ex_rd,
    input  logic        id_ex_mem_read,
    // Branch status from Execute stage
    input  logic        branch_taken,
    // Output control signals
    output logic        pc_stall,
    output logic        if_id_stall,
    output logic        if_id_flush,
    output logic        id_ex_flush
);

    logic load_use_hazard;

    // Load-Use Interlock condition:
    // If the instruction currently in EX is loading from memory (id_ex_mem_read),
    // and its destination register matches a source register actually used by the
    // instruction currently in ID.
    always_comb begin
        if (id_ex_mem_read && (id_ex_rd != 5'd0) &&
            ((if_id_uses_rs1 && (id_ex_rd == if_id_rs1)) ||
             (if_id_uses_rs2 && (id_ex_rd == if_id_rs2)))) begin
            load_use_hazard = 1'b1;
        end else begin
            load_use_hazard = 1'b0;
        end
    end

    // Pipeline stall and flush assignments:
    // Branch misprediction has strict priority over load-use hazard:
    // If a branch is taken, the speculative instructions in IF/ID and ID/EX are discarded.
    always_comb begin
        if (branch_taken) begin
            // Branch penalty: Flush both IF/ID and ID/EX to cancel speculative instructions
            pc_stall    = 1'b0;
            if_id_stall = 1'b0;
            if_id_flush = 1'b1;
            id_ex_flush = 1'b1;
        end else if (load_use_hazard) begin
            // Stall: Freeze PC and IF/ID, insert NOP bubble into ID/EX
            pc_stall    = 1'b1;
            if_id_stall = 1'b1;
            if_id_flush = 1'b0;
            id_ex_flush = 1'b1;
        end else begin
            // Normal sequential execution
            pc_stall    = 1'b0;
            if_id_stall = 1'b0;
            if_id_flush = 1'b0;
            id_ex_flush = 1'b0;
        end
    end

endmodule : hazard_unit
