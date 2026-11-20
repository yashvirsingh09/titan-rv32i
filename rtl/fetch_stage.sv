// ==============================================================================
// Project: Titan-RV32I Core
// Module:  fetch_stage
// Standard: IEEE 1800-2012 SystemVerilog
// Description: Program Counter generation with branch/trap/mret redirection and
//              clean synchronous 1-cycle instruction memory read enable control.
// ==============================================================================

`timescale 1ns / 1ps

module fetch_stage (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        global_stall,
    input  logic        pc_stall,        // Load-use hazard stall
    input  logic        redirect_taken,  // Branch, JAL, JALR, Trap, or MRET
    input  logic [31:0] redirect_target,
    output logic [31:0] pc,
    // Instruction Memory Interface (Registered address for synchronous BRAM)
    output logic [31:0] imem_addr,
    output logic        imem_en
);

    logic [31:0] next_pc;

    assign imem_addr = pc;
    // Freeze BRAM output register when stalled (unless redirecting PC)
    assign imem_en   = !global_stall && (!pc_stall || redirect_taken);

    always_comb begin
        if (redirect_taken) begin
            next_pc = redirect_target;
        end else if (pc_stall) begin
            next_pc = pc;
        end else begin
            next_pc = pc + 32'd4;
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pc <= 32'h0000_0000;
        end else if (!global_stall) begin
            pc <= next_pc;
        end
    end

endmodule : fetch_stage
