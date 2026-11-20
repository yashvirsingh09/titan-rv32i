// ==============================================================================
// Project: Titan-RV32I SoC
// Module:  sync_ram
// Standard: IEEE 1800-2012 SystemVerilog
// Description: True 1-cycle synchronous Dual-Port RAM (16KB default) matching
//              FPGA Block RAM (BRAM) and ASIC SRAM read/write semantics.
// ==============================================================================

`timescale 1ns / 1ps

module sync_ram #(
    parameter int MEM_DEPTH = 4096 // 4096 words = 16 KB
)(
    input  logic        clk,
    // Port A: Synchronous Instruction Fetch
    input  logic [31:0] imem_addr,
    input  logic        imem_en,
    output logic [31:0] imem_rdata,
    // Port B: Synchronous Byte-Strobed Data Access
    input  logic [31:0] dmem_addr,
    input  logic [31:0] dmem_wdata,
    input  logic [3:0]  dmem_wstrb,
    input  logic        dmem_en,
    input  logic        dmem_wen,
    output logic [31:0] dmem_rdata
);

    logic [31:0] mem [0:MEM_DEPTH-1];

    logic [29:0] imem_word_addr;
    logic [29:0] dmem_word_addr;
    assign imem_word_addr = imem_addr[31:2];
    assign dmem_word_addr = dmem_addr[31:2];

    initial begin
        for (int i = 0; i < MEM_DEPTH; i++) begin
            mem[i] = 32'h0000_0013; // NOP fill
        end
        imem_rdata = 32'h0000_0013;
        dmem_rdata = 32'd0;
    end

    // Port A: Registered Instruction Read
    always_ff @(posedge clk) begin
        if (imem_en) begin
            if (imem_word_addr < MEM_DEPTH) begin
                imem_rdata <= mem[imem_word_addr];
            end else begin
                imem_rdata <= 32'h0000_0013;
            end
        end
    end

    // Port B: Registered Data Write & Registered Data Read (Write-First)
    always_ff @(posedge clk) begin
        if (dmem_en && (dmem_word_addr < MEM_DEPTH)) begin
            if (dmem_wen) begin
                if (dmem_wstrb[0]) mem[dmem_word_addr][7:0]   <= dmem_wdata[7:0];
                if (dmem_wstrb[1]) mem[dmem_word_addr][15:8]  <= dmem_wdata[15:8];
                if (dmem_wstrb[2]) mem[dmem_word_addr][23:16] <= dmem_wdata[23:16];
                if (dmem_wstrb[3]) mem[dmem_word_addr][31:24] <= dmem_wdata[31:24];
            end
            dmem_rdata <= mem[dmem_word_addr];
        end
    end

endmodule : sync_ram
