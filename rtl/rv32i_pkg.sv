// ==============================================================================
// Project: Titan-RV32I Core
// Module:  rv32i_pkg
// Standard: IEEE 1800-2012 SystemVerilog
// Description: Global definitions, enums, opcode constants, and pipeline types.
// ==============================================================================

package rv32i_pkg;

    // Standard RISC-V 32-bit Architecture Constants
    localparam int XLEN = 32;
    localparam int REG_ADDR_WIDTH = 5;

    // Major RISC-V Opcodes (Inst[6:0])
    typedef enum logic [6:0] {
        OPCODE_OP       = 7'b0110011, // R-Type: add, sub, sll, slt, sltu, xor, srl, sra, or, and
        OPCODE_OP_IMM   = 7'b0010011, // I-Type: addi, slli, slti, sltiu, xori, srli, srai, ori, andi
        OPCODE_LUI      = 7'b0110111, // U-Type: lui
        OPCODE_AUIPC    = 7'b0010111, // U-Type: auipc
        OPCODE_JAL      = 7'b1101111, // J-Type: jal
        OPCODE_JALR     = 7'b1100111, // I-Type: jalr
        OPCODE_BRANCH   = 7'b1100011, // B-Type: beq, bne, blt, bge, bltu, bgeu
        OPCODE_LOAD     = 7'b0000011, // I-Type: lb, lh, lw, lbu, lhu
        OPCODE_STORE    = 7'b0100011, // S-Type: sb, sh, sw
        OPCODE_FENCE    = 7'b0001111, // I-Type: fence, fence.i
        OPCODE_SYSTEM   = 7'b1110011  // E-Break / E-Call / CSR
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
        ALU_COPY_B = 4'b1010  // Passes Operand B straight through (for LUI)
    } alu_op_e;

    // Branch Condition Codes (Matches Funct3 for Branch Instructions)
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
        FWD_NONE = 2'b00, // Use decoded register value from ID/EX register
        FWD_MEM  = 2'b01, // Forward from EX/MEM stage (1 instruction latency)
        FWD_WB   = 2'b10  // Forward from MEM/WB stage (2 instructions latency)
    } forward_e;

    // Writeback Source Selector
    typedef enum logic [1:0] {
        WB_SEL_ALU = 2'b00, // Result from ALU
        WB_SEL_MEM = 2'b01, // Result from Data Memory
        WB_SEL_PC4 = 2'b10  // PC + 4 (for link registers in JAL / JALR)
    } wb_sel_e;

endpackage : rv32i_pkg
