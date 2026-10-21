// ==============================================================================
// Project: Titan-RV32I Core
// Module:  reg_file
// Standard: IEEE 1800-2012 SystemVerilog
// Description: 32x32 General Purpose Register File with x0 hardwired to zero
//              and internal write-through forwarding for zero-latency hazard bypass.
// ==============================================================================

`timescale 1ns / 1ps

module reg_file (
    input  logic        clk,
    input  logic        rst_n,
    // Read Port 1
    input  logic [4:0]  raddr1,
    output logic [31:0] rdata1,
    // Read Port 2
    input  logic [4:0]  raddr2,
    output logic [31:0] rdata2,
    // Write Port
    input  logic        wen,
    input  logic [4:0]  waddr,
    input  logic [31:0] wdata
);

    logic [31:0] registers [31:0];

    // Synchronous Write Logic (x0 is strictly read-only zero)
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (int i = 0; i < 32; i++) begin
                registers[i] <= 32'd0;
            end
        end else if (wen && (waddr != 5'd0)) begin
            registers[waddr] <= wdata;
        end
    end

    // Asynchronous Read Logic with internal write-through forwarding
    // Guard against bypassing x0 (waddr != 0)
    always_comb begin
        if (raddr1 == 5'd0) begin
            rdata1 = 32'd0;
        end else if (wen && (waddr != 5'd0) && (waddr == raddr1)) begin
            rdata1 = wdata; // Zero-cycle write-through
        end else begin
            rdata1 = registers[raddr1];
        end
    end

    always_comb begin
        if (raddr2 == 5'd0) begin
            rdata2 = 32'd0;
        end else if (wen && (waddr != 5'd0) && (waddr == raddr2)) begin
            rdata2 = wdata; // Zero-cycle write-through
        end else begin
            rdata2 = registers[raddr2];
        end
    end

endmodule : reg_file
