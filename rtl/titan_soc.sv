// ==============================================================================
// Project: Titan-RV32I SoC
// Module:  titan_soc
// Standard: IEEE 1800-2012 SystemVerilog
// Description: Top-level System-on-Chip integrating rv32i_core, 16KB synchronous
//              dual-port RAM, 8N1 UART TX, CLINT machine timer, wait-state bus
//              test register, and verification TOHOST MMIO endpoint.
//
// Memory Map:
//   0x0000_0000 - 0x0000_3FFF : 16 KB Synchronous Dual-Port RAM
//   0x1000_0000               : UART TX Data (W)
//   0x1000_0004               : UART Status  (R: bit 0 = tx_busy)
//   0x1000_0008               : UART Baud Divider (R/W)
//   0x2000_0000 - 0x2000_000F : CLINT Timer (mtime_lo, mtime_hi, mtimecmp_lo, hi)
//   0x3000_0000               : TOHOST Verification Exit Register (W)
//   0x4000_0000               : Slow Bus Wait-State Scratchpad (3-cycle stall)
// ==============================================================================

`timescale 1ns / 1ps

module titan_soc #(
    parameter int          RAM_DEPTH        = 4096,
    parameter logic [15:0] DEFAULT_BAUD_DIV = 16'd8
)(
    input  logic        clk,
    input  logic        rst_n,

    // External Serial Pin
    output logic        uart_tx_pin,

    // Verification / Testbench Observation Ports
    output logic        tohost_valid,
    output logic [31:0] tohost_data,
    output logic        debug_wb_valid,
    output logic [31:0] debug_wb_pc,
    output logic [4:0]  debug_wb_rd,
    output logic [31:0] debug_wb_data,
    output logic        debug_wb_wen,
    output logic        debug_trap_taken,
    output logic [31:0] debug_trap_pc,
    output logic [31:0] debug_trap_cause
);

    // Core <-> Memory / MMIO Bus
    logic [31:0] imem_addr;
    logic        imem_en;
    logic [31:0] imem_rdata;
    logic        imem_stall;

    logic [31:0] dmem_addr;
    logic [31:0] dmem_wdata;
    logic [3:0]  dmem_wstrb;
    logic        dmem_en;
    logic        dmem_wen;
    logic [31:0] dmem_rdata;
    logic        dmem_stall;

    logic        timer_irq;

    // Region Decode
    logic sel_ram, sel_uart, sel_clint, sel_tohost, sel_slow;
    assign sel_ram    = (dmem_addr[31:14] == 18'd0); // < 16 KB
    assign sel_uart   = (dmem_addr[31:16] == 16'h1000);
    assign sel_clint  = (dmem_addr[31:16] == 16'h2000);
    assign sel_tohost = (dmem_addr == 32'h3000_0000);
    assign sel_slow   = (dmem_addr == 32'h4000_0000);

    // Core Instantiation
    assign imem_stall = 1'b0; // Synchronous 1-cycle RAM never stalls IMem

    rv32i_core u_core (
        .clk              (clk),
        .rst_n            (rst_n),
        .imem_addr        (imem_addr),
        .imem_en          (imem_en),
        .imem_rdata       (imem_rdata),
        .imem_stall       (imem_stall),
        .dmem_addr        (dmem_addr),
        .dmem_wdata       (dmem_wdata),
        .dmem_wstrb       (dmem_wstrb),
        .dmem_en          (dmem_en),
        .dmem_wen         (dmem_wen),
        .dmem_rdata       (dmem_rdata),
        .dmem_stall       (dmem_stall),
        .timer_irq        (timer_irq),
        .debug_wb_valid   (debug_wb_valid),
        .debug_wb_pc      (debug_wb_pc),
        .debug_wb_rd      (debug_wb_rd),
        .debug_wb_data    (debug_wb_data),
        .debug_wb_wen     (debug_wb_wen),
        .debug_trap_taken (debug_trap_taken),
        .debug_trap_pc    (debug_trap_pc),
        .debug_trap_cause (debug_trap_cause)
    );

    // 16 KB Synchronous Dual-Port RAM
    logic [31:0] ram_rdata;
    sync_ram #(
        .MEM_DEPTH(RAM_DEPTH)
    ) u_ram (
        .clk        (clk),
        .imem_addr  (imem_addr),
        .imem_en    (imem_en),
        .imem_rdata (imem_rdata),
        .dmem_addr  (dmem_addr),
        .dmem_wdata (dmem_wdata),
        .dmem_wstrb (dmem_wstrb),
        .dmem_en    (dmem_en && sel_ram),
        .dmem_wen   (dmem_wen),
        .dmem_rdata (ram_rdata)
    );

    // UART TX Peripheral (0x1000_0000 - 0x1000_0008)
    logic        uart_tx_start;
    logic        uart_div_we;
    logic [15:0] uart_baud_div;
    logic        uart_tx_busy;

    assign uart_tx_start = dmem_en && dmem_wen && sel_uart && (dmem_addr[3:0] == 4'h0) && dmem_wstrb[0];
    assign uart_div_we   = dmem_en && dmem_wen && sel_uart && (dmem_addr[3:0] == 4'h8);

    uart_tx #(
        .DEFAULT_BAUD_DIV(DEFAULT_BAUD_DIV)
    ) u_uart_tx (
        .clk         (clk),
        .rst_n       (rst_n),
        .tx_start    (uart_tx_start),
        .tx_data     (dmem_wdata[7:0]),
        .div_we      (uart_div_we),
        .div_wdata   (dmem_wdata[15:0]),
        .baud_div    (uart_baud_div),
        .tx_busy     (uart_tx_busy),
        .uart_tx_pin (uart_tx_pin)
    );

    // CLINT Machine Timer (0x2000_0000 - 0x2000_000F)
    logic [31:0] clint_rdata_comb;
    clint_timer u_clint (
        .clk             (clk),
        .rst_n           (rst_n),
        .mmio_we         (dmem_en && dmem_wen && sel_clint),
        .mmio_wstrb      (dmem_wstrb),
        .mmio_offset     (dmem_addr[3:0]),
        .mmio_wdata      (dmem_wdata),
        .mmio_rdata_comb (clint_rdata_comb),
        .timer_irq       (timer_irq)
    );

    // Wait-State Bus Scratchpad (0x4000_0000) to stress-test dmem_stall backpressure
    logic [31:0] slow_scratch_q;
    logic [1:0]  slow_wait_cnt;

    assign dmem_stall = (slow_wait_cnt != 2'd0);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            slow_scratch_q <= 32'hCAFE_BABE;
            slow_wait_cnt  <= 2'd0;
        end else begin
            if (slow_wait_cnt != 2'd0) begin
                slow_wait_cnt <= slow_wait_cnt - 2'd1;
            end else if (dmem_en && sel_slow) begin
                slow_wait_cnt <= 2'd3; // Inject 3 stall cycles into MEM stage
                if (dmem_wen) begin
                    if (dmem_wstrb[0]) slow_scratch_q[7:0]   <= dmem_wdata[7:0];
                    if (dmem_wstrb[1]) slow_scratch_q[15:8]  <= dmem_wdata[15:8];
                    if (dmem_wstrb[2]) slow_scratch_q[23:16] <= dmem_wdata[23:16];
                    if (dmem_wstrb[3]) slow_scratch_q[31:24] <= dmem_wdata[31:24];
                end
            end
        end
    end

    // Registered MMIO Read Mux + TOHOST Latch (1-cycle synchronous read parity with BRAM)
    typedef enum logic [1:0] {
        RSEL_RAM   = 2'd0,
        RSEL_MMIO  = 2'd1,
        RSEL_SLOW  = 2'd2
    } rsel_e;

    rsel_e       rdata_sel_q;
    logic [31:0] mmio_rdata_q;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rdata_sel_q  <= RSEL_RAM;
            mmio_rdata_q <= 32'd0;
            tohost_valid <= 1'b0;
            tohost_data  <= 32'd0;
        end else begin
            if (dmem_en && dmem_wen && sel_tohost) begin
                tohost_valid <= 1'b1;
                tohost_data  <= dmem_wdata;
            end

            if (!dmem_stall && dmem_en && !dmem_wen) begin
                if (sel_ram) begin
                    rdata_sel_q <= RSEL_RAM;
                end else if (sel_slow) begin
                    rdata_sel_q <= RSEL_SLOW;
                end else begin
                    rdata_sel_q <= RSEL_MMIO;
                    if (sel_uart) begin
                        case (dmem_addr[3:0])
                            4'h4:    mmio_rdata_q <= {31'd0, uart_tx_busy};
                            4'h8:    mmio_rdata_q <= {16'd0, uart_baud_div};
                            default: mmio_rdata_q <= 32'd0;
                        endcase
                    end else if (sel_clint) begin
                        mmio_rdata_q <= clint_rdata_comb;
                    end else begin
                        mmio_rdata_q <= 32'd0;
                    end
                end
            end
        end
    end

    always_comb begin
        case (rdata_sel_q)
            RSEL_MMIO: dmem_rdata = mmio_rdata_q;
            RSEL_SLOW: dmem_rdata = slow_scratch_q;
            default:   dmem_rdata = ram_rdata;
        endcase
    end

endmodule : titan_soc
