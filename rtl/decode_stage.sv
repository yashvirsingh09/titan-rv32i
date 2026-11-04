// ==============================================================================
// Project: Titan-RV32I Core
// Module:  decode_stage
// Standard: IEEE 1800-2012 SystemVerilog
// Description: Decodes RISC-V instructions into control signals, immediate values,
//              and explicit source register usage flags (uses_rs1, uses_rs2).
// ==============================================================================

`timescale 1ns / 1ps
import rv32i_pkg::*;

module decode_stage (
    input  logic [31:0]   instr,
    output logic [4:0]    rs1,
    output logic [4:0]    rs2,
    output logic [4:0]    rd,
    output logic [31:0]   imm,
    output alu_op_e       alu_ctrl,
    output logic          alu_src_a,  // 0: rs1_data, 1: pc (for AUIPC)
    output logic          alu_src_b,  // 0: rs2_data, 1: imm
    output logic          reg_write,
    output logic          mem_read,
    output logic          mem_write,
    output wb_sel_e       wb_sel,
    output logic          is_branch,
    output logic          is_jal,
    output logic          is_jalr,
    output branch_type_e  branch_type,
    output logic [2:0]    mem_funct3,
    output logic          uses_rs1,   // High if instruction actually reads rs1
    output logic          uses_rs2    // High if instruction actually reads rs2
);

    logic [6:0] opcode;
    logic [2:0] funct3;
    logic [6:0] funct7;

    assign opcode      = instr[6:0];
    assign rd          = instr[11:7];
    assign funct3      = instr[14:12];
    assign rs1         = instr[19:15];
    assign rs2         = instr[24:20];
    assign funct7      = instr[31:25];
    assign mem_funct3  = funct3;

    always_comb begin
        if (opcode == OPCODE_BRANCH) begin
            branch_type = branch_type_e'(funct3);
        end else begin
            branch_type = BR_BEQ;
        end
    end

    // ==========================================================================
    // Immediate Generation (I, S, B, U, J formats)
    // ==========================================================================
    always_comb begin
        case (opcode)
            OPCODE_OP_IMM,
            OPCODE_LOAD,
            OPCODE_JALR,
            OPCODE_FENCE: begin
                imm = {{20{instr[31]}}, instr[31:20]};
            end

            OPCODE_STORE: begin
                imm = {{20{instr[31]}}, instr[31:25], instr[11:7]};
            end

            OPCODE_BRANCH: begin
                imm = {{19{instr[31]}}, instr[31], instr[7], instr[30:25], instr[11:8], 1'b0};
            end

            OPCODE_LUI,
            OPCODE_AUIPC: begin
                imm = {instr[31:12], 12'b0};
            end

            OPCODE_JAL: begin
                imm = {{11{instr[31]}}, instr[31], instr[19:12], instr[20], instr[30:21], 1'b0};
            end

            default: begin
                imm = 32'd0;
            end
        endcase
    end

    // ==========================================================================
    // Control Signal Decoding & Register Usage Flags
    // ==========================================================================
    always_comb begin
        // Safe default assignments
        alu_ctrl   = ALU_ADD;
        alu_src_a  = 1'b0;
        alu_src_b  = 1'b0;
        reg_write  = 1'b0;
        mem_read   = 1'b0;
        mem_write  = 1'b0;
        wb_sel     = WB_SEL_ALU;
        is_branch  = 1'b0;
        is_jal     = 1'b0;
        is_jalr    = 1'b0;
        uses_rs1   = 1'b0;
        uses_rs2   = 1'b0;

        case (opcode)
            OPCODE_OP: begin // R-type Arithmetic (uses rs1 and rs2)
                reg_write = 1'b1;
                alu_src_a = 1'b0;
                alu_src_b = 1'b0;
                wb_sel    = WB_SEL_ALU;
                uses_rs1  = 1'b1;
                uses_rs2  = 1'b1;

                case (funct3)
                    3'b000:  begin
                        if (funct7[5]) alu_ctrl = ALU_SUB;
                        else           alu_ctrl = ALU_ADD;
                    end
                    3'b001:  alu_ctrl = ALU_SLL;
                    3'b010:  alu_ctrl = ALU_SLT;
                    3'b011:  alu_ctrl = ALU_SLTU;
                    3'b100:  alu_ctrl = ALU_XOR;
                    3'b101:  begin
                        if (funct7[5]) alu_ctrl = ALU_SRA;
                        else           alu_ctrl = ALU_SRL;
                    end
                    3'b110:  alu_ctrl = ALU_OR;
                    3'b111:  alu_ctrl = ALU_AND;
                    default: alu_ctrl = ALU_ADD;
                endcase
            end

            OPCODE_OP_IMM: begin // I-type Arithmetic (uses rs1 only)
                reg_write = 1'b1;
                alu_src_a = 1'b0;
                alu_src_b = 1'b1;
                wb_sel    = WB_SEL_ALU;
                uses_rs1  = 1'b1;
                uses_rs2  = 1'b0;

                case (funct3)
                    3'b000:  alu_ctrl = ALU_ADD;
                    3'b001:  alu_ctrl = ALU_SLL;
                    3'b010:  alu_ctrl = ALU_SLT;
                    3'b011:  alu_ctrl = ALU_SLTU;
                    3'b100:  alu_ctrl = ALU_XOR;
                    3'b101:  begin
                        if (funct7[5]) alu_ctrl = ALU_SRA;
                        else           alu_ctrl = ALU_SRL;
                    end
                    3'b110:  alu_ctrl = ALU_OR;
                    3'b111:  alu_ctrl = ALU_AND;
                    default: alu_ctrl = ALU_ADD;
                endcase
            end

            OPCODE_LOAD: begin // Load (uses rs1 for base address)
                reg_write = 1'b1;
                alu_src_a = 1'b0;
                alu_src_b = 1'b1;
                alu_ctrl  = ALU_ADD;
                mem_read  = 1'b1;
                wb_sel    = WB_SEL_MEM;
                uses_rs1  = 1'b1;
                uses_rs2  = 1'b0;
            end

            OPCODE_STORE: begin // Store (uses rs1 for address, rs2 for data)
                reg_write = 1'b0;
                alu_src_a = 1'b0;
                alu_src_b = 1'b1;
                alu_ctrl  = ALU_ADD;
                mem_write = 1'b1;
                uses_rs1  = 1'b1;
                uses_rs2  = 1'b1;
            end

            OPCODE_BRANCH: begin // Conditional Branch (uses rs1 and rs2)
                reg_write = 1'b0;
                alu_src_a = 1'b0;
                alu_src_b = 1'b0;
                is_branch = 1'b1;
                uses_rs1  = 1'b1;
                uses_rs2  = 1'b1;
            end

            OPCODE_LUI: begin // Load Upper Immediate (uses NO source registers)
                reg_write = 1'b1;
                alu_src_a = 1'b0;
                alu_src_b = 1'b1;
                alu_ctrl  = ALU_COPY_B;
                wb_sel    = WB_SEL_ALU;
                uses_rs1  = 1'b0;
                uses_rs2  = 1'b0;
            end

            OPCODE_AUIPC: begin // Add Upper Immediate to PC (uses NO source registers)
                reg_write = 1'b1;
                alu_src_a = 1'b1;
                alu_src_b = 1'b1;
                alu_ctrl  = ALU_ADD;
                wb_sel    = WB_SEL_ALU;
                uses_rs1  = 1'b0;
                uses_rs2  = 1'b0;
            end

            OPCODE_JAL: begin // Jump and Link (uses NO source registers)
                reg_write = 1'b1;
                is_jal    = 1'b1;
                wb_sel    = WB_SEL_PC4;
                uses_rs1  = 1'b0;
                uses_rs2  = 1'b0;
            end

            OPCODE_JALR: begin // Jump and Link Register (uses rs1)
                reg_write = 1'b1;
                alu_src_a = 1'b0;
                alu_src_b = 1'b1;
                alu_ctrl  = ALU_ADD;
                is_jalr   = 1'b1;
                wb_sel    = WB_SEL_PC4;
                uses_rs1  = 1'b1;
                uses_rs2  = 1'b0;
            end

            OPCODE_FENCE: begin // Memory Ordering Fence (treated as NOP in single-issue in-order core)
                reg_write = 1'b0;
                alu_src_a = 1'b0;
                alu_src_b = 1'b0;
                mem_read  = 1'b0;
                mem_write = 1'b0;
                uses_rs1  = 1'b0;
                uses_rs2  = 1'b0;
            end

            OPCODE_SYSTEM: begin // System Environment Call / Break (treated as NOP)
                reg_write = 1'b0;
                alu_src_a = 1'b0;
                alu_src_b = 1'b0;
                mem_read  = 1'b0;
                mem_write = 1'b0;
                uses_rs1  = 1'b0;
                uses_rs2  = 1'b0;
            end

            default: begin
                // Invalid / NOP
            end
        endcase
    end

endmodule : decode_stage