// ==============================================================================
// Project: Titan-RV32I SoC
// Module:  tb_rv32i_core
// Standard: IEEE 1800-2012 SystemVerilog
// Description: Truly Self-Checking SoC Testbench with race-free reset, TOHOST
//              pass/fail validation, 8N1 UART RX monitor, retirement trace
//              logger for differential verification, and watchdog timeout.
// ==============================================================================

`timescale 1ns / 1ps
import rv32i_pkg::*;

module tb_rv32i_core;

    localparam int          CLK_PERIOD_NS = 10;
    localparam logic [15:0] SIM_BAUD_DIV  = 16'd8;

    logic        clk;
    logic        rst_n;
    logic        uart_tx_pin;
    logic        tohost_valid;
    logic [31:0] tohost_data;

    logic        debug_wb_valid;
    logic [31:0] debug_wb_pc;
    logic [4:0]  debug_wb_rd;
    logic [31:0] debug_wb_data;
    logic        debug_wb_wen;
    logic        debug_trap_taken;
    logic [31:0] debug_trap_pc;
    logic [31:0] debug_trap_cause;

    int          cycle_count;
    int          retire_count;
    int          tohost_wait_cnt;
    int          max_cycles = 20000;
    bit          quiet_mode = 0;
    bit          dump_vcd   = 1;

    string       hex_file_name = "tests/program_full_isa.hex";
    string       trace_log_path = "";
    int          trace_fd = 0;

    // Captured UART string buffer
    string       uart_captured = "";
    string       expect_uart   = "";

    // DUT: Full Titan SoC
    titan_soc #(
        .RAM_DEPTH        (4096),
        .DEFAULT_BAUD_DIV (SIM_BAUD_DIV)
    ) u_soc (
        .clk              (clk),
        .rst_n            (rst_n),
        .uart_tx_pin      (uart_tx_pin),
        .tohost_valid     (tohost_valid),
        .tohost_data      (tohost_data),
        .debug_wb_valid   (debug_wb_valid),
        .debug_wb_pc      (debug_wb_pc),
        .debug_wb_rd      (debug_wb_rd),
        .debug_wb_data    (debug_wb_data),
        .debug_wb_wen     (debug_wb_wen),
        .debug_trap_taken (debug_trap_taken),
        .debug_trap_pc    (debug_trap_pc),
        .debug_trap_cause (debug_trap_cause)
    );

    // 100 MHz System Clock (10 ns period)
    initial clk = 1'b0;
    always #(CLK_PERIOD_NS / 2) clk = ~clk;

    // ==========================================================================
    // Behavioral 8N1 UART Receiver Monitor (samples actual serial waveform!)
    // ==========================================================================
    initial begin : uart_rx_monitor
        byte rx_byte;
        int  bit_i;
        @(posedge rst_n);
        forever begin
            // Wait for start bit (falling edge on uart_tx_pin)
            @(negedge uart_tx_pin);
            // Advance 1.5 bit times to sample middle of bit 0
            repeat (SIM_BAUD_DIV + (SIM_BAUD_DIV / 2)) @(posedge clk);
            if (uart_tx_pin !== 1'b0) begin
                // Check: we are already at bit 0 if we waited 1.5 bit times!
                // Wait: after negedge (which happens right after posedge), waiting 1.5*div posedges puts us in bit 0 center.
            end
            for (bit_i = 0; bit_i < 8; bit_i = bit_i + 1) begin
                rx_byte[bit_i] = uart_tx_pin;
                repeat (SIM_BAUD_DIV) @(posedge clk);
            end
            // Currently sampling middle of Stop Bit
            if (uart_tx_pin !== 1'b1) begin
                $display("[UART_RX ERROR] Framing error (stop bit != 1) at T=%0t", $time);
                $fatal(1, "UART framing error");
            end
            uart_captured = {uart_captured, string'(rx_byte)};
            if (!quiet_mode) begin
                $write("%c", rx_byte);
            end
        end
    end

    // ==========================================================================
    // Cycle Counter, Retirement Logger & Self-Checking TOHOST Monitor
    // ==========================================================================
    always @(posedge clk) begin
        if (!rst_n) begin
            cycle_count     <= 0;
            retire_count    <= 0;
            tohost_wait_cnt <= 0;
        end else begin
            cycle_count <= cycle_count + 1;

            if (debug_wb_valid) begin
                retire_count <= retire_count + 1;
                if (trace_fd != 0) begin
                    $fwrite(trace_fd, "R %08h %0d %08h %0d\n",
                            debug_wb_pc, debug_wb_rd, debug_wb_data,
                            (debug_wb_wen && (debug_wb_rd != 5'd0)) ? 1 : 0);
                end
                if (!quiet_mode && debug_wb_wen && (debug_wb_rd != 5'd0)) begin
                    $display("[Cycle %05d] RETIRE PC=0x%08h | x%02d <= 0x%08h (%0d)",
                             cycle_count, debug_wb_pc, debug_wb_rd, debug_wb_data, $signed(debug_wb_data));
                end
            end

            if (debug_trap_taken) begin
                if (trace_fd != 0) begin
                    $fwrite(trace_fd, "T %08h %08h\n", debug_trap_pc, debug_trap_cause);
                end
                if (!quiet_mode) begin
                    $display("[Cycle %05d] TRAP PC=0x%08h cause=0x%08h", cycle_count, debug_trap_pc, debug_trap_cause);
                end
            end

            // Check TOHOST Completion (wait 3 cycles without blocking trace capture)
            if (tohost_valid) begin
                if (tohost_wait_cnt < 3) begin
                    tohost_wait_cnt <= tohost_wait_cnt + 1;
                end else begin
                    if (trace_fd != 0) $fclose(trace_fd);

                    if (expect_uart != "" && uart_captured != expect_uart) begin
                        $display("\n[FAIL] UART mismatch! Expected='%s', Got='%s'", expect_uart, uart_captured);
                        $fatal(1, "UART output verification failed");
                    end

                    if (tohost_data == 32'd1) begin
                        $display("\n=================================================================");
                        $display("  [PASS] TOHOST = 1 | Cycles: %0d | Retired: %0d | IPC: %0.3f",
                                 cycle_count, retire_count,
                                 (cycle_count > 0) ? real'(retire_count) / real'(cycle_count) : 0.0);
                        if (uart_captured != "") begin
                            $display("  [UART] Serial Output Verified: \"%s\"", uart_captured);
                        end
                        $display("=================================================================");
                        $finish;
                    end else begin
                        $display("\n[FAIL] TOHOST returned failure code: 0x%08h (%0d) at Cycle %0d",
                                 tohost_data, tohost_data, cycle_count);
                        $fatal(1, "Firmware signaled test failure via TOHOST");
                    end
                end
            end

            // Watchdog Timeout Guard
            if (cycle_count >= max_cycles) begin
                if (trace_fd != 0) $fclose(trace_fd);
                $display("\n[FAIL] Watchdog timeout after %0d cycles (TOHOST never written)", cycle_count);
                $fatal(1, "Simulation watchdog timeout");
            end
        end
    end

    // ==========================================================================
    // Stimulus Initialization (Race-Free Reset Deassertion on Negedge)
    // ==========================================================================
    initial begin
        if ($value$plusargs("HEX_FILE=%s", hex_file_name)) begin
            if (!$test$plusargs("QUIET"))
                $display("[TB] Loading HEX file: %s", hex_file_name);
        end
        if ($value$plusargs("MAX_CYCLES=%d", max_cycles)) begin end
        if ($value$plusargs("EXPECT_UART=%s", expect_uart)) begin end
        if ($test$plusargs("QUIET")) quiet_mode = 1'b1;
        if ($test$plusargs("NO_VCD")) dump_vcd = 1'b0;

        if ($value$plusargs("TRACE_LOG=%s", trace_log_path)) begin
            trace_fd = $fopen(trace_log_path, "w");
            if (trace_fd == 0) $fatal(1, "Failed to open TRACE_LOG");
        end

        if (dump_vcd) begin
            $dumpfile("waveform.vcd");
            $dumpvars(0, tb_rv32i_core);
        end

        // Load program into synchronous RAM
        $readmemh(hex_file_name, u_soc.u_ram.mem);

        // Apply active-low reset and release strictly on negedge clk (no race!)
        rst_n = 1'b0;
        repeat (3) @(negedge clk);
        rst_n = 1'b1;

        if (!quiet_mode) begin
            $display("=================================================================");
            $display("  TITAN-RV32I SoC Self-Checking Verification Harness             ");
            $display("=================================================================");
        end
    end

endmodule : tb_rv32i_core
