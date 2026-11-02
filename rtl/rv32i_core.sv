// ==============================================================================
// Project: Titan-RV32I Core
// Module:  rv32i_core
// Standard: IEEE 1800-2012 SystemVerilog
// Description: Top-Level 5-Stage Pipelined RV32I Processor Core with full
//              data forwarding, load-use interlock stalls, MEM-stage store bypass,
//              true PC propagation, and branch redirection.
// ==============================================================================

`timescale 1ns / 1ps
import rv32i_pkg::*;

module rv32i_core (
    input  logic        clk,
    input  logic        rst_n,

    // Instruction Memory (IMem) Interface
    output logic [31:0] imem_addr,
    input  logic [31:0] imem_rdata,

    // Data Memory (DMem) Interface
    output logic [31:0] dmem_addr,
    output logic [31:0] dmem_wdata,
    output logic [3:0]  dmem_wstrb,
    output logic        dmem_en,
    output logic        dmem_wen,
    input  logic [31:0] dmem_rdata,

    // Debug / Verification Tap
    output logic [31:0] debug_wb_pc,
    output logic [4:0]  debug_wb_rd,
    output logic [31:0] debug_wb_data,
    output logic        debug_wb_wen
);

    // ==========================================================================
    // Internal Interconnect Signals
    // ==========================================================================

    // Hazard & Stall signals
    logic        pc_stall;
    logic        if_id_stall;
    logic        if_id_flush;
    logic        id_ex_flush;
    logic        branch_taken;
    logic [31:0] branch_target;

    // Forwarding signals
    forward_e    forward_a;
    forward_e    forward_b;

    // Fetch Stage (IF)
    logic [31:0] if_pc;
    logic [31:0] if_pc_plus_4;
    logic [31:0] if_instr;

    assign if_instr = imem_rdata;

    // Decode Stage (ID)
    logic [31:0]   id_pc;
    logic [31:0]   id_instr;
    logic [4:0]    id_rs1;
    logic [4:0]    id_rs2;
    logic [4:0]    id_rd;
    logic [31:0]   id_rs1_data;
    logic [31:0]   id_rs2_data;
    logic [31:0]   id_imm;
    alu_op_e       id_alu_ctrl;
    logic          id_alu_src_a;
    logic          id_alu_src_b;
    logic          id_reg_write;
    logic          id_mem_read;
    logic          id_mem_write;
    wb_sel_e       id_wb_sel;
    logic          id_is_branch;
    logic          id_is_jal;
    logic          id_is_jalr;
    branch_type_e  id_branch_type;
    logic [2:0]    id_mem_funct3;
    logic          id_uses_rs1;
    logic          id_uses_rs2;

    // Execute Stage (EX)
    logic [31:0]   ex_pc;
    logic [31:0]   ex_rs1_data;
    logic [31:0]   ex_rs2_data;
    logic [31:0]   ex_imm;
    logic [4:0]    ex_rs1;
    logic [4:0]    ex_rs2;
    logic [4:0]    ex_rd;
    alu_op_e       ex_alu_ctrl;
    logic          ex_alu_src_a;
    logic          ex_alu_src_b;
    logic          ex_reg_write;
    logic          ex_mem_read;
    logic          ex_mem_write;
    wb_sel_e       ex_wb_sel;
    logic          ex_is_branch;
    logic          ex_is_jal;
    logic          ex_is_jalr;
    branch_type_e  ex_branch_type;
    logic [2:0]    ex_mem_funct3;
    logic [31:0]   ex_alu_result;
    logic [31:0]   ex_store_data;
    logic [31:0]   ex_pc_plus_4;

    // Memory Stage (MEM)
    logic [31:0]   mem_pc;
    logic [31:0]   mem_alu_result;
    logic [31:0]   mem_store_data;
    logic [4:0]    mem_rs2;
    logic [4:0]    mem_rd;
    logic          mem_reg_write;
    logic          mem_mem_read;
    logic          mem_mem_write;
    wb_sel_e       mem_wb_sel;
    logic [2:0]    mem_mem_funct3;
    logic [31:0]   mem_pc_plus_4;
    logic [31:0]   mem_load_data;

    // Writeback Stage (WB)
    logic [31:0]   wb_pc;
    logic [31:0]   wb_alu_result;
    logic [31:0]   wb_load_data;
    logic [31:0]   wb_pc_plus_4;
    logic [4:0]    wb_rd;
    logic          wb_reg_write;
    wb_sel_e       wb_wb_sel;
    logic [31:0]   final_wb_data;

    // ==========================================================================
    // Stage 1: Instruction Fetch (IF)
    // ==========================================================================
    fetch_stage u_fetch_stage (
        .clk           (clk),
        .rst_n         (rst_n),
        .pc_stall      (pc_stall),
        .branch_taken  (branch_taken),
        .branch_target (branch_target),
        .pc            (if_pc),
        .pc_plus_4     (if_pc_plus_4),
        .imem_addr     (imem_addr)
    );

    // IF/ID Pipeline Register
    if_id_reg u_if_id_reg (
        .clk      (clk),
        .rst_n    (rst_n),
        .stall    (if_id_stall),
        .flush    (if_id_flush),
        .if_pc    (if_pc),
        .if_instr (if_instr),
        .id_pc    (id_pc),
        .id_instr (id_instr)
    );

    // ==========================================================================
    // Stage 2: Instruction Decode (ID)
    // ==========================================================================
    decode_stage u_decode_stage (
        .instr        (id_instr),
        .rs1          (id_rs1),
        .rs2          (id_rs2),
        .rd           (id_rd),
        .imm          (id_imm),
        .alu_ctrl     (id_alu_ctrl),
        .alu_src_a    (id_alu_src_a),
        .alu_src_b    (id_alu_src_b),
        .reg_write    (id_reg_write),
        .mem_read     (id_mem_read),
        .mem_write    (id_mem_write),
        .wb_sel       (id_wb_sel),
        .is_branch    (id_is_branch),
        .is_jal       (id_is_jal),
        .is_jalr      (id_is_jalr),
        .branch_type  (id_branch_type),
        .mem_funct3   (id_mem_funct3),
        .uses_rs1     (id_uses_rs1),
        .uses_rs2     (id_uses_rs2)
    );

    // 32x32 General Purpose Register File
    reg_file u_reg_file (
        .clk    (clk),
        .rst_n  (rst_n),
        .raddr1 (id_rs1),
        .rdata1 (id_rs1_data),
        .raddr2 (id_rs2),
        .rdata2 (id_rs2_data),
        .wen    (wb_reg_write),
        .waddr  (wb_rd),
        .wdata  (final_wb_data)
    );

    // ID/EX Pipeline Register
    id_ex_reg u_id_ex_reg (
        .clk            (clk),
        .rst_n          (rst_n),
        .flush          (id_ex_flush),
        .id_pc          (id_pc),
        .id_rs1_data    (id_rs1_data),
        .id_rs2_data    (id_rs2_data),
        .id_imm         (id_imm),
        .id_rs1         (id_rs1),
        .id_rs2         (id_rs2),
        .id_rd          (id_rd),
        .id_alu_ctrl    (id_alu_ctrl),
        .id_alu_src_a   (id_alu_src_a),
        .id_alu_src_b   (id_alu_src_b),
        .id_reg_write   (id_reg_write),
        .id_mem_read    (id_mem_read),
        .id_mem_write   (id_mem_write),
        .id_wb_sel      (id_wb_sel),
        .id_is_branch   (id_is_branch),
        .id_is_jal      (id_is_jal),
        .id_is_jalr     (id_is_jalr),
        .id_branch_type (id_branch_type),
        .id_mem_funct3  (id_mem_funct3),
        .ex_pc          (ex_pc),
        .ex_rs1_data    (ex_rs1_data),
        .ex_rs2_data    (ex_rs2_data),
        .ex_imm         (ex_imm),
        .ex_rs1         (ex_rs1),
        .ex_rs2         (ex_rs2),
        .ex_rd          (ex_rd),
        .ex_alu_ctrl    (ex_alu_ctrl),
        .ex_alu_src_a   (ex_alu_src_a),
        .ex_alu_src_b   (ex_alu_src_b),
        .ex_reg_write   (ex_reg_write),
        .ex_mem_read    (ex_mem_read),
        .ex_mem_write   (ex_mem_write),
        .ex_wb_sel      (ex_wb_sel),
        .ex_is_branch   (ex_is_branch),
        .ex_is_jal      (ex_is_jal),
        .ex_is_jalr     (ex_is_jalr),
        .ex_branch_type (ex_branch_type),
        .ex_mem_funct3  (ex_mem_funct3)
    );

    // ==========================================================================
    // Stage 3: Execute (EX)
    // ==========================================================================
    execute_stage u_execute_stage (
        .ex_pc             (ex_pc),
        .ex_rs1_data       (ex_rs1_data),
        .ex_rs2_data       (ex_rs2_data),
        .ex_imm            (ex_imm),
        .ex_alu_ctrl       (ex_alu_ctrl),
        .ex_alu_src_a      (ex_alu_src_a),
        .ex_alu_src_b      (ex_alu_src_b),
        .ex_is_branch      (ex_is_branch),
        .ex_is_jal         (ex_is_jal),
        .ex_is_jalr        (ex_is_jalr),
        .ex_branch_type    (ex_branch_type),
        .forward_a         (forward_a),
        .forward_b         (forward_b),
        .ex_mem_alu_result (mem_alu_result),
        .mem_wb_result     (final_wb_data),
        .ex_alu_result     (ex_alu_result),
        .ex_store_data     (ex_store_data),
        .branch_target     (branch_target),
        .branch_taken      (branch_taken),
        .ex_pc_plus_4      (ex_pc_plus_4)
    );

    // EX/MEM Pipeline Register
    ex_mem_reg u_ex_mem_reg (
        .clk            (clk),
        .rst_n          (rst_n),
        .ex_pc          (ex_pc),
        .ex_alu_result  (ex_alu_result),
        .ex_store_data  (ex_store_data),
        .ex_rs2         (ex_rs2),
        .ex_rd          (ex_rd),
        .ex_reg_write   (ex_reg_write),
        .ex_mem_read    (ex_mem_read),
        .ex_mem_write   (ex_mem_write),
        .ex_wb_sel      (ex_wb_sel),
        .ex_mem_funct3  (ex_mem_funct3),
        .ex_pc_plus_4   (ex_pc_plus_4),
        .mem_pc         (mem_pc),
        .mem_alu_result (mem_alu_result),
        .mem_store_data (mem_store_data),
        .mem_rs2        (mem_rs2),
        .mem_rd         (mem_rd),
        .mem_reg_write  (mem_reg_write),
        .mem_mem_read   (mem_mem_read),
        .mem_mem_write  (mem_mem_write),
        .mem_wb_sel     (mem_wb_sel),
        .mem_mem_funct3 (mem_mem_funct3),
        .mem_pc_plus_4  (mem_pc_plus_4)
    );

    // ==========================================================================
    // Stage 4: Memory Access (MEM)
    // ==========================================================================
    memory_stage u_memory_stage (
        .mem_alu_result (mem_alu_result),
        .mem_store_data (mem_store_data),
        .mem_rs2        (mem_rs2),
        .mem_funct3     (mem_mem_funct3),
        .mem_mem_read   (mem_mem_read),
        .mem_mem_write  (mem_mem_write),
        .wb_reg_write   (wb_reg_write),
        .wb_rd          (wb_rd),
        .wb_final_data  (final_wb_data),
        .dmem_addr      (dmem_addr),
        .dmem_wdata     (dmem_wdata),
        .dmem_wstrb     (dmem_wstrb),
        .dmem_en        (dmem_en),
        .dmem_wen       (dmem_wen),
        .dmem_rdata     (dmem_rdata),
        .mem_load_data  (mem_load_data)
    );

    // MEM/WB Pipeline Register
    mem_wb_reg u_mem_wb_reg (
        .clk           (clk),
        .rst_n         (rst_n),
        .mem_pc        (mem_pc),
        .mem_alu_result(mem_alu_result),
        .mem_load_data (mem_load_data),
        .mem_pc_plus_4 (mem_pc_plus_4),
        .mem_rd        (mem_rd),
        .mem_reg_write (mem_reg_write),
        .mem_wb_sel    (mem_wb_sel),
        .wb_pc         (wb_pc),
        .wb_alu_result (wb_alu_result),
        .wb_load_data  (wb_load_data),
        .wb_pc_plus_4  (wb_pc_plus_4),
        .wb_rd         (wb_rd),
        .wb_reg_write  (wb_reg_write),
        .wb_wb_sel     (wb_wb_sel)
    );

    // ==========================================================================
    // Stage 5: Writeback (WB)
    // ==========================================================================
    writeback_stage u_writeback_stage (
        .wb_alu_result (wb_alu_result),
        .wb_load_data  (wb_load_data),
        .wb_pc_plus_4  (wb_pc_plus_4),
        .wb_wb_sel     (wb_wb_sel),
        .final_wb_data (final_wb_data)
    );

    // ==========================================================================
    // Control & Hazard Units
    // ==========================================================================
    hazard_unit u_hazard_unit (
        .if_id_rs1      (id_rs1),
        .if_id_rs2      (id_rs2),
        .if_id_uses_rs1 (id_uses_rs1),
        .if_id_uses_rs2 (id_uses_rs2),
        .id_ex_rd       (ex_rd),
        .id_ex_mem_read (ex_mem_read),
        .branch_taken   (branch_taken),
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
    // Debug Tap Outputs (Direct true PC and retired instruction data)
    // ==========================================================================
    assign debug_wb_pc   = wb_pc;
    assign debug_wb_rd   = wb_rd;
    assign debug_wb_data = final_wb_data;
    assign debug_wb_wen  = wb_reg_write;

endmodule : rv32i_core
