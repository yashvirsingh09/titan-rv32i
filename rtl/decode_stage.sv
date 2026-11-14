// ==============================================================================
// Project: Titan-RV32I Core
// Module:  decode_stage
// Standard: IEEE 1800-2012 SystemVerilog
// Description: Full RV32I + Zicsr instruction decoder with strict funct7/funct3
//              validation, illegal instruction trapping, and rs1/rs2 usage flags.
// ==============================================================================

`timescale 1ns / 1ps
import rv32i_pkg::*;

module decode_stage (
    input  logic [31:0]   instr,
    input  logic          id_valid,
    output logic [4:0]    rs1,
    output logic [4:0]    rs2,
    output logic [4:0]    rd,
    output logic [31:0]   imm,
    output alu_op_e       alu_ctrl,
    output logic          alu_src_a,      // 0: rs1_data, 1: pc (AUIPC)
    output logic          alu_src_b,      // 0: rs2_data, 1: imm
    output logic          reg_write,
    output logic          mem_read,
    output logic          mem_write,
    output wb_sel_e       wb_sel,
    output logic          is_branch,
    output logic          is_jal,
    output logic          is_jalr,
    output branch_type_e  branch_type,
    output logic [2:0]    mem_funct3,
    output logic          uses_rs1,
    output logic          uses_rs2,
    // Zicsr & System/Trap decode outputs
    output logic          csr_en,
    output csr_op_e       csr_op,
    output logic [11:0]   csr_addr,
    output logic          is_ecall,
    output logic          is_ebreak,
    output logic          is_mret,
    output logic          illegal_instr
);

    // Pre-extract slices outside always_comb to ensure clean synthesis & 0 simulator warnings
    logic [6:0]  opcode;
    logic [2:0]  funct3;
    logic [6:0]  funct7;
    logic [11:0] sys_imm12;
    logic [31:0] imm_i, imm_s, imm_b, imm_u, imm_j;

    assign opcode     = instr[6:0];
    assign rd         = instr[11:7];
    assign funct3     = instr[14:12];
    assign rs1        = instr[19:15];
    assign rs2        = instr[24:20];
    assign funct7     = instr[31:25];
    assign sys_imm12  = instr[31:20];
    assign csr_addr   = instr[31:20];
    assign mem_funct3 = funct3;

    assign imm_i = {{20{instr[31]}}, instr[31:20]};
    assign imm_s = {{20{instr[31]}}, instr[31:25], instr[11:7]};
    assign imm_b = {{19{instr[31]}}, instr[31], instr[7], instr[30:25], instr[11:8], 1'b0};
    assign imm_u = {instr[31:12], 12'b0};
    assign imm_j = {{11{instr[31]}}, instr[31], instr[19:12], instr[20], instr[30:21], 1'b0};

    always_comb begin
        if (opcode == OPCODE_BRANCH) begin
            branch_type = branch_type_e'(funct3);
        end else begin
            branch_type = BR_BEQ;
        end
    end

    // Immediate Selection
    always_comb begin
        case (opcode)
            OPCODE_OP_IMM,
            OPCODE_LOAD,
            OPCODE_JALR,
            OPCODE_FENCE:  imm = imm_i;
            OPCODE_STORE:  imm = imm_s;
            OPCODE_BRANCH: imm = imm_b;
            OPCODE_LUI,
            OPCODE_AUIPC:  imm = imm_u;
            OPCODE_JAL:    imm = imm_j;
            default:       imm = 32'd0;
        endcase
    end

    // Strict Control Signal & Exception Decoding
    always_comb begin
        alu_ctrl      = ALU_ADD;
        alu_src_a     = 1'b0;
        alu_src_b     = 1'b0;
        reg_write     = 1'b0;
        mem_read      = 1'b0;
        mem_write     = 1'b0;
        wb_sel        = WB_SEL_ALU;
        is_branch     = 1'b0;
        is_jal        = 1'b0;
        is_jalr       = 1'b0;
        uses_rs1      = 1'b0;
        uses_rs2      = 1'b0;
        csr_en        = 1'b0;
        csr_op        = CSR_NONE;
        is_ecall      = 1'b0;
        is_ebreak     = 1'b0;
        is_mret       = 1'b0;
        illegal_instr = 1'b0;

        case (opcode)
            OPCODE_OP: begin
                reg_write = 1'b1;
                alu_src_a = 1'b0;
                alu_src_b = 1'b0;
                wb_sel    = WB_SEL_ALU;
                uses_rs1  = 1'b1;
                uses_rs2  = 1'b1;

                case (funct3)
                    3'b000: begin
                        if (funct7 == 7'b0000000)      alu_ctrl = ALU_ADD;
                        else if (funct7 == 7'b0100000) alu_ctrl = ALU_SUB;
                        else                           illegal_instr = 1'b1;
                    end
                    3'b001: begin
                        if (funct7 == 7'b0000000) alu_ctrl = ALU_SLL;
                        else                      illegal_instr = 1'b1;
                    end
                    3'b010: begin
                        if (funct7 == 7'b0000000) alu_ctrl = ALU_SLT;
                        else                      illegal_instr = 1'b1;
                    end
                    3'b011: begin
                        if (funct7 == 7'b0000000) alu_ctrl = ALU_SLTU;
                        else                      illegal_instr = 1'b1;
                    end
                    3'b100: begin
                        if (funct7 == 7'b0000000) alu_ctrl = ALU_XOR;
                        else                      illegal_instr = 1'b1;
                    end
                    3'b101: begin
                        if (funct7 == 7'b0000000)      alu_ctrl = ALU_SRL;
                        else if (funct7 == 7'b0100000) alu_ctrl = ALU_SRA;
                        else                           illegal_instr = 1'b1;
                    end
                    3'b110: begin
                        if (funct7 == 7'b0000000) alu_ctrl = ALU_OR;
                        else                      illegal_instr = 1'b1;
                    end
                    3'b111: begin
                        if (funct7 == 7'b0000000) alu_ctrl = ALU_AND;
                        else                      illegal_instr = 1'b1;
                    end
                    default: illegal_instr = 1'b1;
                endcase
            end

            OPCODE_OP_IMM: begin
                reg_write = 1'b1;
                alu_src_a = 1'b0;
                alu_src_b = 1'b1;
                wb_sel    = WB_SEL_ALU;
                uses_rs1  = 1'b1;
                uses_rs2  = 1'b0;

                case (funct3)
                    3'b000: alu_ctrl = ALU_ADD;
                    3'b001: begin
                        if (funct7 == 7'b0000000) alu_ctrl = ALU_SLL;
                        else                      illegal_instr = 1'b1;
                    end
                    3'b010: alu_ctrl = ALU_SLT;
                    3'b011: alu_ctrl = ALU_SLTU;
                    3'b100: alu_ctrl = ALU_XOR;
                    3'b101: begin
                        if (funct7 == 7'b0000000)      alu_ctrl = ALU_SRL;
                        else if (funct7 == 7'b0100000) alu_ctrl = ALU_SRA;
                        else                           illegal_instr = 1'b1;
                    end
                    3'b110: alu_ctrl = ALU_OR;
                    3'b111: alu_ctrl = ALU_AND;
                    default: illegal_instr = 1'b1;
                endcase
            end

            OPCODE_LOAD: begin
                reg_write = 1'b1;
                alu_src_a = 1'b0;
                alu_src_b = 1'b1;
                alu_ctrl  = ALU_ADD;
                mem_read  = 1'b1;
                wb_sel    = WB_SEL_MEM;
                uses_rs1  = 1'b1;
                uses_rs2  = 1'b0;
                if ((funct3 == 3'b011) || (funct3 == 3'b110) || (funct3 == 3'b111)) begin
                    illegal_instr = 1'b1;
                end
            end

            OPCODE_STORE: begin
                reg_write = 1'b0;
                alu_src_a = 1'b0;
                alu_src_b = 1'b1;
                alu_ctrl  = ALU_ADD;
                mem_write = 1'b1;
                uses_rs1  = 1'b1;
                uses_rs2  = 1'b1;
                if ((funct3 != 3'b000) && (funct3 != 3'b001) && (funct3 != 3'b010)) begin
                    illegal_instr = 1'b1;
                end
            end

            OPCODE_BRANCH: begin
                reg_write = 1'b0;
                alu_src_a = 1'b0;
                alu_src_b = 1'b0;
                is_branch = 1'b1;
                uses_rs1  = 1'b1;
                uses_rs2  = 1'b1;
                if ((funct3 == 3'b010) || (funct3 == 3'b011)) begin
                    illegal_instr = 1'b1;
                end
            end

            OPCODE_LUI: begin
                reg_write = 1'b1;
                alu_src_a = 1'b0;
                alu_src_b = 1'b1;
                alu_ctrl  = ALU_COPY_B;
                wb_sel    = WB_SEL_ALU;
            end

            OPCODE_AUIPC: begin
                reg_write = 1'b1;
                alu_src_a = 1'b1;
                alu_src_b = 1'b1;
                alu_ctrl  = ALU_ADD;
                wb_sel    = WB_SEL_ALU;
            end

            OPCODE_JAL: begin
                reg_write = 1'b1;
                is_jal    = 1'b1;
                wb_sel    = WB_SEL_ALU;
            end

            OPCODE_JALR: begin
                reg_write = 1'b1;
                alu_src_a = 1'b0;
                alu_src_b = 1'b1;
                alu_ctrl  = ALU_ADD;
                is_jalr   = 1'b1;
                wb_sel    = WB_SEL_ALU;
                uses_rs1  = 1'b1;
                if (funct3 != 3'b000) begin
                    illegal_instr = 1'b1;
                end
            end

            OPCODE_FENCE: begin
                // FENCE (funct3=000) and FENCE.I (funct3=001) behave safely as NOP in-order
                if ((funct3 != 3'b000) && (funct3 != 3'b001)) begin
                    illegal_instr = 1'b1;
                end
            end

            OPCODE_SYSTEM: begin
                case (funct3)
                    3'b000: begin
                        if ((rs1 == 5'd0) && (rd == 5'd0)) begin
                            if (sys_imm12 == 12'h000)      is_ecall  = 1'b1;
                            else if (sys_imm12 == 12'h001) is_ebreak = 1'b1;
                            else if (sys_imm12 == 12'h302) is_mret   = 1'b1;
                            else if (sys_imm12 == 12'h105) begin
                                // WFI: treated safely as NOP
                            end else begin
                                illegal_instr = 1'b1;
                            end
                        end else begin
                            illegal_instr = 1'b1;
                        end
                    end
                    3'b001: begin csr_en = 1'b1; csr_op = CSR_RW;  reg_write = 1'b1; uses_rs1 = 1'b1; end
                    3'b010: begin csr_en = 1'b1; csr_op = CSR_RS;  reg_write = 1'b1; uses_rs1 = 1'b1; end
                    3'b011: begin csr_en = 1'b1; csr_op = CSR_RC;  reg_write = 1'b1; uses_rs1 = 1'b1; end
                    3'b101: begin csr_en = 1'b1; csr_op = CSR_RWI; reg_write = 1'b1; end
                    3'b110: begin csr_en = 1'b1; csr_op = CSR_RSI; reg_write = 1'b1; end
                    3'b111: begin csr_en = 1'b1; csr_op = CSR_RCI; reg_write = 1'b1; end
                    default: illegal_instr = 1'b1;
                endcase
            end

            default: begin
                illegal_instr = 1'b1;
            end
        endcase

        // Ensure flushed/invalid pipeline slots never assert writes or traps
        if (!id_valid || illegal_instr) begin
            reg_write = 1'b0;
            mem_read  = 1'b0;
            mem_write = 1'b0;
            is_branch = 1'b0;
            is_jal    = 1'b0;
            is_jalr   = 1'b0;
            csr_en    = 1'b0;
            is_ecall  = 1'b0;
            is_ebreak = 1'b0;
            is_mret   = 1'b0;
            if (!id_valid) illegal_instr = 1'b0;
        end
    end

endmodule : decode_stage
