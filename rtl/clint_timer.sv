// ==============================================================================
// Project: Titan-RV32I SoC
// Module:  clint_timer
// Standard: IEEE 1800-2012 SystemVerilog
// Description: Core-Local Interruptor (CLINT) implementing 64-bit mtime and
//              mtimecmp registers for RISC-V Machine Timer Interrupts.
// ==============================================================================

`timescale 1ns / 1ps

module clint_timer (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        mmio_we,
    input  logic [3:0]  mmio_wstrb,
    input  logic [3:0]  mmio_offset, // Byte offset 0x0, 0x4, 0x8, 0xC
    input  logic [31:0] mmio_wdata,
    output logic [31:0] mmio_rdata_comb,
    output logic        timer_irq
);

    logic [63:0] mtime_q;
    logic [63:0] mtimecmp_q;
    logic [31:0] mtime_lo, mtime_hi, mtimecmp_lo, mtimecmp_hi;
    logic [1:0]  mmio_word_sel;

    assign mtime_lo      = mtime_q[31:0];
    assign mtime_hi      = mtime_q[63:32];
    assign mtimecmp_lo   = mtimecmp_q[31:0];
    assign mtimecmp_hi   = mtimecmp_q[63:32];
    assign mmio_word_sel = mmio_offset[3:2];
    assign timer_irq     = (mtime_q >= mtimecmp_q);

    always_comb begin
        case (mmio_word_sel)
            2'b00: mmio_rdata_comb = mtime_lo;
            2'b01: mmio_rdata_comb = mtime_hi;
            2'b10: mmio_rdata_comb = mtimecmp_lo;
            2'b11: mmio_rdata_comb = mtimecmp_hi;
        endcase
    end

    // Synchronous writes (mtime increments unless explicitly written)
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mtime_q    <= 64'd0;
            mtimecmp_q <= 64'hFFFF_FFFF_FFFF_FFFF; // Disarmed on reset
        end else begin
            mtime_q <= mtime_q + 64'd1;

            if (mmio_we) begin
                case (mmio_offset[3:2])
                    2'b00: begin
                        if (mmio_wstrb[0]) mtime_q[7:0]   <= mmio_wdata[7:0];
                        if (mmio_wstrb[1]) mtime_q[15:8]  <= mmio_wdata[15:8];
                        if (mmio_wstrb[2]) mtime_q[23:16] <= mmio_wdata[23:16];
                        if (mmio_wstrb[3]) mtime_q[31:24] <= mmio_wdata[31:24];
                    end
                    2'b01: begin
                        if (mmio_wstrb[0]) mtime_q[39:32] <= mmio_wdata[7:0];
                        if (mmio_wstrb[1]) mtime_q[47:40] <= mmio_wdata[15:8];
                        if (mmio_wstrb[2]) mtime_q[55:48] <= mmio_wdata[23:16];
                        if (mmio_wstrb[3]) mtime_q[63:56] <= mmio_wdata[31:24];
                    end
                    2'b10: begin
                        if (mmio_wstrb[0]) mtimecmp_q[7:0]   <= mmio_wdata[7:0];
                        if (mmio_wstrb[1]) mtimecmp_q[15:8]  <= mmio_wdata[15:8];
                        if (mmio_wstrb[2]) mtimecmp_q[23:16] <= mmio_wdata[23:16];
                        if (mmio_wstrb[3]) mtimecmp_q[31:24] <= mmio_wdata[31:24];
                    end
                    2'b11: begin
                        if (mmio_wstrb[0]) mtimecmp_q[39:32] <= mmio_wdata[7:0];
                        if (mmio_wstrb[1]) mtimecmp_q[47:40] <= mmio_wdata[15:8];
                        if (mmio_wstrb[2]) mtimecmp_q[55:48] <= mmio_wdata[23:16];
                        if (mmio_wstrb[3]) mtimecmp_q[63:56] <= mmio_wdata[31:24];
                    end
                endcase
            end
        end
    end

endmodule : clint_timer
