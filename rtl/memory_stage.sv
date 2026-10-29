// ==============================================================================
// Project: Titan-RV32I Core
// Module:  memory_stage
// Standard: IEEE 1800-2012 SystemVerilog
// Description: Memory stage implementing byte/halfword/word alignment, sign extension,
//              write strobe generation, and MEM-stage store data forwarding.
// ==============================================================================

`timescale 1ns / 1ps

module memory_stage (
    // Inputs from EX/MEM Register
    input  logic [31:0] mem_alu_result,
    input  logic [31:0] mem_store_data,
    input  logic [4:0]  mem_rs2,
    input  logic [2:0]  mem_funct3,
    input  logic        mem_mem_read,
    input  logic        mem_mem_write,
    // Forwarding inputs from Writeback Stage (MEM store bypass)
    input  logic        wb_reg_write,
    input  logic [4:0]  wb_rd,
    input  logic [31:0] wb_final_data,
    // External Data Memory Interface
    output logic [31:0] dmem_addr,
    output logic [31:0] dmem_wdata,
    output logic [3:0]  dmem_wstrb,
    output logic        dmem_en,
    output logic        dmem_wen,
    input  logic [31:0] dmem_rdata,
    // Output formatted load data
    output logic [31:0] mem_load_data
);

    logic [1:0] byte_offset;
    assign byte_offset = mem_alu_result[1:0];

    // Data Memory bus assignments
    assign dmem_addr = {mem_alu_result[31:2], 2'b00}; // Word-aligned address
    assign dmem_en   = mem_mem_read | mem_mem_write;
    assign dmem_wen  = mem_mem_write;

    // ==========================================================================
    // MEM-Stage Store Forwarding (Bypass from Writeback)
    // ==========================================================================
    logic [31:0] effective_store_data;

    always_comb begin
        if (wb_reg_write && (wb_rd != 5'd0) && (wb_rd == mem_rs2)) begin
            effective_store_data = wb_final_data;
        end else begin
            effective_store_data = mem_store_data;
        end
    end

    // ==========================================================================
    // Store Formatting & Byte-Strobe Generation (SB, SH, SW)
    // ==========================================================================
    always_comb begin
        dmem_wdata = 32'd0;
        dmem_wstrb = 4'b0000;

        if (mem_mem_write) begin
            case (mem_funct3)
                3'b000: begin // SB: Store Byte
                    case (byte_offset)
                        2'b00: begin dmem_wdata = {24'd0, effective_store_data[7:0]};        dmem_wstrb = 4'b0001; end
                        2'b01: begin dmem_wdata = {16'd0, effective_store_data[7:0], 8'd0};  dmem_wstrb = 4'b0010; end
                        2'b10: begin dmem_wdata = {8'd0,  effective_store_data[7:0], 16'd0}; dmem_wstrb = 4'b0100; end
                        2'b11: begin dmem_wdata = {effective_store_data[7:0], 24'd0};        dmem_wstrb = 4'b1000; end
                    endcase
                end

                3'b001: begin // SH: Store Halfword
                    if (byte_offset[1] == 1'b0) begin
                        dmem_wdata = {16'd0, effective_store_data[15:0]};
                        dmem_wstrb = 4'b0011;
                    end else begin
                        dmem_wdata = {effective_store_data[15:0], 16'd0};
                        dmem_wstrb = 4'b1100;
                    end
                end

                3'b010: begin // SW: Store Word
                    dmem_wdata = effective_store_data;
                    dmem_wstrb = 4'b1111;
                end

                default: begin
                    dmem_wdata = effective_store_data;
                    dmem_wstrb = 4'b1111;
                end
            endcase
        end
    end

    // ==========================================================================
    // Load Formatting & Sign/Zero Extension (LB, LH, LW, LBU, LHU)
    // ==========================================================================
    logic [7:0]  selected_byte;
    logic [15:0] selected_halfword;

    always_comb begin
        case (byte_offset)
            2'b00: selected_byte = dmem_rdata[7:0];
            2'b01: selected_byte = dmem_rdata[15:8];
            2'b10: selected_byte = dmem_rdata[23:16];
            2'b11: selected_byte = dmem_rdata[31:24];
        endcase
    end

    always_comb begin
        if (byte_offset[1] == 1'b0) begin
            selected_halfword = dmem_rdata[15:0];
        end else begin
            selected_halfword = dmem_rdata[31:16];
        end
    end

    always_comb begin
        case (mem_funct3)
            3'b000:  mem_load_data = {{24{selected_byte[7]}}, selected_byte};        // LB  (Signed)
            3'b001:  mem_load_data = {{16{selected_halfword[15]}}, selected_halfword};// LH  (Signed)
            3'b010:  mem_load_data = dmem_rdata;                                     // LW
            3'b100:  mem_load_data = {24'd0, selected_byte};                         // LBU (Unsigned)
            3'b101:  mem_load_data = {16'd0, selected_halfword};                     // LHU (Unsigned)
            default: mem_load_data = dmem_rdata;
        endcase
    end

endmodule : memory_stage
