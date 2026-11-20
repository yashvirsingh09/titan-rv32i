// ==============================================================================
// Project: Titan-RV32I Core
// Module:  rv32i_core
// Standard: IEEE 1800-2012 SystemVerilog
// Description: Top-Level 5-Stage Pipelined RV32I + Zicsr Processor Core with
//              synchronous 1-cycle memory timing, stallable bus backpressure,
//              RAW forwarding, load-use interlocks, and M-mode trap handling.
// ==============================================================================

`timescale 1ns / 1ps
import rv32i_pkg::*;

module rv32i_core (
    input  logic        clk,
    input  logic        rst_n,

    // Synchronous Instruction Memory Interface (1-cycle read latency, stallable)
    output logic [31:0] imem_addr,
    output logic        imem_en,
    input  logic [31:0] imem_rdata,
    input  logic        imem_stall,

    // Synchronous Data Memory / MMIO Interface (1-cycle read latency, stallable)
    output logic [31:0] dmem_addr,
    output logic [31:0] dmem_wdata,
    output logic [3:0]  dmem_wstrb,
    output logic        dmem_en,
    output logic        dmem_wen,
    input  logic [31:0] dmem_rdata,
    input  logic        dmem_stall,

    // Machine Timer Interrupt Input (from CLINT)
    input  logic        timer_irq,

    // Verification & Retirement Debug Tap
    output logic        debug_wb_valid,
    output logic [31:0] debug_wb_pc,
    output logic [4:0]  debug_wb_rd,
    output logic [31:0] debug_wb_data,
    output logic        debug_wb_wen,
    output logic        debug_trap_taken,
    output logic [31:0] debug_trap_pc,
    output logic [31:0] debug_trap_cause
);

    // ==========================================================================
    // Internal Interconnect Signals
    // ==========================================================================
    logic        global_stall;
    assign global_stall = imem_stall || dmem_stall;

    // Hazard & Redirect Signals
    logic        pc_stall;
    logic        if_id_stall;
    logic        if_id_flush;
    logic        id_ex_flush;
    logic        redirect_taken;
    logic [31:0] redirect_target;

    // Forwarding Signals
    forward_e    forward_a;
    forward_e    forward_b;

    // Fetch Stage (IF)
    logic [31:0] if_pc;

    // Decode Stage (ID)
    logic        id_valid;
    logic [31:0] id_pc;
    logic [31:0] id_instr;
    logic [4:0]  id_rs1;
    logic [4:0]  id_rs2;
    logic [4:0]  id_rd;
    logic [31:0] id_rs1_data;
    logic [31:0] id_rs2_data;
    logic [31:0] id_imm;
    alu_op_e     id_alu_ctrl;
    logic        id_alu_src_a;
    logic        id_alu_src_b;
    logic        id_reg_write;
    logic        id_mem_read;
    logic        id_mem_write;
    wb_sel_e     id_wb_sel;
    logic        id_is_branch;
    logic        id_is_jal;
    logic        id_is_jalr;
    branch_type_e id_branch_type;
    logic [2:0]  id_mem_funct3;
    logic        id_uses_rs1;
    logic        id_uses_rs2;
    logic        id_csr_en;
    csr_op_e     id_csr_op;
    logic [11:0] id_csr_addr;
    logic        id_is_ecall;
    logic        id_is_ebreak;
    logic        id_is_mret;
    logic        id_illegal_instr;

    // Execute Stage (EX)
    logic        ex_valid;
    logic [31:0] ex_pc;
    logic [31:0] ex_instr;
    logic [31:0] ex_rs1_data;
    logic [31:0] ex_rs2_data;
    logic [31:0] ex_imm;
    logic [4:0]  ex_rs1;
    logic [4:0]  ex_rs2;
    logic [4:0]  ex_rd;
    alu_op_e     ex_alu_ctrl;
    logic        ex_alu_src_a;
    logic        ex_alu_src_b;
    logic        ex_reg_write;
    logic        ex_mem_read;
    logic        ex_mem_write;
    wb_sel_e     ex_wb_sel;
    logic        ex_is_branch;
    logic        ex_is_jal;
    logic        ex_is_jalr;
    branch_type_e ex_branch_type;
    logic [2:0]  ex_mem_funct3;
    logic        ex_csr_en;
    csr_op_e     ex_csr_op;
    logic [11:0] ex_csr_addr;
    logic        ex_is_ecall;
    logic        ex_is_ebreak;
    logic        ex_is_mret;
    logic        ex_illegal_instr;

    logic [31:0] ex_result_out;
    logic [31:0] ex_alu_addr;
    logic        ex_commit_valid;
    logic        ex_commit_reg_write;
    logic        ex_commit_mem_read;

    // CSR & Trap Signals
    logic [31:0] csr_wdata;
    logic        csr_write_intent;
    logic [31:0] csr_rdata;
    logic        csr_illegal;
    logic [31:0] trap_vector;
    logic [31:0] mepc_out;
    logic        irq_pending;
    logic        trap_taken;
    logic [31:0] trap_cause;
    logic [31:0] trap_tval;
    logic        mret_taken;

    // Memory Stage (MEM)
    logic        mem_valid;
    logic [31:0] mem_pc;
    logic [31:0] mem_result;
    logic [1:0]  mem_byte_offset;
    logic [4:0]  mem_rd;
    logic        mem_reg_write;
    logic        mem_mem_read;
    wb_sel_e     mem_wb_sel;
    logic [2:0]  mem_mem_funct3;
    logic [31:0] mem_load_data;

    // Writeback Stage (WB)
    logic        wb_valid;
    logic [31:0] wb_pc;
    logic [31:0] wb_result;
    logic [31:0] wb_load_data;
    logic [4:0]  wb_rd;
    logic        wb_reg_write;
    wb_sel_e     wb_wb_sel;
    logic [31:0] final_wb_data;

    // ==========================================================================
    // Stage 1: Instruction Fetch (IF)
    // ==========================================================================
    fetch_stage u_fetch_stage (
        .clk             (clk),
        .rst_n           (rst_n),
        .global_stall    (global_stall),
        .pc_stall        (pc_stall),
        .redirect_taken  (redirect_taken),
        .redirect_target (redirect_target),
        .pc              (if_pc),
        .imem_addr       (imem_addr),
        .imem_en         (imem_en)
    );

    if_id_reg u_if_id_reg (
        .clk          (clk),
        .rst_n        (rst_n),
        .global_stall (global_stall),
        .stall        (if_id_stall),
        .flush        (if_id_flush),
        .if_pc        (if_pc),
        .imem_rdata   (imem_rdata),
        .id_pc        (id_pc),
        .id_instr     (id_instr),
        .id_valid     (id_valid)
    );

    // ==========================================================================
    // Stage 2: Instruction Decode (ID)
    // ==========================================================================
    decode_stage u_decode_stage (
        .instr         (id_instr),
        .id_valid      (id_valid),
        .rs1           (id_rs1),
        .rs2           (id_rs2),
        .rd            (id_rd),
        .imm           (id_imm),
        .alu_ctrl      (id_alu_ctrl),
        .alu_src_a     (id_alu_src_a),
        .alu_src_b     (id_alu_src_b),
        .reg_write     (id_reg_write),
        .mem_read      (id_mem_read),
        .mem_write     (id_mem_write),
        .wb_sel        (id_wb_sel),
        .is_branch     (id_is_branch),
        .is_jal        (id_is_jal),
        .is_jalr       (id_is_jalr),
        .branch_type   (id_branch_type),
        .mem_funct3    (id_mem_funct3),
        .uses_rs1      (id_uses_rs1),
        .uses_rs2      (id_uses_rs2),
        .csr_en        (id_csr_en),
        .csr_op        (id_csr_op),
        .csr_addr      (id_csr_addr),
        .is_ecall      (id_is_ecall),
        .is_ebreak     (id_is_ebreak),
        .is_mret       (id_is_mret),
        .illegal_instr (id_illegal_instr)
    );

    reg_file u_reg_file (
        .clk    (clk),
        .rst_n  (rst_n),
        .raddr1 (id_rs1),
        .rdata1 (id_rs1_data),
        .raddr2 (id_rs2),
        .rdata2 (id_rs2_data),
        .wen    (wb_valid && wb_reg_write && !global_stall),
        .waddr  (wb_rd),
        .wdata  (final_wb_data)
    );

    id_ex_reg u_id_ex_reg (
        .clk              (clk),
        .rst_n            (rst_n),
        .global_stall     (global_stall),
        .flush            (id_ex_flush),
        .id_valid         (id_valid),
        .id_pc            (id_pc),
        .id_instr         (id_instr),
        .id_rs1_data      (id_rs1_data),
        .id_rs2_data      (id_rs2_data),
        .id_imm           (id_imm),
        .id_rs1           (id_rs1),
        .id_rs2           (id_rs2),
        .id_rd            (id_rd),
        .id_alu_ctrl      (id_alu_ctrl),
        .id_alu_src_a     (id_alu_src_a),
        .id_alu_src_b     (id_alu_src_b),
        .id_reg_write     (id_reg_write),
        .id_mem_read      (id_mem_read),
        .id_mem_write     (id_mem_write),
        .id_wb_sel        (id_wb_sel),
        .id_is_branch     (id_is_branch),
        .id_is_jal        (id_is_jal),
        .id_is_jalr       (id_is_jalr),
        .id_branch_type   (id_branch_type),
        .id_mem_funct3    (id_mem_funct3),
        .id_csr_en        (id_csr_en),
        .id_csr_op        (id_csr_op),
        .id_csr_addr      (id_csr_addr),
        .id_is_ecall      (id_is_ecall),
        .id_is_ebreak     (id_is_ebreak),
        .id_is_mret       (id_is_mret),
        .id_illegal_instr (id_illegal_instr),
        .ex_valid         (ex_valid),
        .ex_pc            (ex_pc),
        .ex_instr         (ex_instr),
        .ex_rs1_data      (ex_rs1_data),
        .ex_rs2_data      (ex_rs2_data),
        .ex_imm           (ex_imm),
        .ex_rs1           (ex_rs1),
        .ex_rs2           (ex_rs2),
        .ex_rd            (ex_rd),
        .ex_alu_ctrl      (ex_alu_ctrl),
        .ex_alu_src_a     (ex_alu_src_a),
        .ex_alu_src_b     (ex_alu_src_b),
        .ex_reg_write     (ex_reg_write),
        .ex_mem_read      (ex_mem_read),
        .ex_mem_write     (ex_mem_write),
        .ex_wb_sel        (ex_wb_sel),
        .ex_is_branch     (ex_is_branch),
        .ex_is_jal        (ex_is_jal),
        .ex_is_jalr       (ex_is_jalr),
        .ex_branch_type   (ex_branch_type),
        .ex_mem_funct3    (ex_mem_funct3),
        .ex_csr_en        (ex_csr_en),
        .ex_csr_op        (ex_csr_op),
        .ex_csr_addr      (ex_csr_addr),
        .ex_is_ecall      (ex_is_ecall),
        .ex_is_ebreak     (ex_is_ebreak),
        .ex_is_mret       (ex_is_mret),
        .ex_illegal_instr (ex_illegal_instr)
    );

    // ==========================================================================
    // Stage 3: Execute (EX) & Machine-Mode CSR / Trap Unit
    // ==========================================================================
    csr_unit u_csr_unit (
        .clk              (clk),
        .rst_n            (rst_n),
        .global_stall     (global_stall),
        .ex_valid         (ex_valid),
        .ex_pc            (ex_pc),
        .csr_en           (ex_csr_en),
        .csr_op           (ex_csr_op),
        .csr_addr         (ex_csr_addr),
        .csr_wdata        (csr_wdata),
        .csr_write_intent (csr_write_intent),
        .trap_taken       (trap_taken),
        .trap_cause       (trap_cause),
        .trap_tval        (trap_tval),
        .mret_taken       (mret_taken),
        .wb_retired       (wb_valid && !global_stall),
        .timer_irq        (timer_irq),
        .csr_rdata        (csr_rdata),
        .csr_illegal      (csr_illegal),
        .trap_vector      (trap_vector),
        .mepc_out         (mepc_out),
        .irq_pending      (irq_pending)
    );

    execute_stage u_execute_stage (
        .global_stall        (global_stall),
        .ex_valid            (ex_valid),
        .ex_pc               (ex_pc),
        .ex_instr            (ex_instr),
        .ex_rs1_data         (ex_rs1_data),
        .ex_rs2_data         (ex_rs2_data),
        .ex_imm              (ex_imm),
        .ex_rs1              (ex_rs1),
        .ex_alu_ctrl         (ex_alu_ctrl),
        .ex_alu_src_a        (ex_alu_src_a),
        .ex_alu_src_b        (ex_alu_src_b),
        .ex_reg_write        (ex_reg_write),
        .ex_mem_read         (ex_mem_read),
        .ex_mem_write        (ex_mem_write),
        .ex_mem_funct3       (ex_mem_funct3),
        .ex_is_branch        (ex_is_branch),
        .ex_is_jal           (ex_is_jal),
        .ex_is_jalr          (ex_is_jalr),
        .ex_branch_type      (ex_branch_type),
        .ex_csr_en           (ex_csr_en),
        .ex_csr_op           (ex_csr_op),
        .ex_is_ecall         (ex_is_ecall),
        .ex_is_ebreak        (ex_is_ebreak),
        .ex_is_mret          (ex_is_mret),
        .ex_illegal_instr    (ex_illegal_instr),
        .forward_a           (forward_a),
        .forward_b           (forward_b),
        .ex_mem_alu_result   (mem_result),
        .mem_wb_result       (final_wb_data),
        .csr_rdata           (csr_rdata),
        .csr_illegal         (csr_illegal),
        .trap_vector         (trap_vector),
        .mepc_out            (mepc_out),
        .irq_pending         (irq_pending),
        .csr_wdata           (csr_wdata),
        .csr_write_intent    (csr_write_intent),
        .ex_result_out       (ex_result_out),
        .ex_alu_addr         (ex_alu_addr),
        .ex_commit_valid     (ex_commit_valid),
        .ex_commit_reg_write (ex_commit_reg_write),
        .ex_commit_mem_read  (ex_commit_mem_read),
        .redirect_taken      (redirect_taken),
        .redirect_target     (redirect_target),
        .trap_taken          (trap_taken),
        .trap_cause          (trap_cause),
        .trap_tval           (trap_tval),
        .mret_taken          (mret_taken),
        .dmem_addr           (dmem_addr),
        .dmem_wdata          (dmem_wdata),
        .dmem_wstrb          (dmem_wstrb),
        .dmem_en             (dmem_en),
        .dmem_wen            (dmem_wen)
    );

    ex_mem_reg u_ex_mem_reg (
        .clk             (clk),
        .rst_n           (rst_n),
        .global_stall    (global_stall),
        .ex_valid        (ex_commit_valid),
        .ex_pc           (ex_pc),
        .ex_result       (ex_result_out),
        .ex_byte_offset  (ex_alu_addr[1:0]),
        .ex_rd           (ex_rd),
        .ex_reg_write    (ex_commit_reg_write),
        .ex_mem_read     (ex_commit_mem_read),
        .ex_wb_sel       (ex_wb_sel),
        .ex_mem_funct3   (ex_mem_funct3),
        .mem_valid       (mem_valid),
        .mem_pc          (mem_pc),
        .mem_result      (mem_result),
        .mem_byte_offset (mem_byte_offset),
        .mem_rd          (mem_rd),
        .mem_reg_write   (mem_reg_write),
        .mem_mem_read    (mem_mem_read),
        .mem_wb_sel      (mem_wb_sel),
        .mem_mem_funct3  (mem_mem_funct3)
    );

    // ==========================================================================
    // Stage 4: Memory Formatting (MEM)
    // ==========================================================================
    memory_stage u_memory_stage (
        .mem_byte_offset (mem_byte_offset),
        .mem_funct3      (mem_mem_funct3),
        .dmem_rdata      (dmem_rdata),
        .mem_load_data   (mem_load_data)
    );

    mem_wb_reg u_mem_wb_reg (
        .clk           (clk),
        .rst_n         (rst_n),
        .global_stall  (global_stall),
        .mem_valid     (mem_valid),
        .mem_pc        (mem_pc),
        .mem_result    (mem_result),
        .mem_load_data (mem_load_data),
        .mem_rd        (mem_rd),
        .mem_reg_write (mem_reg_write),
        .mem_wb_sel    (mem_wb_sel),
        .wb_valid      (wb_valid),
        .wb_pc         (wb_pc),
        .wb_result     (wb_result),
        .wb_load_data  (wb_load_data),
        .wb_rd         (wb_rd),
        .wb_reg_write  (wb_reg_write),
        .wb_wb_sel     (wb_wb_sel)
    );

    // ==========================================================================
    // Stage 5: Writeback (WB)
    // ==========================================================================
    writeback_stage u_writeback_stage (
        .wb_result     (wb_result),
        .wb_load_data  (wb_load_data),
        .wb_wb_sel     (wb_wb_sel),
        .final_wb_data (final_wb_data)
    );

    // ==========================================================================
    // Hazard & Forwarding Control
    // ==========================================================================
    hazard_unit u_hazard_unit (
        .if_id_rs1      (id_rs1),
        .if_id_rs2      (id_rs2),
        .if_id_uses_rs1 (id_uses_rs1),
        .if_id_uses_rs2 (id_uses_rs2),
        .id_ex_valid    (ex_valid),
        .id_ex_rd       (ex_rd),
        .id_ex_mem_read (ex_mem_read),
        .redirect_taken (redirect_taken),
        .pc_stall       (pc_stall),
        .if_id_stall    (if_id_stall),
        .if_id_flush    (if_id_flush),
        .id_ex_flush    (id_ex_flush)
    );

    forwarding_unit u_forwarding_unit (
        .id_ex_rs1        (ex_rs1),
        .id_ex_rs2        (ex_rs2),
        .ex_mem_rd        (mem_rd),
        .ex_mem_reg_write (mem_reg_write),
        .ex_mem_mem_read  (mem_mem_read),
        .mem_wb_rd        (wb_rd),
        .mem_wb_reg_write (wb_reg_write),
        .forward_a        (forward_a),
        .forward_b        (forward_b)
    );

    // ==========================================================================
    // Verification / Debug Taps
    // ==========================================================================
    assign debug_wb_valid   = wb_valid && !global_stall;
    assign debug_wb_pc      = wb_pc;
    assign debug_wb_rd      = wb_rd;
    assign debug_wb_data    = final_wb_data;
    assign debug_wb_wen     = wb_valid && wb_reg_write && !global_stall;
    assign debug_trap_taken = trap_taken && !global_stall;
    assign debug_trap_pc    = ex_pc;
    assign debug_trap_cause = trap_cause;

endmodule : rv32i_core
