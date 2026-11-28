# Titan-RV32I: 5-Stage Pipelined RV32I + Zicsr RISC-V SoC

[![HDL - SystemVerilog](https://img.shields.io/badge/HDL-SystemVerilog%20(IEEE%201800--2012)-blue.svg)](#)
[![ISA - RV32I + Zicsr](https://img.shields.io/badge/ISA-RISC--V%20RV32I%20%2B%20Zicsr-orange.svg)](#)
[![Sim - Icarus Verilog 12](https://img.shields.io/badge/Sim-Icarus%20Verilog%2012.0%20%7C%20GTKWave-green.svg)](#)

A synthesizable **5-stage in-order pipelined RISC-V (`RV32I` + `Zicsr` + Machine-Mode Traps)** processor and System-on-Chip (`titan_soc`) implemented in IEEE 1800-2012 SystemVerilog, paired with a self-checking SoC testbench, UART serial receiver monitor, and differential verification against a Golden Python Reference ISS.

---

## Architecture Overview

```mermaid
flowchart LR
    IF["IF: Fetch PC<br/>(Registered IMem Addr)"] --> IFID["IF/ID + Valid Gate<br/>(Sync IMem Read)"]
    IFID --> ID["ID: Strict RV32I+Zicsr Decode<br/>& 32x32 RegFile (WB Write-Through)"]
    ID --> IDEX["ID/EX<br/>Pipeline Reg"]
    IDEX --> EX["EX: ALU, Branch Eval,<br/>CSR/Trap Unit & DMem Req"]
    EX --> EXMEM["EX/MEM<br/>Pipeline Reg"]
    EXMEM --> MEM["MEM: Load Masking<br/>(LB/LH/LW/LBU/LHU)"]
    MEM --> MEMWB["MEM/WB<br/>Pipeline Reg"]
    MEMWB --> WB["WB: Reg Writeback<br/>& minstret Retire"]

    EXMEM -.->|"FWD_MEM (!MemRead)"| EX
    MEMWB -.->|"FWD_WB"| EX
    ID -.->|"uses_rs1 / uses_rs2"| HAZ["Hazard & Redirect Unit"]
    EX -.->|"Branch / JAL / JALR / Trap / MRET"| HAZ
```

### Core & SoC Features

* **Full RV32I Base ISA + Strict Illegal Instruction Detection:** Every `funct7` and `funct3` field is checked in [`rtl/decode_stage.sv`](rtl/decode_stage.sv) so unsupported opcodes (e.g., RV32M `MUL`) trap cleanly instead of silently aliasing to `ADD`.
* **Machine-Mode Privilege (`Zicsr` + Precise Traps):** Implemented in [`rtl/csr_unit.sv`](rtl/csr_unit.sv) and [`rtl/execute_stage.sv`](rtl/execute_stage.sv):
  * Instructions: `CSRRW`, `CSRRS`, `CSRRC`, `CSRRWI`, `CSRRSI`, `CSRRCI`, `ECALL`, `EBREAK`, `MRET`, `FENCE`, `WFI`.
  * CSRs: `mstatus`, `mie`, `mtvec` (Direct & Vectored), `mscratch`, `mepc`, `mcause`, `mtval`, `mip`, 64-bit `mcycle`/`mcycleh`, 64-bit `minstret`/`minstreth`, `mvendorid`, `marchid`, `mimpid`, `mhartid`.
  * Traps: Instruction misaligned (`0`), illegal instruction (`2`), breakpoint (`3`), load misaligned (`4`), store misaligned (`6` — suppresses memory writes so stores never corrupt RAM), M-mode `ecall` (`11`), and CLINT machine timer interrupts (`0x8000_0007`).
* **1-Cycle Synchronous Memory + Global Backpressure:**
  * [`rtl/sync_ram.sv`](rtl/sync_ram.sv) models genuine 1-cycle synchronous dual-port FPGA Block RAM / ASIC SRAM read/write timing (zero combinational RAM reads).
  * `imem_stall` and `dmem_stall` freeze all five pipeline stages cleanly for multi-cycle peripheral wait states without corrupting in-flight instructions or `minstret`.
* **Memory-Mapped SoC ([`rtl/titan_soc.sv`](rtl/titan_soc.sv)):**
  * `0x0000_0000 – 0x0000_3FFF`: 16 KB Dual-Port Synchronous RAM
  * `0x1000_0000 – 0x1000_0008`: 8N1 Hardware [`rtl/uart_tx.sv`](rtl/uart_tx.sv) (TX data, busy status, baud divider)
  * `0x2000_0000 – 0x2000_000F`: 64-bit [`rtl/clint_timer.sv`](rtl/clint_timer.sv) (`mtime` / `mtimecmp`)
  * `0x3000_0000`: `TOHOST` verification exit register (`1` = PASS)
  * `0x4000_0000`: 3-cycle wait-state scratchpad peripheral (exercises `dmem_stall`)

---

## Directory Layout

```text
titan-rv32i/
├── rtl/
│   ├── rv32i_pkg.sv         # ISA opcodes, ALU/CSR enums, trap causes
│   ├── titan_soc.sv         # SoC top: core + RAM + UART + CLINT + MMIO mux
│   ├── rv32i_core.sv        # 5-stage RV32I + Zicsr core
│   ├── fetch_stage.sv       # Registered IMem address & redirect mux
│   ├── if_id_reg.sv         # IF/ID PC & valid-gating register
│   ├── decode_stage.sv      # Strict decoder + rs1/rs2 usage flags
│   ├── reg_file.sv          # 32x32 register file (x0 hardwired, WB bypass)
│   ├── id_ex_reg.sv         # ID/EX pipeline register (stall/flush)
│   ├── csr_unit.sv          # M-mode CSRs, trap entry/MRET, mcycle/minstret
│   ├── execute_stage.sv     # ALU, branch unit, DMem request, trap resolver
│   ├── alu.sv               # 32-bit combinational ALU
│   ├── branch_unit.sv       # Signed/unsigned branch comparator & JAL/JALR
│   ├── ex_mem_reg.sv        # EX/MEM pipeline register
│   ├── memory_stage.sv      # Load byte/halfword alignment & sign extension
│   ├── mem_wb_reg.sv        # MEM/WB pipeline register
│   ├── writeback_stage.sv   # WB mux
│   ├── hazard_unit.sv       # Load-use stall + redirect flush arbitration
│   ├── forwarding_unit.sv   # EX/MEM (!load) & MEM/WB forwarding control
│   ├── sync_ram.sv          # 16 KB 1-cycle synchronous dual-port RAM
│   ├── uart_tx.sv           # Synthesizable 8N1 serial UART transmitter
│   └── clint_timer.sv       # 64-bit mtime / mtimecmp timer interrupt unit
├── tb/
│   └── tb_rv32i_core.sv     # Self-checking TOHOST testbench + 8N1 UART RX + trace dump
├── tests/
│   ├── rv32i_asm.py         # Symbolic two-pass RV32I + Zicsr assembler
│   ├── test_programs.py     # Directed & firmware test generator
│   ├── diff_verify.py       # Golden Python RV32I ISS & differential fuzzer
│   └── program_*.hex        # Self-checking test firmware images
└── scripts/
    ├── run_all.ps1          # Compiles (-g2012 -Wall), runs 5 directed suites + 15 fuzz seeds
    ├── run_sim.ps1          # Runs a single named suite and writes waveform.vcd
    └── view_wave.ps1        # Opens waveform.vcd in GTKWave
```

---

## Verification & Simulation

All verification suites terminate via hardware `TOHOST` checks, `UART` serial framing checks, and watchdog timeouts (failures invoke `$fatal(1)` and return a non-zero exit code).

### Run the Full Regression Suite

```powershell
.\scripts\run_all.ps1
```

This executes:
1. **Clean compilation** via `iverilog -g2012 -Wall` (0 errors, 0 warnings).
2. **5 Self-Checking Directed Firmware Suites:**
   * `full_isa`: Exercises all 37 RV32I base instructions (`R/I/S/B/U/J` types, edge boundaries, `JALR` bit-0 masking, byte/halfword lanes, `x0` write immunity).
   * `hazards_complete`: Back-to-back RAW forwarding (`EX->EX`, `MEM->EX`, `WB->ID`), load-use stalls on `ALU`/`BEQ`/`JALR`/`SW`, zero false-stall check on `LW -> LUI` via `mcycle`, and 3-cycle wait-state `dmem_stall` backpressure + `minstret` accuracy.
   * `csr_traps`: `CSRRW/S/C/I`, read-only CSR protection, illegal instruction traps, `ECALL`, `EBREAK`, misaligned load/store/JALR traps, `MRET`, and live CLINT timer interrupts.
   * `loop`: Branch loop correctness (`sum(1..9) == 45`).
   * `uart_firmware`: Stack-based function calls computing `fib(10) = 55` and signed bubble sort in RAM, printing `"TITAN-RV32I OK FIB=55 SORT=-9,-1,0,3,7,12,42,99\n"` over `uart_tx_pin` verified by the testbench's behavioral 8N1 UART receiver.
3. **Differential Verification (`diff_verify.py`):**
   * Compares retired instructions (`PC`, `rd`, `wdata`, `wen`) 1-for-1 against an independent Golden Python RV32I Reference ISS across 15 randomized seeds (>5,000 dynamic instructions with dense hazards, loads/stores with signed offsets, and random branches/jumps).

### Run a Single Suite (with Waveform Capture)

```powershell
.\scripts\run_sim.ps1 -Test uart_firmware -ExpectUart "TITAN-RV32I OK FIB=55 SORT=-9,-1,0,3,7,12,42,99`n"
.\scripts\view_wave.ps1
```

---

## Current Limitations & Honest Status

* **Synthesis / Timing Closure:** Not yet run. No Vivado, Quartus, or Yosys/OpenLane synthesis, LUT/FF area report, or post-route `Fmax` static timing number is claimed here until physically executed on vendor EDA tools.
* **Privilege / ISA Scope:** Machine-mode `RV32I` + `Zicsr` only (no Supervisor/User modes, no MMU, no `M`/`A`/`F`/`C` extensions). `FENCE` and `WFI` execute as in-order NOPs.
* **RISC-V Official `riscv-tests` ELFs:** Traps/CSRs and `TOHOST` are wired cleanly to support ELF compliance flows, but running upstream `riscv-tests` requires a `riscv32-unknown-elf-gcc` cross-compiler toolchain not bundled in this repo.
