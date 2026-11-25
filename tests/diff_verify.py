# ==============================================================================
# Project: Titan-RV32I SoC
# Script:  diff_verify.py
# Description: Golden Python RV32I Reference Simulator (ISS) & Constrained-Random
#              Differential Verification Engine. Generates randomized RV32I
#              programs with dense forwarding/branch/memory hazards, runs both
#              Python ISS and RTL simulation (vvp), and compares every retired
#              instruction (PC, rd, data) 1-for-1.
# ==============================================================================

import os
import random
import subprocess
import sys
import tempfile
import shutil
from typing import List, Tuple

from rv32i_asm import ProgramBuilder, enc_r, enc_i, enc_s, enc_b, enc_u, enc_j

default_vvp = os.path.expanduser(r"~\iverilog\app\bin\vvp.exe")
VVP_EXE = os.environ.get("VVP_EXE", "") or (default_vvp if os.path.exists(default_vvp) else shutil.which("vvp") or "vvp")
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SIM_VVP = os.path.join(ROOT, "sim.vvp")


def s32(v: int) -> int:
    v &= 0xFFFFFFFF
    return v - 0x100000000 if (v & 0x80000000) else v


def sext(v: int, bits: int) -> int:
    sign = 1 << (bits - 1)
    v &= (1 << bits) - 1
    return v - (1 << bits) if (v & sign) else v


class GoldenRV32I:
    """Bit-accurate RV32I behavioral golden reference model."""

    def __init__(self, words: List[int]) -> None:
        self.mem = bytearray(16384)
        for i, w in enumerate(words):
            self.mem[4 * i : 4 * i + 4] = (w & 0xFFFFFFFF).to_bytes(4, "little")
        self.regs = [0] * 32
        self.pc = 0
        self.trace: List[Tuple[int, int, int, int]] = []  # (pc, rd, data, wen)
        self.tohost = None

    def read_u32(self, addr: int) -> int:
        return int.from_bytes(self.mem[addr : addr + 4], "little")

    def write_u8(self, addr: int, val: int) -> None:
        self.mem[addr] = val & 0xFF

    def write_u16(self, addr: int, val: int) -> None:
        self.mem[addr : addr + 2] = (val & 0xFFFF).to_bytes(2, "little")

    def write_u32(self, addr: int, val: int) -> None:
        if addr == 0x30000000:
            self.tohost = val & 0xFFFFFFFF
            return
        self.mem[addr : addr + 4] = (val & 0xFFFFFFFF).to_bytes(4, "little")

    def run(self, max_steps: int = 5000) -> None:
        for _ in range(max_steps):
            if self.tohost is not None:
                return
            instr = self.read_u32(self.pc)
            opcode = instr & 0x7F
            rd = (instr >> 7) & 0x1F
            funct3 = (instr >> 12) & 0x7
            rs1 = (instr >> 15) & 0x1F
            rs2 = (instr >> 20) & 0x1F
            funct7 = (instr >> 25) & 0x7F

            next_pc = (self.pc + 4) & 0xFFFFFFFF
            wen = 0
            wdata = 0

            v1 = self.regs[rs1]
            v2 = self.regs[rs2]

            if opcode == 0x33:  # OP
                wen = 1
                shamt = v2 & 0x1F
                if funct3 == 0x0:
                    wdata = (v1 - v2) if funct7 == 0x20 else (v1 + v2)
                elif funct3 == 0x1:
                    wdata = v1 << shamt
                elif funct3 == 0x2:
                    wdata = 1 if s32(v1) < s32(v2) else 0
                elif funct3 == 0x3:
                    wdata = 1 if v1 < v2 else 0
                elif funct3 == 0x4:
                    wdata = v1 ^ v2
                elif funct3 == 0x5:
                    wdata = (s32(v1) >> shamt) if funct7 == 0x20 else (v1 >> shamt)
                elif funct3 == 0x6:
                    wdata = v1 | v2
                elif funct3 == 0x7:
                    wdata = v1 & v2
            elif opcode == 0x13:  # OP_IMM
                wen = 1
                imm = sext(instr >> 20, 12)
                shamt = (instr >> 20) & 0x1F
                if funct3 == 0x0:
                    wdata = v1 + imm
                elif funct3 == 0x1:
                    wdata = v1 << shamt
                elif funct3 == 0x2:
                    wdata = 1 if s32(v1) < imm else 0
                elif funct3 == 0x3:
                    wdata = 1 if v1 < (imm & 0xFFFFFFFF) else 0
                elif funct3 == 0x4:
                    wdata = v1 ^ (imm & 0xFFFFFFFF)
                elif funct3 == 0x5:
                    wdata = (s32(v1) >> shamt) if (funct7 == 0x20) else (v1 >> shamt)
                elif funct3 == 0x6:
                    wdata = v1 | (imm & 0xFFFFFFFF)
                elif funct3 == 0x7:
                    wdata = v1 & (imm & 0xFFFFFFFF)
            elif opcode == 0x37:  # LUI
                wen = 1
                wdata = instr & 0xFFFFF000
            elif opcode == 0x17:  # AUIPC
                wen = 1
                wdata = (self.pc + (instr & 0xFFFFF000)) & 0xFFFFFFFF
            elif opcode == 0x6F:  # JAL
                wen = 1
                wdata = next_pc
                imm = (
                    (((instr >> 31) & 1) << 20)
                    | (((instr >> 12) & 0xFF) << 12)
                    | (((instr >> 20) & 1) << 11)
                    | (((instr >> 21) & 0x3FF) << 1)
                )
                next_pc = (self.pc + sext(imm, 21)) & 0xFFFFFFFF
            elif opcode == 0x67:  # JALR
                wen = 1
                wdata = next_pc
                imm = sext(instr >> 20, 12)
                next_pc = ((v1 + imm) & ~1) & 0xFFFFFFFF
            elif opcode == 0x63:  # BRANCH
                imm = (
                    (((instr >> 31) & 1) << 12)
                    | (((instr >> 7) & 1) << 11)
                    | (((instr >> 25) & 0x3F) << 5)
                    | (((instr >> 8) & 0xF) << 1)
                )
                off = sext(imm, 13)
                taken = False
                if funct3 == 0x0:   taken = (v1 == v2)
                elif funct3 == 0x1: taken = (v1 != v2)
                elif funct3 == 0x4: taken = (s32(v1) < s32(v2))
                elif funct3 == 0x5: taken = (s32(v1) >= s32(v2))
                elif funct3 == 0x6: taken = (v1 < v2)
                elif funct3 == 0x7: taken = (v1 >= v2)
                if taken:
                    next_pc = (self.pc + off) & 0xFFFFFFFF
            elif opcode == 0x03:  # LOAD
                wen = 1
                addr = (v1 + sext(instr >> 20, 12)) & 0xFFFFFFFF
                if funct3 == 0x0:   wdata = sext(self.mem[addr], 8)
                elif funct3 == 0x1: wdata = sext(int.from_bytes(self.mem[addr:addr+2], "little"), 16)
                elif funct3 == 0x2: wdata = self.read_u32(addr)
                elif funct3 == 0x4: wdata = self.mem[addr]
                elif funct3 == 0x5: wdata = int.from_bytes(self.mem[addr:addr+2], "little")
            elif opcode == 0x23:  # STORE
                imm = (((instr >> 25) & 0x7F) << 5) | ((instr >> 7) & 0x1F)
                addr = (v1 + sext(imm, 12)) & 0xFFFFFFFF
                if funct3 == 0x0:   self.write_u8(addr, v2)
                elif funct3 == 0x1: self.write_u16(addr, v2)
                elif funct3 == 0x2: self.write_u32(addr, v2)
            else:
                raise ValueError(f"Unsupported opcode {opcode:#x} at PC={self.pc:#x}")

            wdata &= 0xFFFFFFFF
            eff_wen = 1 if (wen and rd != 0) else 0
            eff_data = wdata if eff_wen else (self.regs[rd] if (wen and rd == 0) else 0)
            if eff_wen:
                self.regs[rd] = wdata

            # Record retired architectural state
            self.trace.append((self.pc, rd, wdata if eff_wen else 0, eff_wen))
            self.pc = next_pc

        raise TimeoutError("Golden ISS hit max_steps without TOHOST write")


def generate_random_program(seed: int, n_blocks: int = 45) -> List[int]:
    """Generates a valid randomized RV32I stress program using safe data memory (0x2000..0x20FF)."""
    rng = random.Random(seed)
    p = ProgramBuilder()

    # Reserve x30 as data center pointer (0x2020) so negative & positive offsets [-32..+31]
    # both stay strictly inside safe RAM window [0x2000..0x203F].
    p.lui("x30", 0x00002)
    p.addi("x30", "x30", 32) # x30 = 0x2020

    # Seed initial registers & memory region so loads never read X
    for r in range(1, 13):
        p.addi(r, "x0", rng.randint(-1024, 1023))
    for off in range(-32, 32, 4):
        src = rng.randint(1, 12)
        p.sw(src, "x30", off)

    for b in range(n_blocks):
        # 4-6 random ALU/Upper/Memory ops per basic block
        for _ in range(rng.randint(4, 6)):
            kind = rng.choice(["op", "imm", "lui", "auipc", "load", "store"])
            rd = rng.randint(0, 12)
            rs1 = rng.randint(0, 12)
            rs2 = rng.randint(0, 12)
            if kind == "op":
                op_fn = rng.choice([p.add, p.sub, p.sll, p.slt, p.sltu, p.xor, p.srl, p.sra, p.or_, p.and_])
                op_fn(rd, rs1, rs2)
            elif kind == "imm":
                f = rng.choice(["addi", "slti", "sltiu", "xori", "ori", "andi", "slli", "srli", "srai"])
                if f in ("slli", "srli", "srai"):
                    getattr(p, f)(rd, rs1, rng.randint(0, 31))
                else:
                    getattr(p, f)(rd, rs1, rng.randint(-2048, 2047))
            elif kind == "lui":
                p.lui(rd, rng.randint(0, 0xFFFFF))
            elif kind == "auipc":
                p.auipc(rd, rng.randint(0, 0x000FF))
            elif kind == "load":
                lf = rng.choice(["lb", "lbu", "lh", "lhu", "lw"])
                if lf == "lw":
                    off = rng.randrange(-32, 32, 4)
                elif lf in ("lh", "lhu"):
                    off = rng.randrange(-32, 32, 2)
                else:
                    off = rng.randint(-32, 31)
                getattr(p, lf)(rd, "x30", off)
            elif kind == "store":
                sf = rng.choice(["sb", "sh", "sw"])
                if sf == "sw":
                    off = rng.randrange(-32, 32, 4)
                elif sf == "sh":
                    off = rng.randrange(-32, 32, 2)
                else:
                    off = rng.randint(-32, 31)
                getattr(p, sf)(rs2, "x30", off)

        # Control-flow stress at end of each block (forward branch, JAL, or JALR)
        cf = rng.choice(["branch", "jal", "jalr"])
        lbl = f"blk_{b}_skip"
        target_lbl = f"blk_{b}_next"
        if cf == "branch":
            bf = rng.choice([p.beq, p.bne, p.blt, p.bge, p.bltu, p.bgeu])
            bf(rng.randint(1, 12), rng.randint(1, 12), target_lbl)
            p.addi(rng.randint(1, 12), rng.randint(1, 12), rng.randint(-16, 15))
            p.label(target_lbl)
        elif cf == "jal":
            p.jal(rng.randint(0, 12), target_lbl)
            p.addi(rng.randint(1, 12), rng.randint(1, 12), rng.randint(-16, 15))
            p.label(target_lbl)
        else:
            p.la("x29", target_lbl)
            p.jalr(rng.randint(0, 12), "x29", 0)
            p.addi(rng.randint(1, 12), rng.randint(1, 12), rng.randint(-16, 15))
            p.label(target_lbl)

    p.pass_test()
    return p.build()


def run_differential_test(seeds: List[int]) -> None:
    if not os.path.exists(SIM_VVP):
        print(f"[ERROR] Compiled simulation binary missing: {SIM_VVP}")
        sys.exit(1)

    total_instrs = 0
    with tempfile.TemporaryDirectory() as tmpdir:
        for seed in seeds:
            words = generate_random_program(seed=seed)
            hex_path = os.path.join(tmpdir, f"fuzz_{seed}.hex")
            trace_path = os.path.join(tmpdir, f"trace_{seed}.log")

            with open(hex_path, "w") as f:
                for w in words:
                    f.write(f"{w:08x}\n")

            # Run Golden Reference Model
            iss = GoldenRV32I(words)
            iss.run(max_steps=5000)

            # Run RTL Simulation
            cmd = [
                VVP_EXE,
                SIM_VVP,
                "+NO_VCD",
                "+QUIET",
                f"+HEX_FILE={hex_path.replace(os.sep, '/')}",
                f"+TRACE_LOG={trace_path.replace(os.sep, '/')}",
                "+MAX_CYCLES=10000",
            ]
            proc = subprocess.run(cmd, capture_output=True, text=True)
            if proc.returncode != 0:
                print(f"[FAIL] RTL sim failed on seed={seed}:\n{proc.stdout}\n{proc.stderr}")
                sys.exit(1)

            # Parse RTL retirement trace
            rtl_trace = []
            with open(trace_path, "r") as f:
                for line in f:
                    parts = line.strip().split()
                    if not parts:
                        continue
                    if parts[0] == "T":
                        print(f"[FAIL] Unexpected RTL TRAP on seed={seed}: {line.strip()}")
                        sys.exit(1)
                    if parts[0] == "R":
                        pc = int(parts[1], 16)
                        rd = int(parts[2])
                        data = int(parts[3], 16)
                        wen = int(parts[4])
                        rtl_trace.append((pc, rd, data, wen))

            # Compare instruction-by-instruction until TOHOST write
            # Note: RTL stops 4 cycles after TOHOST store hits EX; compare up to len(iss.trace)
            if len(rtl_trace) < len(iss.trace):
                print(f"[FAIL] Seed {seed}: RTL retired fewer instructions ({len(rtl_trace)}) than Golden ISS ({len(iss.trace)})")
                sys.exit(1)

            for idx, (exp_pc, exp_rd, exp_data, exp_wen) in enumerate(iss.trace):
                got_pc, got_rd, got_data, got_wen = rtl_trace[idx]
                if got_pc != exp_pc or got_wen != exp_wen or (exp_wen and (got_rd != exp_rd or got_data != exp_data)):
                    print(f"[MISMATCH] Seed={seed} Step={idx}")
                    print(f"  Golden ISS: PC=0x{exp_pc:08x} wen={exp_wen} rd=x{exp_rd} data=0x{exp_data:08x}")
                    print(f"  RTL Core  : PC=0x{got_pc:08x} wen={got_wen} rd=x{got_rd} data=0x{got_data:08x}")
                    sys.exit(1)

            total_instrs += len(iss.trace)
            print(f"[DIFF PASS] Seed {seed:4d} | {len(iss.trace):4d} retired instructions matched 1-for-1 (PC, rd, data)")

    print(f"\n[SUCCESS] Differential verification passed across {len(seeds)} seeds ({total_instrs} dynamic instructions)!")


if __name__ == "__main__":
    run_differential_test([101 + 101 * i for i in range(15)])
