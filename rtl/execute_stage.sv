// ==============================================================================
// Project: Titan-RV32I Core
// Module:  execute_stage
// Standard: IEEE 1800-2012 SystemVerilog
// Description: Execute Stage containing ALU, branch unit, forwarding muxes,
//              synchronous DMem request formatting, Zicsr execution, and
//              precise synchronous exception / interrupt resolution.
// ==============================================================================

`timescale 1ns / 1ps
import rv32i_pkg::*;

module execute_stage (
    // Pipeline control & inputs from ID/EX
    input  logic          global_stall,
    input  logic          ex_valid,
    input  logic [31:0]   ex_pc,
    input  logic [31:0]   ex_instr,
    input  logic [31:0]   ex_rs1_data,
    input  logic [31:0]   ex_rs2_data,
    input  logic [31:0]   ex_imm,
    input  logic [4:0]    ex_rs1,
    input  alu_op_e       ex_alu_ctrl,
    input  logic          ex_alu_src_a,
    input  logic          ex_alu_src_b,
    input  logic          ex_reg_write,
    input  logic          ex_mem_read,
    input  logic          ex_mem_write,
    input  logic [2:0]    ex_mem_funct3,
    input  logic          ex_is_branch,
    input  logic          ex_is_jal,
    input  logic          ex_is_jalr,
    input  branch_type_e  ex_branch_type,
    // Zicsr & Trap inputs
    input  logic          ex_csr_en,
    input  csr_op_e       ex_csr_op,
    input  logic          ex_is_ecall,
    input  logic          ex_is_ebreak,
    input  logic          ex_is_mret,
    input  logic          ex_illegal_instr,
    // Forwarding inputs
    input  forward_e      forward_a,
    input  forward_e      forward_b,
    input  logic [31:0]   ex_mem_alu_result,
    input  logic [31:0]   mem_wb_result,
    // CSR interface
    input  logic [31:0]   csr_rdata,
    input  logic          csr_illegal,
    input  logic [31:0]   trap_vector,
    input  logic [31:0]   mepc_out,
    input  logic          irq_pending,
    output logic [31:0]   csr_wdata,
    output logic          csr_write_intent,
    // Outputs to EX/MEM & Fetch/Hazard
    output logic [31:0]   ex_result_out,
    output logic [31:0]   ex_alu_addr,
    output logic          ex_commit_valid,
    output logic          ex_commit_reg_write,
    output logic          ex_commit_mem_read,
    output logic          redirect_taken,
    output logic [31:0]   redirect_target,
    output logic          trap_taken,
    output logic [31:0]   trap_cause,
    output logic [31:0]   trap_tval,
    output logic          mret_taken,
    // Synchronous Data Memory Request (issued in EX, read valid in MEM)
    output logic [31:0]   dmem_addr,
    output logic [31:0]   dmem_wdata,
    output logic [3:0]    dmem_wstrb,
    output logic          dmem_en,
    output logic          dmem_wen
);

    logic [31:0] fwd_op_a;
    logic [31:0] fwd_op_b;
    logic [31:0] alu_in_a;
    logic [31:0] alu_in_b;
    logic [31:0] alu_raw_result;
    logic        alu_zero;
    logic        raw_branch_taken;
    logic [31:0] branch_target;
    logic [31:0] pc_plus_4;

    // 1. Forwarding Multiplexers
    always_comb begin
        case (forward_a)
            FWD_MEM: fwd_op_a = ex_mem_alu_result;
            FWD_WB:  fwd_op_a = mem_wb_result;
            default: fwd_op_a = ex_rs1_data;
        endcase
    end

    always_comb begin
        case (forward_b)
            FWD_MEM: fwd_op_b = ex_mem_alu_result;
            FWD_WB:  fwd_op_b = mem_wb_result;
            default: fwd_op_b = ex_rs2_data;
        endcase
    end

    // 2. ALU & Branch Evaluator
    assign alu_in_a  = ex_alu_src_a ? ex_pc  : fwd_op_a;
    assign alu_in_b  = ex_alu_src_b ? ex_imm : fwd_op_b;
    assign pc_plus_4 = ex_pc + 32'd4;

    alu u_alu (
        .alu_op_a   (alu_in_a),
        .alu_op_b   (alu_in_b),
        .alu_ctrl   (ex_alu_ctrl),
        .alu_result (alu_raw_result),
        .alu_zero   (alu_zero)
    );

    assign ex_alu_addr = alu_raw_result;

    branch_unit u_branch_unit (
        .op_a         (fwd_op_a),
        .op_b         (fwd_op_b),
        .branch_type  (ex_branch_type),
        .is_branch    (ex_is_branch),
        .is_jal       (ex_is_jal),
        .is_jalr      (ex_is_jalr),
        .branch_taken (raw_branch_taken)
    );

    always_comb begin
        if (ex_is_jalr) begin
            branch_target = (fwd_op_a + ex_imm) & ~32'd1;
        end else begin
            branch_target = ex_pc + ex_imm;
        end
    end

    // 3. Zicsr Write Data & Write Intent
    logic csr_is_imm;
    assign csr_is_imm       = (ex_csr_op == CSR_RWI) || (ex_csr_op == CSR_RSI) || (ex_csr_op == CSR_RCI);
    assign csr_wdata        = csr_is_imm ? {27'd0, ex_rs1} : fwd_op_a;
    assign csr_write_intent = (ex_csr_op == CSR_RW) || (ex_csr_op == CSR_RWI) || (ex_rs1 != 5'd0);

    // 4. Alignment & Trap Detection (Precise Exceptions in EX Stage)
    logic [1:0] byte_offset;
    logic [7:0] store_byte;
    logic [15:0] store_half;
    logic       half_misaligned;
    logic       word_misaligned;
    logic       load_misaligned;
    logic       store_misaligned;
    logic       instr_misaligned;

    assign byte_offset      = alu_raw_result[1:0];
    assign store_byte       = fwd_op_b[7:0];
    assign store_half       = fwd_op_b[15:0];
    assign half_misaligned  = ((ex_mem_funct3 == 3'b001) || (ex_mem_funct3 == 3'b101)) && (byte_offset[0] != 1'b0);
    assign word_misaligned  = (ex_mem_funct3 == 3'b010) && (byte_offset != 2'b00);
    assign load_misaligned  = ex_valid && ex_mem_read  && (half_misaligned || word_misaligned);
    assign store_misaligned = ex_valid && ex_mem_write && (half_misaligned || word_misaligned);
    assign instr_misaligned = ex_valid && raw_branch_taken && (branch_target[1:0] != 2'b00);

    always_comb begin
        trap_taken = 1'b0;
        trap_cause = 32'd0;
        trap_tval  = 32'd0;

        if (ex_valid) begin
            if (irq_pending) begin
                trap_taken = 1'b1;
                trap_cause = CAUSE_TIMER_IRQ_M;
                trap_tval  = 32'd0;
            end else if (ex_illegal_instr || csr_illegal) begin
                trap_taken = 1'b1;
                trap_cause = CAUSE_ILLEGAL_INSTR;
                trap_tval  = ex_instr;
            end else if (ex_is_ecall) begin
                trap_taken = 1'b1;
                trap_cause = CAUSE_ECALL_M;
                trap_tval  = 32'd0;
            end else if (ex_is_ebreak) begin
                trap_taken = 1'b1;
                trap_cause = CAUSE_BREAKPOINT;
                trap_tval  = ex_pc;
            end else if (instr_misaligned) begin
                trap_taken = 1'b1;
                trap_cause = CAUSE_INSTR_MISALIGN;
                trap_tval  = branch_target;
            end else if (load_misaligned) begin
                trap_taken = 1'b1;
                trap_cause = CAUSE_LOAD_MISALIGN;
                trap_tval  = alu_raw_result;
            end else if (store_misaligned) begin
                trap_taken = 1'b1;
                trap_cause = CAUSE_STORE_MISALIGN;
                trap_tval  = alu_raw_result;
            end
        end
    end

    assign mret_taken = ex_valid && !trap_taken && ex_is_mret;

    // Trapping instructions never commit state or memory writes
    assign ex_commit_valid     = ex_valid && !trap_taken;
    assign ex_commit_reg_write = ex_commit_valid && ex_reg_write;
    assign ex_commit_mem_read  = ex_commit_valid && ex_mem_read;

    // 5. Redirect Arbitration
    assign redirect_taken = ex_valid && (trap_taken || mret_taken || raw_branch_taken);

    always_comb begin
        if (trap_taken) begin
            redirect_target = trap_vector;
        end else if (mret_taken) begin
            redirect_target = mepc_out;
        end else begin
            redirect_target = branch_target;
        end
    end

    // 6. Unified Execution Result (available immediately for EX/MEM forwarding!)
    always_comb begin
        if (ex_csr_en) begin
            ex_result_out = csr_rdata;
        end else if (ex_is_jal || ex_is_jalr) begin
            ex_result_out = pc_plus_4;
        end else begin
            ex_result_out = alu_raw_result;
        end
    end

    // 7. Synchronous Data Memory / MMIO Request Generation (Issued in EX)
    logic byte_off_hi;
    assign byte_off_hi = byte_offset[1];
    assign dmem_addr   = {alu_raw_result[31:2], 2'b00};
    assign dmem_en     = !global_stall && ex_commit_valid && (ex_mem_read || ex_mem_write);
    assign dmem_wen    = !global_stall && ex_commit_valid && ex_mem_write;

    always_comb begin
        dmem_wdata = 32'd0;
        dmem_wstrb = 4'b0000;

        if (ex_commit_valid && ex_mem_write) begin
            case (ex_mem_funct3)
                3'b000: begin // SB
                    case (byte_offset)
                        2'b00: begin dmem_wdata = {24'd0, store_byte};        dmem_wstrb = 4'b0001; end
                        2'b01: begin dmem_wdata = {16'd0, store_byte, 8'd0};  dmem_wstrb = 4'b0010; end
                        2'b10: begin dmem_wdata = {8'd0,  store_byte, 16'd0}; dmem_wstrb = 4'b0100; end
                        2'b11: begin dmem_wdata = {store_byte, 24'd0};        dmem_wstrb = 4'b1000; end
                    endcase
                end
                3'b001: begin // SH
                    if (byte_off_hi == 1'b0) begin
                        dmem_wdata = {16'd0, store_half};
                        dmem_wstrb = 4'b0011;
                    end else begin
                        dmem_wdata = {store_half, 16'd0};
                        dmem_wstrb = 4'b1100;
                    end
                end
                3'b010: begin // SW
                    dmem_wdata = fwd_op_b;
                    dmem_wstrb = 4'b1111;
                end
                default: begin
                    dmem_wdata = fwd_op_b;
                    dmem_wstrb = 4'b0000;
                end
            endcase
        end
    end

endmodule : execute_stage
