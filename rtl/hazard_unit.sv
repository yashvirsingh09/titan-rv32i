// ==============================================================================
// Project: Titan-RV32I Core
// Module:  hazard_unit
// Standard: IEEE 1800-2012 SystemVerilog
// Description: Detects load-use hazards (qualified by rs1/rs2 usage and ex_valid)
//              and arbitrates redirect flushes (branch, jump, trap, mret).
// ==============================================================================

`timescale 1ns / 1ps

module hazard_unit (
    input  logic [4:0]  if_id_rs1,
    input  logic [4:0]  if_id_rs2,
    input  logic        if_id_uses_rs1,
    input  logic        if_id_uses_rs2,
    input  logic        id_ex_valid,
    input  logic [4:0]  id_ex_rd,
    input  logic        id_ex_mem_read,
    input  logic        redirect_taken,
    output logic        pc_stall,
    output logic        if_id_stall,
    output logic        if_id_flush,
    output logic        id_ex_flush
);

    logic load_use_hazard;

    always_comb begin
        if (id_ex_valid && id_ex_mem_read && (id_ex_rd != 5'd0) &&
            ((if_id_uses_rs1 && (id_ex_rd == if_id_rs1)) ||
             (if_id_uses_rs2 && (id_ex_rd == if_id_rs2)))) begin
            load_use_hazard = 1'b1;
        end else begin
            load_use_hazard = 1'b0;
        end
    end

    always_comb begin
        if (redirect_taken) begin
            pc_stall    = 1'b0;
            if_id_stall = 1'b0;
            if_id_flush = 1'b1;
            id_ex_flush = 1'b1;
        end else if (load_use_hazard) begin
            pc_stall    = 1'b1;
            if_id_stall = 1'b1;
            if_id_flush = 1'b0;
            id_ex_flush = 1'b1;
        end else begin
            pc_stall    = 1'b0;
            if_id_stall = 1'b0;
            if_id_flush = 1'b0;
            id_ex_flush = 1'b0;
        end
    end

endmodule : hazard_unit
