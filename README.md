# Titan-RV32I: 5-Stage Pipelined RISC-V Processor Core

A synthesizable, modular 5-stage pipelined 32-bit RISC-V (RV32I) processor core implemented in SystemVerilog (IEEE 1800-2012). Features hardware data hazard mitigation with operand forwarding, load-use interlock detection, dynamic branch resolution, and byte/halfword memory masking.

---

## Architecture Overview

```text
                                  TITAN-RV32I PIPELINE
   +---------+      +---------+      +---------+      +---------+      +---------+
-->| IF: PC  |----->| ID: Dec |----->| EX: ALU |----->| MEM: D$ |----->| WB: Reg |--->
   +----+----+      +----+----+      +----+----+      +----+----+      +---------+
        |                ^                |                |
        |                |                +--------+-------+
        |         [Hazard Unit]                    |
        +-------- (Stall/Flush) <------------------+ [Forwarding]
```

### Pipeline Stage Partitioning

- **IF (Instruction Fetch):** 32-bit Program Counter (PC), PC+4 adder, branch/jump target multiplexer, and synchronous memory interface.
- **ID (Instruction Decode):** 32-entry x 32-bit dual-read single-write register file with `x0` hardwired to zero, immediate decoder (I, S, B, U, J formats), and control logic generation.
- **EX (Execute):** 32-bit ALU (ADD, SUB, SLL, SLT, SLTU, XOR, SRL, SRA, OR, AND), branch condition evaluator, operand bypass multiplexers, and target address generation.
- **MEM (Memory Access):** Data memory stage supporting byte/halfword/word alignment, sign/zero extension (`LB`, `LH`, `LW`, `LBU`, `LHU`), and byte-enable strobe generation (`SB`, `SH`, `SW`).
- **WB (Writeback):** Writeback multiplexer selecting ALU results, memory load data, or return link addresses (`PC+4`) for register file commit.

---

## Hardware Hazard Resolution

### 1. Data Forwarding Unit (Bypass Network)
Data hazards caused by Read-After-Write (RAW) dependencies are resolved in hardware without inserting pipeline bubbles:

| Hazard Condition | Active Detection Rule | Forwarding Action |
| :--- | :--- | :--- |
| **EX-to-EX Forwarding** | `(EX/MEM.rd == ID/EX.rs1/rs2) && (EX/MEM.RegWrite) && (!EX/MEM.MemRead) && (rd != 0)` | Forwards ALU result directly from `EX/MEM` to ALU operand inputs. |
| **MEM-to-EX Forwarding** | `(MEM/WB.rd == ID/EX.rs1/rs2) && (MEM/WB.RegWrite) && (rd != 0)` | Forwards final writeback data from `MEM/WB` to ALU operand inputs. |
| **MEM-Stage Store Bypass** | `(MEM/WB.rd == EX/MEM.rs2) && (MEM/WB.RegWrite) && (EX/MEM.MemWrite) && (rd != 0)` | Forwards writeback data to `dmem_wdata` for back-to-back load/store instructions. |

### 2. Load-Use Hazard Interlock
Because memory load data is available only after the MEM stage, dependent instructions following a load require a single-cycle stall bubble:
- **Detection:** `(ID/EX.MemRead) && (ID/EX.rd != 0) && (((ID/EX.rd == IF/ID.rs1) && IF/ID.uses_rs1) || ((ID/EX.rd == IF/ID.rs2) && IF/ID.uses_rs2))`
- **False Stall Elimination:** Instructions that do not read `rs1`/`rs2` (such as `LUI`, `AUIPC`, `JAL`) or instructions reading only `rs1` (I-type) are explicitly qualified with `uses_rs1` and `uses_rs2` decode flags.
- **Hardware Action:**
  1. Freezes the Program Counter (`pc_stall = 1`).
  2. Freezes the IF/ID pipeline register (`if_id_stall = 1`).
  3. Injects a single-cycle NOP bubble into the ID/EX pipeline register (`id_ex_flush = 1`).

### 3. Control Hazards & Branch Redirection
- Conditional branches (`BEQ`, `BNE`, `BLT`, `BGE`, `BLTU`, `BGEU`) and unconditional jumps (`JAL`, `JALR`) are resolved in the **Execute (EX)** stage.
- On a taken branch or jump, a 2-cycle pipeline flush (`if_id_flush = 1`, `id_ex_flush = 1`) clears speculatively fetched instructions and redirects the PC to the target address.

---

## Directory Structure

```text
titan-rv32i/
|-- Makefile                 # Simulation and regression runner
|-- LICENSE                  # MIT License
|-- README.md                # Architecture and simulation documentation
|-- rtl/
|   |-- rv32i_pkg.sv         # Global enums, opcodes, and pipeline types
|   |-- rv32i_core.sv        # Top-level 5-stage pipelined processor core
|   |-- fetch_stage.sv       # Stage 1: Program counter & branch redirection
|   |-- if_id_reg.sv         # IF/ID pipeline register (with stall and flush)
|   |-- decode_stage.sv      # Stage 2: Control decoder & immediate generator
|   |-- reg_file.sv          # 32x32 general purpose register file
|   |-- id_ex_reg.sv         # ID/EX pipeline register (with flush)
|   |-- execute_stage.sv     # Stage 3: ALU, branch unit, forwarding multiplexers
|   |-- alu.sv               # Synthesizable 32-bit arithmetic logic unit
|   |-- branch_unit.sv       # Branch and jump condition evaluation
|   |-- ex_mem_reg.sv        # EX/MEM pipeline register
|   |-- memory_stage.sv      # Stage 4: Byte/halfword masking & sign-extension
|   |-- mem_wb_reg.sv        # MEM/WB pipeline register
|   |-- writeback_stage.sv   # Stage 5: Writeback multiplexer
|   |-- hazard_unit.sv       # Load-use hazard detection unit
|   `-- forwarding_unit.sv   # RAW data forwarding bypass unit
|-- tb/
|   |-- tb_rv32i_core.sv     # Testbench with retirement monitor and cycle counter
|   `-- dmem_imem.sv         # Dual-port instruction and data memory model
|-- tests/
|   |-- program_basic.hex    # ALU arithmetic and immediate instruction test
|   |-- program_hazards.hex  # Back-to-back RAW data forwarding test
|   |-- program_load_use.hex # Load-use hazard 1-cycle stall interlock test
|   |-- program_loop.hex     # Branch loop test (computes sum 1..9 = 45 in x10)
|   |-- program_corner_cases.hex # Edge-case microarchitectural test suite
|   `-- test_programs.py     # Assembler script to assemble test programs into hex
`-- scripts/
    |-- run_sim.sh           # Linux/macOS simulation shell script
    |-- run_sim.ps1          # Windows PowerShell simulation runner
    `-- view_wave.ps1        # GTKWave launcher for waveform inspection
```

---

## Verification & Simulation

### Prerequisites
- **Icarus Verilog (`iverilog`)** v12+ with IEEE 1800-2012 support
- **GTKWave** for inspecting waveform traces
- `make` (Linux/macOS) or PowerShell (Windows)

### Running Simulation

#### Using Make (Linux/macOS/WSL)
```bash
# Run default test (branch loop)
make sim

# Run specific test suite
make sim TEST=basic
make sim TEST=hazards
make sim TEST=load_use
make sim TEST=loop
make sim TEST=corner_cases

# View waveforms in GTKWave
make wave
```

#### Using PowerShell (Windows)
```powershell
# Run basic arithmetic test
.\scripts\run_sim.ps1 -Test basic

# Run RAW data hazard forwarding test
.\scripts\run_sim.ps1 -Test hazards

# Run load-use interlock stall test
.\scripts\run_sim.ps1 -Test load_use

# Run loop test
.\scripts\run_sim.ps1 -Test loop

# Run corner case verification
.\scripts\run_sim.ps1 -Test corner_cases

# Open GTKWave
.\scripts\view_wave.ps1
```

### Sample Simulation Output (`program_loop.hex`)

```text
=================================================================
   TITAN-RV32I: 5-Stage Pipelined RISC-V Verification Suite      
=================================================================
[TB] Reset de-asserted. Processor running at 100 MHz...
[T=065000 ns | Cycle 0004] RETIRE: PC=0x00000000 | x01 <= 0x00000001 (1)
[T=075000 ns | Cycle 0005] RETIRE: PC=0x00000004 | x02 <= 0x0000000a (10)
[T=085000 ns | Cycle 0006] RETIRE: PC=0x00000008 | x10 <= 0x00000000 (0)
[T=095000 ns | Cycle 0007] RETIRE: PC=0x0000000c | x10 <= 0x00000001 (1)
[T=105000 ns | Cycle 0008] RETIRE: PC=0x00000010 | x01 <= 0x00000002 (2)
...
[T=495000 ns | Cycle 0047] RETIRE: PC=0x0000000c | x10 <= 0x0000002d (45)
[T=505000 ns | Cycle 0048] RETIRE: PC=0x00000010 | x01 <= 0x0000000a (10)

=================================================================
                EXECUTION SUMMARY & BENCHMARKS                   
=================================================================
Total Simulated Cycles:     500
Total Instructions Retired: 48
Instructions Per Cycle:     0.096 IPC

Final Register Dump:
  x01 (i / counter)  = 10 (0x0000000a)
  x02 (loop limit)   = 10 (0x0000000a)
  x10 (accumulator)  = 45 (0x0000002d)   <-- PASS (Sum of 1 to 9)
=================================================================
```

---

## Synthesis & Implementation

- **Language Standard:** IEEE 1800-2012 SystemVerilog.
- **Design Partitioning:** Fully synchronous registered boundaries between stages. Combinational logic is cleanly contained within `always_comb` blocks.
- **Clock & Reset:** Single clock domain with active-low asynchronous reset (`rst_n`), compatible with FPGA reset topologies and ASIC standard cell libraries.
- **Target Synthesizers:** Compatible with Synopsys Design Compiler, Cadence Genus, Vivado Synthesis, and open-source flows (Yosys / OpenLane).
