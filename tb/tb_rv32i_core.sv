// ==============================================================================
// Project: Titan-RV32I Core
// Module:  tb_rv32i_core
// Standard: IEEE 1800-2012 SystemVerilog
// Description: Self-Checking Testbench for Titan-RV32I Core.
//              Logs retired instructions, checks register writebacks, dumps waveforms,
//              and measures execution cycle count and IPC.
// ==============================================================================

`timescale 1ns / 1ps
import rv32i_pkg::*;

module tb_rv32i_core;

    // Clock and Reset Signals
    logic        clk;
    logic        rst_n;

    // Memory Bus Signals
    logic [31:0] imem_addr;
    logic [31:0] imem_rdata;

    logic [31:0] dmem_addr;
    logic [31:0] dmem_wdata;
    logic [3:0]  dmem_wstrb;
    logic        dmem_en;
    logic        dmem_wen;
    logic [31:0] dmem_rdata;

    // Debug Tap Signals
    logic [31:0] debug_wb_pc;
    logic [4:0]  debug_wb_rd;
    logic [31:0] debug_wb_data;
    logic        debug_wb_wen;

    // Performance Counters
    int cycle_count;
    int instr_count;

    // Configurable firmware file and test name parameters
    string hex_file_name = "tests/program_loop.hex";
    string test_name     = "";

    // ==========================================================================
    // Device Under Test (DUT) Instantiation
    // ==========================================================================
    rv32i_core u_core (
        .clk           (clk),
        .rst_n         (rst_n),
        .imem_addr     (imem_addr),
        .imem_rdata    (imem_rdata),
        .dmem_addr     (dmem_addr),
        .dmem_wdata    (dmem_wdata),
        .dmem_wstrb    (dmem_wstrb),
        .dmem_en       (dmem_en),
        .dmem_wen      (dmem_wen),
        .dmem_rdata    (dmem_rdata),
        .debug_wb_pc   (debug_wb_pc),
        .debug_wb_rd   (debug_wb_rd),
        .debug_wb_data (debug_wb_data),
        .debug_wb_wen  (debug_wb_wen)
    );

    // ==========================================================================
    // Memory Subsystem Instantiation
    // ==========================================================================
    dmem_imem #(
        .MEM_DEPTH(4096),
        .HEX_FILE("")
    ) u_mem (
        .clk        (clk),
        .rst_n      (rst_n),
        .imem_addr  (imem_addr),
        .imem_rdata (imem_rdata),
        .dmem_addr  (dmem_addr),
        .dmem_wdata (dmem_wdata),
        .dmem_wstrb (dmem_wstrb),
        .dmem_en    (dmem_en),
        .dmem_wen   (dmem_wen),
        .dmem_rdata (dmem_rdata)
    );

    // ==========================================================================
    // 100 MHz System Clock Generator (10ns Period)
    // ==========================================================================
    always #5 clk = ~clk;

    // ==========================================================================
    // Performance Metrics & Instruction Retirement Logger
    // ==========================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cycle_count <= 0;
            instr_count <= 0;
        end else begin
            cycle_count <= cycle_count + 1;
            if (debug_wb_wen && (debug_wb_rd != 5'd0)) begin
                instr_count <= instr_count + 1;
                $display("[T=%06t ns | Cycle %04d] RETIRE: PC=0x%08h | x%02d <= 0x%08h (%0d)",
                         $time, cycle_count, debug_wb_pc, debug_wb_rd, debug_wb_data, $signed(debug_wb_data));
            end else if (u_core.u_ex_mem_reg.mem_mem_write) begin
                instr_count <= instr_count + 1;
                $display("[T=%06t ns | Cycle %04d] RETIRE: PC=0x%08h | STORE: addr=0x%08h data=0x%08h (strb=0x%01h)",
                         $time, cycle_count, u_core.u_ex_mem_reg.mem_pc, u_core.dmem_addr, u_core.dmem_wdata, u_core.dmem_wstrb);
            end else if (u_core.u_id_ex_reg.ex_is_branch && u_core.branch_taken) begin
                instr_count <= instr_count + 1;
                $display("[T=%06t ns | Cycle %04d] RETIRE: PC=0x%08h | BRANCH TAKEN -> target=0x%08h",
                         $time, cycle_count, u_core.u_id_ex_reg.ex_pc, u_core.branch_target);
            end
        end
    end

    // ==========================================================================
    // Main Test Stimulus Sequence
    // ==========================================================================
    initial begin
        // Waveform dumping for GTKWave
        string vcd_file_name;
        if ($value$plusargs("VCD_FILE=%s", vcd_file_name)) begin
            $dumpfile(vcd_file_name);
        end else begin
            $dumpfile("waveform.vcd");
        end
        $dumpvars(0, tb_rv32i_core);

        // Get command-line arguments
        if ($value$plusargs("HEX_FILE=%s", hex_file_name)) begin
            $display("[TB] Loading user-specified HEX file: %s", hex_file_name);
        end else begin
            $display("[TB] Using default HEX file: %s", hex_file_name);
        end

        if ($value$plusargs("TEST=%s", test_name)) begin
            $display("[TB] Test suite name: %s", test_name);
        end

        // Load hex file into memory
        $readmemh(hex_file_name, u_mem.mem);

        // Initialize signals
        clk   = 0;
        rst_n = 0;

        $display("=================================================================");
        $display("   TITAN-RV32I: 5-Stage Pipelined RISC-V Verification Suite      ");
        $display("=================================================================");

        // Apply reset for 3 cycles
        #25;
        rst_n = 1;
        $display("[TB] Reset de-asserted. Processor running at 100 MHz...");

        // Run execution for up to 300 cycles (timeout guard)
        #3000;

        $display("\n=================================================================");
        $display("                EXECUTION SUMMARY & BENCHMARKS                   ");
        $display("=================================================================");
        $display("Total Simulated Cycles:     %0d", cycle_count);
        $display("Total Instructions Retired: %0d", instr_count);
        if (cycle_count > 0) begin
            $display("Instructions Per Cycle:     %0.3f IPC", real'(instr_count) / real'(cycle_count));
        end

        // Inspect final state of key registers in DUT
        $display("\nFinal Register Dump:");
        for (int r = 1; r <= 15; r++) begin
            $display("  x%02d = %0d (0x%08h)", r, $signed(u_core.u_reg_file.registers[r]), u_core.u_reg_file.registers[r]);
        end

        // ======================================================================
        // Self-Checking Architectural Verification Checks
        // ======================================================================
        begin
            int error_count;
            error_count = 0;

            if (test_name == "basic") begin
                if (u_core.u_reg_file.registers[1] !== 32'd10) begin $display("[FAIL] x01 expected 10, got %0d", u_core.u_reg_file.registers[1]); error_count++; end
                if (u_core.u_reg_file.registers[2] !== 32'd20) begin $display("[FAIL] x02 expected 20, got %0d", u_core.u_reg_file.registers[2]); error_count++; end
                if (u_core.u_reg_file.registers[3] !== 32'd30) begin $display("[FAIL] x03 expected 30, got %0d", u_core.u_reg_file.registers[3]); error_count++; end
                if (u_core.u_reg_file.registers[4] !== 32'd10) begin $display("[FAIL] x04 expected 10, got %0d", u_core.u_reg_file.registers[4]); error_count++; end
                if (u_core.u_reg_file.registers[5] !== 32'd0)  begin $display("[FAIL] x05 expected 0, got %0d", u_core.u_reg_file.registers[5]); error_count++; end
                if (u_core.u_reg_file.registers[6] !== 32'd30) begin $display("[FAIL] x06 expected 30, got %0d", u_core.u_reg_file.registers[6]); error_count++; end
                if (u_core.u_reg_file.registers[7] !== 32'd30) begin $display("[FAIL] x07 expected 30, got %0d", u_core.u_reg_file.registers[7]); error_count++; end
                if (u_core.u_reg_file.registers[8] !== 32'd40) begin $display("[FAIL] x08 expected 40, got %0d", u_core.u_reg_file.registers[8]); error_count++; end
                if (u_core.u_reg_file.registers[9] !== 32'd1)  begin $display("[FAIL] x09 expected 1, got %0d", u_core.u_reg_file.registers[9]); error_count++; end
            end else if (test_name == "hazards") begin
                if (u_core.u_reg_file.registers[1] !== 32'd5)  begin $display("[FAIL] x01 expected 5, got %0d", u_core.u_reg_file.registers[1]); error_count++; end
                if (u_core.u_reg_file.registers[2] !== 32'd15) begin $display("[FAIL] x02 expected 15, got %0d", u_core.u_reg_file.registers[2]); error_count++; end
                if (u_core.u_reg_file.registers[3] !== 32'd20) begin $display("[FAIL] x03 expected 20, got %0d", u_core.u_reg_file.registers[3]); error_count++; end
                if (u_core.u_reg_file.registers[4] !== 32'd35) begin $display("[FAIL] x04 expected 35, got %0d", u_core.u_reg_file.registers[4]); error_count++; end
                if (u_core.u_reg_file.registers[5] !== 32'd15) begin $display("[FAIL] x05 expected 15, got %0d", u_core.u_reg_file.registers[5]); error_count++; end
            end else if (test_name == "load_use") begin
                if (u_core.u_reg_file.registers[1] !== 32'h42) begin $display("[FAIL] x01 expected 0x42, got 0x%08h", u_core.u_reg_file.registers[1]); error_count++; end
                if (u_core.u_reg_file.registers[2] !== 32'h42) begin $display("[FAIL] x02 expected 0x42, got 0x%08h", u_core.u_reg_file.registers[2]); error_count++; end
                if (u_core.u_reg_file.registers[3] !== 32'h84) begin $display("[FAIL] x03 expected 0x84, got 0x%08h", u_core.u_reg_file.registers[3]); error_count++; end
            end else if (test_name == "loop") begin
                if (u_core.u_reg_file.registers[1]  !== 32'd10) begin $display("[FAIL] x01 expected 10, got %0d", u_core.u_reg_file.registers[1]); error_count++; end
                if (u_core.u_reg_file.registers[2]  !== 32'd10) begin $display("[FAIL] x02 expected 10, got %0d", u_core.u_reg_file.registers[2]); error_count++; end
                if (u_core.u_reg_file.registers[10] !== 32'd45) begin $display("[FAIL] x10 expected 45, got %0d", u_core.u_reg_file.registers[10]); error_count++; end
            end else if (test_name == "corner_cases") begin
                if (u_core.u_reg_file.registers[1]  !== 32'd100)      begin $display("[FAIL] x01 expected 100, got %0d", u_core.u_reg_file.registers[1]); error_count++; end
                if (u_core.u_reg_file.registers[2]  !== 32'd100)      begin $display("[FAIL] x02 expected 100, got %0d", u_core.u_reg_file.registers[2]); error_count++; end
                if (u_core.u_reg_file.registers[3]  !== 32'd100)      begin $display("[FAIL] x03 expected 100, got %0d", u_core.u_reg_file.registers[3]); error_count++; end
                if (u_core.u_reg_file.registers[4]  !== 32'd222)      begin $display("[FAIL] x04 expected 222, got %0d", u_core.u_reg_file.registers[4]); error_count++; end
                if (u_core.u_reg_file.registers[5]  !== 32'd222)      begin $display("[FAIL] x05 expected 222, got %0d", u_core.u_reg_file.registers[5]); error_count++; end
                if (u_core.u_reg_file.registers[6]  !== 32'h12345000) begin $display("[FAIL] x06 expected 0x12345000, got 0x%08h", u_core.u_reg_file.registers[6]); error_count++; end
                if (u_core.u_reg_file.registers[7]  !== 32'd77)       begin $display("[FAIL] x07 expected 77, got %0d", u_core.u_reg_file.registers[7]); error_count++; end
                if (u_core.u_reg_file.registers[8]  !== 32'd77)       begin $display("[FAIL] x08 expected 77, got %0d", u_core.u_reg_file.registers[8]); error_count++; end
                if (u_core.u_reg_file.registers[9]  !== 32'd0)        begin $display("[FAIL] x09 expected 0 (flushed), got %0d", u_core.u_reg_file.registers[9]); error_count++; end
                if (u_core.u_reg_file.registers[10] !== 32'd777)      begin $display("[FAIL] x10 expected 777, got %0d", u_core.u_reg_file.registers[10]); error_count++; end
                if (u_core.u_reg_file.registers[11] !== 32'd291)      begin $display("[FAIL] x11 expected 291, got %0d", u_core.u_reg_file.registers[11]); error_count++; end
                if (u_core.u_reg_file.registers[12] !== 32'd291)      begin $display("[FAIL] x12 expected 291, got %0d", u_core.u_reg_file.registers[12]); error_count++; end
            end

            if (test_name != "") begin
                if (error_count == 0) begin
                    $display("=================================================================");
                    $display("   TEST STATUS: [ %s ] --> PASSED (0 errors)                   ", test_name);
                    $display("=================================================================");
                end else begin
                    $display("=================================================================");
                    $display("   TEST STATUS: [ %s ] --> FAILED (%0d errors)                 ", test_name, error_count);
                    $display("=================================================================");
                end
            end
        end

        $display("Simulation Finished Successfully. Waveforms written to waveform.vcd");
        $display("=================================================================");
        $finish;
    end

endmodule : tb_rv32i_core
