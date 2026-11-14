// ==============================================================================
// Project: Titan-RV32I Core
// Module:  csr_unit
// Standard: IEEE 1800-2012 SystemVerilog
// Description: Machine-Mode Control and Status Register (CSR) file and trap state
//              controller implementing Zicsr (CSRRW/S/C/I), synchronous exceptions,
//              timer interrupts, and 64-bit hardware mcycle/minstret counters.
// ==============================================================================

`timescale 1ns / 1ps
import rv32i_pkg::*;

module csr_unit (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        global_stall,

    // EX-stage CSR access
    input  logic        ex_valid,
    input  logic [31:0] ex_pc,
    input  logic        csr_en,
    input  csr_op_e     csr_op,
    input  logic [11:0] csr_addr,
    input  logic [31:0] csr_wdata,
    input  logic        csr_write_intent, // False for CSRRS/CSRRC with rs1/zimm == 0

    // Trap & MRET controls from EX stage
    input  logic        trap_taken,
    input  logic [31:0] trap_cause,
    input  logic [31:0] trap_tval,
    input  logic        mret_taken,

    // Instruction retirement strobe from WB stage
    input  logic        wb_retired,

    // External Machine Timer Interrupt (level-sensitive from CLINT)
    input  logic        timer_irq,

    // Combinational outputs to EX stage
    output logic [31:0] csr_rdata,
    output logic        csr_illegal,
    output logic [31:0] trap_vector,
    output logic [31:0] mepc_out,
    output logic        irq_pending
);

    // Machine-Mode CSR registers
    logic        mstatus_mie;
    logic        mstatus_mpie;
    logic        mie_mtie;
    logic [31:0] mtvec_q;
    logic [31:0] mscratch_q;
    logic [31:0] mepc_q;
    logic [31:0] mcause_q;
    logic [31:0] mtval_q;
    logic [63:0] mcycle_q;
    logic [63:0] minstret_q;

    // Pre-extract slices for clean synthesis and zero simulator warnings
    logic [1:0]  csr_priv_rw;
    logic [1:0]  mtvec_mode;
    logic [29:0] mtvec_base;
    logic        cause_is_irq;
    logic [4:0]  cause_code;
    logic [31:0] mstatus_full;
    logic [31:0] mie_full;
    logic [31:0] mip_full;
    logic [31:0] mcycle_lo, mcycle_hi;
    logic [31:0] minstret_lo, minstret_hi;

    assign csr_priv_rw  = csr_addr[11:10];
    assign mtvec_mode   = mtvec_q[1:0];
    assign mtvec_base   = mtvec_q[31:2];
    assign cause_is_irq = trap_cause[31];
    assign cause_code   = trap_cause[4:0];

    // mstatus layout: MPP=2'b11 ([12:11]), MPIE ([7]), MIE ([3])
    assign mstatus_full = {19'd0, 2'b11, 3'b000, mstatus_mpie, 3'b000, mstatus_mie, 3'b000};
    assign mie_full     = {24'd0, mie_mtie, 7'd0};
    assign mip_full     = {24'd0, timer_irq, 7'd0};

    assign mcycle_lo    = mcycle_q[31:0];
    assign mcycle_hi    = mcycle_q[63:32];
    assign minstret_lo  = minstret_q[31:0];
    assign minstret_hi  = minstret_q[63:32];

    assign mepc_out     = mepc_q;
    assign irq_pending  = mstatus_mie && mie_mtie && timer_irq;

    // Support both Direct (mode=0) and Vectored (mode=1) mtvec trap addressing
    always_comb begin
        if ((mtvec_mode == 2'b01) && cause_is_irq) begin
            trap_vector = {mtvec_base, 2'b00} + ({25'd0, cause_code, 2'b00});
        end else begin
            trap_vector = {mtvec_base, 2'b00};
        end
    end

    // Combinational CSR read and legality validation
    logic csr_addr_valid;
    always_comb begin
        csr_rdata      = 32'd0;
        csr_addr_valid = 1'b1;

        case (csr_addr)
            CSR_MSTATUS:   csr_rdata = mstatus_full;
            CSR_MIE:       csr_rdata = mie_full;
            CSR_MTVEC:     csr_rdata = mtvec_q;
            CSR_MSCRATCH:  csr_rdata = mscratch_q;
            CSR_MEPC:      csr_rdata = mepc_q;
            CSR_MCAUSE:    csr_rdata = mcause_q;
            CSR_MTVAL:     csr_rdata = mtval_q;
            CSR_MIP:       csr_rdata = mip_full;
            CSR_MCYCLE:    csr_rdata = mcycle_lo;
            CSR_MCYCLEH:   csr_rdata = mcycle_hi;
            CSR_MINSTRET:  csr_rdata = minstret_lo;
            CSR_MINSTRETH: csr_rdata = minstret_hi;
            CSR_MVENDORID: csr_rdata = 32'h0000_0000; // Non-commercial open implementation
            CSR_MARCHID:   csr_rdata = 32'h0000_0000;
            CSR_MIMPID:    csr_rdata = 32'h2026_0100; // Titan-RV32I v1.0
            CSR_MHARTID:   csr_rdata = 32'h0000_0000;
            default:       csr_addr_valid = 1'b0;
        endcase
    end

    // Writing to read-only CSRs (addr[11:10] == 2'b11) or invalid CSRs triggers illegal instr
    assign csr_illegal = csr_en && (!csr_addr_valid || (csr_write_intent && (csr_priv_rw == 2'b11)));

    // Compute next CSR write value for RW / RS / RC
    logic [31:0] csr_next_val;
    always_comb begin
        case (csr_op)
            CSR_RW,  CSR_RWI: csr_next_val = csr_wdata;
            CSR_RS,  CSR_RSI: csr_next_val = csr_rdata | csr_wdata;
            CSR_RC,  CSR_RCI: csr_next_val = csr_rdata & ~csr_wdata;
            default:          csr_next_val = csr_rdata;
        endcase
    end

    // Sequential CSR State & Hardware Counters
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mstatus_mie  <= 1'b0;
            mstatus_mpie <= 1'b0;
            mie_mtie     <= 1'b0;
            mtvec_q      <= 32'h0000_0000;
            mscratch_q   <= 32'h0000_0000;
            mepc_q       <= 32'h0000_0000;
            mcause_q     <= 32'h0000_0000;
            mtval_q      <= 32'h0000_0000;
            mcycle_q     <= 64'd0;
            minstret_q   <= 64'd0;
        end else begin
            // Free-running 64-bit cycle counter & retirement counter
            mcycle_q <= mcycle_q + 64'd1;
            if (wb_retired) begin
                minstret_q <= minstret_q + 64'd1;
            end

            if (!global_stall && ex_valid) begin
                if (trap_taken) begin
                    // Hardware trap entry: save PC/cause/tval, disable interrupts
                    mepc_q       <= {ex_pc[31:2], 2'b00};
                    mcause_q     <= trap_cause;
                    mtval_q      <= trap_tval;
                    mstatus_mpie <= mstatus_mie;
                    mstatus_mie  <= 1'b0;
                end else if (mret_taken) begin
                    // Return from trap: restore MIE from MPIE
                    mstatus_mie  <= mstatus_mpie;
                    mstatus_mpie <= 1'b1;
                end else if (csr_en && csr_write_intent && !csr_illegal) begin
                    case (csr_addr)
                        CSR_MSTATUS: begin
                            mstatus_mie  <= csr_next_val[3];
                            mstatus_mpie <= csr_next_val[7];
                        end
                        CSR_MIE:      mie_mtie   <= csr_next_val[7];
                        CSR_MTVEC:    mtvec_q    <= {csr_next_val[31:2], 1'b0, csr_next_val[0]};
                        CSR_MSCRATCH: mscratch_q <= csr_next_val;
                        CSR_MEPC:     mepc_q     <= {csr_next_val[31:2], 2'b00};
                        CSR_MCAUSE:   mcause_q   <= csr_next_val;
                        CSR_MTVAL:    mtval_q    <= csr_next_val;
                        CSR_MCYCLE:   mcycle_q[31:0]    <= csr_next_val;
                        CSR_MCYCLEH:  mcycle_q[63:32]   <= csr_next_val;
                        CSR_MINSTRET: minstret_q[31:0]  <= csr_next_val;
                        CSR_MINSTRETH:minstret_q[63:32] <= csr_next_val;
                        default: ;
                    endcase
                end
            end
        end
    end

endmodule : csr_unit
