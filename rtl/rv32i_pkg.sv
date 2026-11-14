// ==============================================================================
// Project: Titan-RV32I Core
// Module:  rv32i_pkg
// Standard: IEEE 1800-2012 SystemVerilog
// Description: Global definitions, enums, opcodes, CSR addresses, and trap
//              cause codes for RV32I + Zicsr Machine-mode core.
// ==============================================================================

`timescale 1ns / 1ps
package rv32i_pkg;

    localparam int XLEN = 32;
    localparam int REG_ADDR_WIDTH = 5;

    // Major RISC-V Opcodes (instr[6:0])
    typedef enum logic [6:0] {
        OPCODE_OP       = 7'b0110011, // R-Type ALU
        OPCODE_OP_IMM   = 7'b0010011, // I-Type ALU
        OPCODE_LUI      = 7'b0110111, // U-Type LUI
        OPCODE_AUIPC    = 7'b0010111, // U-Type AUIPC
        OPCODE_JAL      = 7'b1101111, // J-Type JAL
        OPCODE_JALR     = 7'b1100111, // I-Type JALR
        OPCODE_BRANCH   = 7'b1100011, // B-Type Branches
        OPCODE_LOAD     = 7'b0000011, // I-Type Loads
        OPCODE_STORE    = 7'b0100011, // S-Type Stores
        OPCODE_FENCE    = 7'b0001111, // FENCE / FENCE.I
        OPCODE_SYSTEM   = 7'b1110011  // ECALL / EBREAK / MRET / WFI / Zicsr
    } opcode_e;

    // ALU Operation Codes
    typedef enum logic [3:0] {
        ALU_ADD    = 4'b0000,
        ALU_SUB    = 4'b0001,
        ALU_SLL    = 4'b0010,
        ALU_SLT    = 4'b0011,
        ALU_SLTU   = 4'b0100,
        ALU_XOR    = 4'b0101,
        ALU_SRL    = 4'b0110,
        ALU_SRA    = 4'b0111,
        ALU_OR     = 4'b1000,
        ALU_AND    = 4'b1001,
        ALU_COPY_B = 4'b1010
    } alu_op_e;

    // Branch Condition Codes (Matches funct3 for B-type)
    typedef enum logic [2:0] {
        BR_BEQ  = 3'b000,
        BR_BNE  = 3'b001,
        BR_BLT  = 3'b100,
        BR_BGE  = 3'b101,
        BR_BLTU = 3'b110,
        BR_BGEU = 3'b111
    } branch_type_e;

    // Forwarding Multiplexer Select Codes
    typedef enum logic [1:0] {
        FWD_NONE = 2'b00,
        FWD_MEM  = 2'b01,
        FWD_WB   = 2'b10
    } forward_e;

    // Writeback Source Selector
    typedef enum logic [1:0] {
        WB_SEL_ALU = 2'b00, // ALU, LUI, AUIPC, JAL/JALR link, or CSR read data
        WB_SEL_MEM = 2'b01  // Formatted Data Memory Load
    } wb_sel_e;

    // Zicsr Operations (Matches funct3)
    typedef enum logic [2:0] {
        CSR_NONE = 3'b000,
        CSR_RW   = 3'b001,
        CSR_RS   = 3'b010,
        CSR_RC   = 3'b011,
        CSR_RWI  = 3'b101,
        CSR_RSI  = 3'b110,
        CSR_RCI  = 3'b111
    } csr_op_e;

    // Standard Machine-Mode CSR Addresses
    localparam logic [11:0] CSR_MSTATUS   = 12'h300;
    localparam logic [11:0] CSR_MIE       = 12'h304;
    localparam logic [11:0] CSR_MTVEC     = 12'h305;
    localparam logic [11:0] CSR_MSCRATCH  = 12'h340;
    localparam logic [11:0] CSR_MEPC      = 12'h341;
    localparam logic [11:0] CSR_MCAUSE    = 12'h342;
    localparam logic [11:0] CSR_MTVAL     = 12'h343;
    localparam logic [11:0] CSR_MIP       = 12'h344;
    localparam logic [11:0] CSR_MCYCLE    = 12'hB00;
    localparam logic [11:0] CSR_MINSTRET  = 12'hB02;
    localparam logic [11:0] CSR_MCYCLEH   = 12'hB80;
    localparam logic [11:0] CSR_MINSTRETH = 12'hB82;
    localparam logic [11:0] CSR_MVENDORID = 12'hF11;
    localparam logic [11:0] CSR_MARCHID   = 12'hF12;
    localparam logic [11:0] CSR_MIMPID    = 12'hF13;
    localparam logic [11:0] CSR_MHARTID   = 12'hF14;

    // Machine-Mode Trap Causes (mcause)
    localparam logic [31:0] CAUSE_INSTR_MISALIGN = 32'd0;
    localparam logic [31:0] CAUSE_ILLEGAL_INSTR  = 32'd2;
    localparam logic [31:0] CAUSE_BREAKPOINT     = 32'd3;
    localparam logic [31:0] CAUSE_LOAD_MISALIGN  = 32'd4;
    localparam logic [31:0] CAUSE_STORE_MISALIGN = 32'd6;
    localparam logic [31:0] CAUSE_ECALL_M        = 32'd11;
    localparam logic [31:0] CAUSE_TIMER_IRQ_M    = 32'h8000_0007;

endpackage : rv32i_pkg
