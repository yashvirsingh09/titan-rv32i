// ==============================================================================
// Project: Titan-RV32I Core
// Module:  writeback_stage
// Standard: IEEE 1800-2012 SystemVerilog
// Description: Selects final writeback data (ALU/CSR/Link vs Loaded Memory Data).
// ==============================================================================

`timescale 1ns / 1ps
import rv32i_pkg::*;

module writeback_stage (
    input  logic [31:0] wb_result,
    input  logic [31:0] wb_load_data,
    input  wb_sel_e     wb_wb_sel,
    output logic [31:0] final_wb_data
);

    always_comb begin
        if (wb_wb_sel == WB_SEL_MEM) begin
            final_wb_data = wb_load_data;
        end else begin
            final_wb_data = wb_result;
        end
    end

endmodule : writeback_stage
