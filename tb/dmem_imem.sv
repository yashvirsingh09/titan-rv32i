// ==============================================================================
// Project: Titan-RV32I Core
// Module:  dmem_imem
// Standard: IEEE 1800-2012 SystemVerilog
// Description: Dual-Port Memory (16KB) supporting word-aligned instruction fetch
//              and byte-strobed data loads/stores. Features transparent read-during-write
//              byte-strobe bypass to eliminate memory ambiguity.
// ==============================================================================

`timescale 1ns / 1ps

module dmem_imem #(
    parameter int MEM_DEPTH = 4096, // 4096 words = 16 KB
    parameter string HEX_FILE = "program.hex"
)(
    input  logic        clk,
    input  logic        rst_n,

    // Port A: Instruction Fetch (Read-Only)
    input  logic [31:0] imem_addr,
    output logic [31:0] imem_rdata,

    // Port B: Data Access (Read / Write)
    input  logic [31:0] dmem_addr,
    input  logic [31:0] dmem_wdata,
    input  logic [3:0]  dmem_wstrb,
    input  logic        dmem_en,
    input  logic        dmem_wen,
    output logic [31:0] dmem_rdata
);

    // 32-bit word memory array
    logic [31:0] mem [0:MEM_DEPTH-1];

    // Initialize memory to NOPs, then load HEX file if provided
    initial begin
        for (int i = 0; i < MEM_DEPTH; i++) begin
            mem[i] = 32'h00000013; // Fill with NOP (addi x0, x0, 0)
        end
        if (HEX_FILE != "") begin
            $readmemh(HEX_FILE, mem);
            $display("[MEM] Loaded firmware hex file: %s", HEX_FILE);
        end
    end

    // Instruction Read (Combinational / Asynchronous word access)
    logic [29:0] imem_word_addr;
    assign imem_word_addr = imem_addr[31:2];

    always_comb begin
        if (imem_word_addr < MEM_DEPTH) begin
            imem_rdata = mem[imem_word_addr];
        end else begin
            imem_rdata = 32'h00000013; // NOP on out of bounds
        end
    end

    // Data Access (Synchronous write, asynchronous/combinational read with write-through bypass)
    logic [29:0] dmem_word_addr;
    assign dmem_word_addr = dmem_addr[31:2];

    always_ff @(posedge clk) begin
        if (dmem_en && dmem_wen && (dmem_word_addr < MEM_DEPTH)) begin
            if (dmem_wstrb[0]) mem[dmem_word_addr][7:0]   <= dmem_wdata[7:0];
            if (dmem_wstrb[1]) mem[dmem_word_addr][15:8]  <= dmem_wdata[15:8];
            if (dmem_wstrb[2]) mem[dmem_word_addr][23:16] <= dmem_wdata[23:16];
            if (dmem_wstrb[3]) mem[dmem_word_addr][31:24] <= dmem_wdata[31:24];
        end
    end

    logic [31:0] mem_read_word;
    assign mem_read_word = (dmem_word_addr < MEM_DEPTH) ? mem[dmem_word_addr] : 32'd0;

    always_comb begin
        if (dmem_en && (dmem_word_addr < MEM_DEPTH)) begin
            if (dmem_wen) begin
                dmem_rdata = {
                    dmem_wstrb[3] ? dmem_wdata[31:24] : mem_read_word[31:24],
                    dmem_wstrb[2] ? dmem_wdata[23:16] : mem_read_word[23:16],
                    dmem_wstrb[1] ? dmem_wdata[15:8]  : mem_read_word[15:8],
                    dmem_wstrb[0] ? dmem_wdata[7:0]   : mem_read_word[7:0]
                };
            end else begin
                dmem_rdata = mem_read_word;
            end
        end else begin
            dmem_rdata = 32'd0;
        end
    end

endmodule : dmem_imem
