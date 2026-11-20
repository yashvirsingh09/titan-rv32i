// ==============================================================================
// Project: Titan-RV32I Core
// Module:  if_id_reg
// Standard: IEEE 1800-2012 SystemVerilog
// Description: Fetch-to-Decode pipeline control register aligned with 1-cycle
//              synchronous IMem output (imem_rdata acts as registered instr).
// ==============================================================================

`timescale 1ns / 1ps

module if_id_reg (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        global_stall,
    input  logic        stall,
    input  logic        flush,
    input  logic [31:0] if_pc,
    input  logic [31:0] imem_rdata,
    output logic [31:0] id_pc,
    output logic [31:0] id_instr,
    output logic        id_valid
);

    localparam logic [31:0] NOP_INSTR = 32'h0000_0013;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            id_pc    <= 32'd0;
            id_valid <= 1'b0;
        end else if (!global_stall) begin
            if (flush) begin
                id_pc    <= 32'd0;
                id_valid <= 1'b0;
            end else if (!stall) begin
                id_pc    <= if_pc;
                id_valid <= 1'b1;
            end
        end
    end

    // Gate instruction with id_valid so squashed/reset slots execute strictly as NOP
    assign id_instr = id_valid ? imem_rdata : NOP_INSTR;

endmodule : if_id_reg
