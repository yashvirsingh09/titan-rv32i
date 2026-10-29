// ==============================================================================
// Project: Titan-RV32I Core
// Module:  writeback_stage
// Standard: IEEE 1800-2012 SystemVerilog
// Description: Multiplexer selecting final writeback data for the register file.
// ==============================================================================

`timescale 1ns / 1ps
import rv32i_pkg::*;

module writeback_stage (
    input  logic [31:0] wb_alu_result,
    input  logic [31:0] wb_load_data,
    input  logic [31:0] wb_pc_plus_4,
    input  wb_sel_e     wb_wb_sel,
    output logic [31:0] final_wb_data
);

    always_comb begin
        case (wb_wb_sel)
            WB_SEL_ALU: final_wb_data = wb_alu_result;
            WB_SEL_MEM: final_wb_data = wb_load_data;
            WB_SEL_PC4: final_wb_data = wb_pc_plus_4;
            default:    final_wb_data = wb_alu_result;
        endcase
    end

endmodule : writeback_stage
