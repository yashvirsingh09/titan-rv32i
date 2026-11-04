# ==============================================================================
# Project: Titan-RV32I Core
# Script:  test_programs.py
# Description: Generates standard machine code HEX files for RISC-V compliance tests.
# ==============================================================================

import os

def r_type(funct7, rs2, rs1, funct3, rd, opcode=0x33):
    return (funct7 << 25) | (rs2 << 20) | (rs1 << 15) | (funct3 << 12) | (rd << 7) | opcode

def i_type(imm, rs1, funct3, rd, opcode=0x13):
    imm = imm & 0xFFF
    return (imm << 20) | (rs1 << 15) | (funct3 << 12) | (rd << 7) | opcode

def s_type(imm, rs2, rs1, funct3=0x2, opcode=0x23):
    imm = imm & 0xFFF
    imm_11_5 = (imm >> 5) & 0x7F
    imm_4_0 = imm & 0x1F
    return (imm_11_5 << 25) | (rs2 << 20) | (rs1 << 15) | (funct3 << 12) | (imm_4_0 << 7) | opcode

def b_type(imm, rs2, rs1, funct3, opcode=0x63):
    imm = imm & 0x1FFE
    imm_12 = (imm >> 12) & 0x1
    imm_10_5 = (imm >> 5) & 0x3F
    imm_4_1 = (imm >> 1) & 0xF
    imm_11 = (imm >> 11) & 0x1
    return (imm_12 << 31) | (imm_10_5 << 25) | (rs2 << 20) | (rs1 << 15) | (funct3 << 12) | (imm_4_1 << 8) | (imm_11 << 7) | opcode

def u_type(imm, rd, opcode=0x37):
    return ((imm & 0xFFFFF) << 12) | (rd << 7) | opcode

def j_type(imm, rd, opcode=0x6F):
    imm = imm & 0x1FFFFE
    imm_20 = (imm >> 20) & 0x1
    imm_10_1 = (imm >> 1) & 0x3FF
    imm_11 = (imm >> 11) & 0x1
    imm_19_12 = (imm >> 12) & 0xFF
    return (imm_20 << 31) | (imm_19_12 << 12) | (imm_11 << 20) | (imm_10_1 << 21) | (rd << 7) | opcode

# Instructions
NOP = 0x00000013

def write_hex(filename, words):
    path = os.path.join(os.path.dirname(__file__), filename)
    with open(path, 'w') as f:
        for w in words:
            f.write(f"{w:08x}\n")
    print(f"Generated {filename} ({len(words)} instructions)")

# ------------------------------------------------------------------------------
# Test 1: Basic Arithmetic & Immediate Instructions
# ------------------------------------------------------------------------------
test_basic = [
    i_type(10, 0, 0, 1),       # addi x1, x0, 10
    i_type(20, 0, 0, 2),       # addi x2, x0, 20
    r_type(0, 2, 1, 0, 3),      # add  x3, x1, x2  (30)
    r_type(0x20, 1, 2, 0, 4),   # sub  x4, x2, x1  (10)
    r_type(0, 2, 1, 7, 5),      # and  x5, x1, x2  (0)
    r_type(0, 2, 1, 6, 6),      # or   x6, x1, x2  (30)
    r_type(0, 2, 1, 4, 7),      # xor  x7, x1, x2  (30)
    i_type(2, 1, 1, 8),        # slli x8, x1, 2   (40)
    r_type(0, 8, 3, 2, 9),      # slt  x9, x3, x8  (1)
    NOP, NOP, NOP, NOP, NOP
]
write_hex("program_basic.hex", test_basic)

# ------------------------------------------------------------------------------
# Test 2: RAW Forwarding (Tight Back-to-Back Dependencies)
# ------------------------------------------------------------------------------
test_hazards = [
    i_type(5, 0, 0, 1),        # addi x1, x0, 5
    i_type(10, 1, 0, 2),       # addi x2, x1, 10  -> tests EX-MEM forward (x2 = 15)
    r_type(0, 1, 2, 0, 3),      # add  x3, x2, x1  -> tests EX-MEM (x2) & MEM-WB (x1) forward (x3 = 20)
    r_type(0, 2, 3, 0, 4),      # add  x4, x3, x2  -> tests EX-MEM (x3) & MEM-WB (x2) forward (x4 = 35)
    r_type(0x20, 3, 4, 0, 5),   # sub  x5, x4, x3  -> tests EX-MEM (x4) & MEM-WB (x3) forward (x5 = 15)
    NOP, NOP, NOP, NOP, NOP
]
write_hex("program_hazards.hex", test_hazards)

# ------------------------------------------------------------------------------
# Test 3: Load-Use Hazard Interlock (Stall Insertion) & Memory Access
# ------------------------------------------------------------------------------
test_load_use = [
    i_type(0x42, 0, 0, 1),     # addi x1, x0, 0x42
    s_type(16, 1, 0, 2),       # sw   x1, 16(x0)      -> store 0x42 at addr 16
    NOP,
    i_type(16, 0, 2, 2, 0x03), # lw   x2, 16(x0)      -> load 0x42 into x2
    r_type(0, 1, 2, 0, 3),      # add  x3, x2, x1      -> LOAD-USE! Must stall 1 cycle! (x3 = 0x84 = 132)
    NOP, NOP, NOP, NOP, NOP
]
write_hex("program_load_use.hex", test_load_use)

# ------------------------------------------------------------------------------
# Test 4: Branching & Sum of 1 to 9 (45 / 0x2d into x10)
# ------------------------------------------------------------------------------
# Loop logic:
# 0x00: addi x1, x0, 1      (i = 1)
# 0x04: addi x2, x0, 10     (limit = 10)
# 0x08: addi x10, x0, 0     (sum = 0)
# 0x0C: add  x10, x10, x1   (sum += i)  <-- loop head
# 0x10: addi x1, x1, 1      (i++)
# 0x14: bne  x1, x2, -8     (if i != 10 branch back to 0x0C: offset = -8)
# 0x18: NOP
test_loop = [
    i_type(1, 0, 0, 1),        # 0x00: addi x1, x0, 1
    i_type(10, 0, 0, 2),       # 0x04: addi x2, x0, 10
    i_type(0, 0, 0, 10),       # 0x08: addi x10, x0, 0
    r_type(0, 1, 10, 0, 10),    # 0x0C: add  x10, x10, x1
    i_type(1, 1, 0, 1),        # 0x10: addi x1, x1, 1
    b_type(-8, 2, 1, 1),       # 0x14: bne  x1, x2, -8
    NOP, NOP, NOP, NOP, NOP
]
write_hex("program_loop.hex", test_loop)

# ------------------------------------------------------------------------------
# Test 5: Comprehensive Microarchitectural Corner Cases
# ------------------------------------------------------------------------------
# Tests:
# 1. LW followed immediately by SW (store data forwarding in MEM stage)
# 2. SW followed immediately by LW from same address (back-to-back store-load)
# 3. LW followed by LUI targeting same register (verifies no false load-use stall)
# 4. LW followed by BEQ (load-use stall with branch evaluation)
# 5. Halfword store and signed halfword load (SH / LH)
test_corner_cases = [
    # Case 1: Store-forwarding (LW immediately followed by SW)
    i_type(100, 0, 0, 1),        # 0x00: addi x1, x0, 100
    s_type(0x200, 1, 0, 2),      # 0x04: sw   x1, 0x200(x0)  (data addr 0x200 = 512)
    NOP,                         # 0x08: nop
    i_type(0x200, 0, 2, 2, 0x03),# 0x0C: lw   x2, 0x200(x0)
    s_type(0x210, 2, 0, 2),      # 0x10: sw   x2, 0x210(x0)  (immediate store-data forward!)
    NOP,                         # 0x14: nop
    i_type(0x210, 0, 2, 3, 0x03),# 0x18: lw   x3, 0x210(x0)  (verify mem[0x210] == 100)

    # Case 2: Store followed immediately by Load from same address (back-to-back store-load)
    i_type(222, 0, 0, 4),        # 0x1C: addi x4, x0, 222
    s_type(0x220, 4, 0, 2),      # 0x20: sw   x4, 0x220(x0)
    i_type(0x220, 0, 2, 5, 0x03),# 0x24: lw   x5, 0x220(x0)  (immediate load from same addr -> x5 = 222)

    # Case 3: LW followed by LUI with matching register index (must not false-stall)
    i_type(0x200, 0, 2, 6, 0x03),# 0x28: lw   x6, 0x200(x0)
    u_type(0x12345, 6, 0x37),    # 0x2C: lui  x6, 0x12345    (LUI uses NO rs1/rs2 -> no stall!)

    # Case 4: LW followed by BEQ on the loaded register
    i_type(77, 0, 0, 7),         # 0x30: addi x7, x0, 77
    s_type(0x230, 7, 0, 2),      # 0x34: sw   x7, 0x230(x0)
    NOP,                         # 0x38: nop
    i_type(0x230, 0, 2, 8, 0x03),# 0x3C: lw   x8, 0x230(x0)
    b_type(12, 7, 8, 0, 0x63),   # 0x40: beq  x8, x7, +12    (branch to 0x4C)
    i_type(999, 0, 0, 9),        # 0x44: addi x9, x0, 999    (MUST BE SKIPPED)
    NOP,                         # 0x48: nop
    i_type(777, 0, 0, 10),       # 0x4C: addi x10, x0, 777   (Branch destination!)

    # Case 5: Halfword store and signed load (SH and LH)
    i_type(291, 0, 0, 11),       # 0x50: addi x11, x0, 291
    s_type(0x240, 11, 0, 1),     # 0x54: sh   x11, 0x240(x0)
    NOP,                         # 0x58: nop
    i_type(0x240, 0, 1, 12, 0x03),# 0x5C: lh   x12, 0x240(x0)(x12 = 291)
    NOP, NOP, NOP, NOP, NOP
]
write_hex("program_corner_cases.hex", test_corner_cases)

print("All firmware hex files generated successfully.")
