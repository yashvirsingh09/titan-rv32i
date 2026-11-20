// ==============================================================================
// Project: Titan-RV32I Core
// Module:  memory_stage
// Standard: IEEE 1800-2012 SystemVerilog
// Description: Memory stage load formatting and sign/zero extension for
//              LB, LH, LW, LBU, LHU from 1-cycle synchronous memory read data.
// ==============================================================================

`timescale 1ns / 1ps

module memory_stage (
    input  logic [1:0]  mem_byte_offset,
    input  logic [2:0]  mem_funct3,
    input  logic [31:0] dmem_rdata,
    output logic [31:0] mem_load_data
);

    // Pre-extract byte/halfword slices outside always_comb for clean tool synthesis
    logic [7:0]  b0, b1, b2, b3;
    logic [15:0] hw0, hw1;
    logic [7:0]  selected_byte;
    logic [15:0] selected_halfword;

    assign b0  = dmem_rdata[7:0];
    assign b1  = dmem_rdata[15:8];
    assign b2  = dmem_rdata[23:16];
    assign b3  = dmem_rdata[31:24];
    assign hw0 = dmem_rdata[15:0];
    assign hw1 = dmem_rdata[31:16];

    always_comb begin
        case (mem_byte_offset)
            2'b00: selected_byte = b0;
            2'b01: selected_byte = b1;
            2'b10: selected_byte = b2;
            2'b11: selected_byte = b3;
        endcase
    end

    logic        mem_half_hi;
    assign mem_half_hi = mem_byte_offset[1];

    always_comb begin
        if (mem_half_hi == 1'b0) begin
            selected_halfword = hw0;
        end else begin
            selected_halfword = hw1;
        end
    end

    logic        byte_sign, half_sign;
    logic [31:0] lb_ext, lh_ext, lbu_ext, lhu_ext;

    assign byte_sign = selected_byte[7];
    assign half_sign = selected_halfword[15];
    assign lb_ext    = {{24{byte_sign}}, selected_byte};
    assign lh_ext    = {{16{half_sign}}, selected_halfword};
    assign lbu_ext   = {24'd0, selected_byte};
    assign lhu_ext   = {16'd0, selected_halfword};

    always_comb begin
        case (mem_funct3)
            3'b000:  mem_load_data = lb_ext;     // LB
            3'b001:  mem_load_data = lh_ext;     // LH
            3'b010:  mem_load_data = dmem_rdata; // LW
            3'b100:  mem_load_data = lbu_ext;    // LBU
            3'b101:  mem_load_data = lhu_ext;    // LHU
            default: mem_load_data = dmem_rdata;
        endcase
    end

endmodule : memory_stage
