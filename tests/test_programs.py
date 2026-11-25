# ==============================================================================
# Project: Titan-RV32I SoC
# Script:  test_programs.py
# Description: Generates self-checking RV32I + Zicsr firmware HEX suites:
#   1. program_full_isa.hex        - All 37 RV32I base instructions + edge cases
#   2. program_hazards_complete.hex- RAW, load-use, JALR/LUI, wait-state stall
#   3. program_csr_traps.hex       - Zicsr, exceptions, alignment, CLINT timer IRQ
#   4. program_loop.hex            - Branching arithmetic loop (sum 1..9 = 45)
#   5. program_uart_firmware.hex   - Stack-based subroutines, sort, fib, UART TX
# ==============================================================================

import os
from rv32i_asm import ProgramBuilder


def write_hex(filename: str, words) -> None:
    path = os.path.join(os.path.dirname(__file__), filename)
    with open(path, "w") as f:
        for w in words:
            f.write(f"{w & 0xFFFFFFFF:08x}\n")
    print(f"Generated {filename:32s} ({len(words)} words)")


# ------------------------------------------------------------------------------
# 1. FULL RV32I ISA COVERAGE (All 37 Base Instructions + Edge Cases)
# ------------------------------------------------------------------------------
def gen_full_isa() -> None:
    p = ProgramBuilder()

    # Check x0 immutability first
    p.addi("x0", "x0", 123)
    p.lui("x0", 0xABCDE)
    p.assert_eq("x0", 0, 2)

    # U-type: LUI & AUIPC
    p.lui("x1", 0x12345)
    p.assert_eq("x1", 0x12345000, 3)

    p.label("auipc_here")
    auipc_pc = p.pc
    p.auipc("x2", 0x00010)
    p.assert_eq("x2", auipc_pc + 0x00010000, 4)

    # I-type ALU: ADDI, SLTI, SLTIU, XORI, ORI, ANDI, SLLI, SRLI, SRAI
    p.addi("x3", "x0", -10)
    p.assert_eq("x3", 0xFFFFFFF6, 5)
    p.slti("x4", "x3", -5)       # -10 < -5 -> 1
    p.assert_eq("x4", 1, 6)
    p.slti("x4", "x3", -20)      # -10 < -20 -> 0
    p.assert_eq("x4", 0, 7)
    p.sltiu("x4", "x3", 1)       # 0xFFFFFFF6 <u 1 -> 0
    p.assert_eq("x4", 0, 8)
    p.sltiu("x4", "x0", -1)      # 0 <u 0xFFFFFFFF -> 1
    p.assert_eq("x4", 1, 9)

    p.li("x5", 0x00000F0F)
    p.xori("x6", "x5", 0x0FF)
    p.assert_eq("x6", 0x00000FF0, 10)
    p.ori("x6", "x5", 0x00F0)
    p.assert_eq("x6", 0x00000FFF, 11)
    p.andi("x6", "x5", 0x00AA)
    p.assert_eq("x6", 0x0000000A, 12)

    p.li("x7", 0x800000F0)
    p.slli("x8", "x7", 4)
    p.assert_eq("x8", 0x00000F00, 13)
    p.srli("x8", "x7", 4)
    p.assert_eq("x8", 0x0800000F, 14)
    p.srai("x8", "x7", 4)        # Sign bit must replicate!
    p.assert_eq("x8", 0xF800000F, 15)

    # R-type ALU: ADD, SUB, SLL, SLT, SLTU, XOR, SRL, SRA, OR, AND
    p.li("x10", 0x80000000)      # INT_MIN
    p.li("x11", 0x00000004)
    p.add("x12", "x10", "x11")
    p.assert_eq("x12", 0x80000004, 16)
    p.sub("x12", "x11", "x10")
    p.assert_eq("x12", 0x80000004, 17)
    p.sll("x12", "x11", "x11")   # 4 << 4 = 64
    p.assert_eq("x12", 64, 18)
    p.slt("x12", "x10", "x11")   # INT_MIN <s 4 -> 1
    p.assert_eq("x12", 1, 19)
    p.sltu("x12", "x10", "x11")  # 0x80000000 <u 4 -> 0
    p.assert_eq("x12", 0, 20)
    p.xor("x12", "x10", "x11")
    p.assert_eq("x12", 0x80000004, 21)
    p.srl("x12", "x10", "x11")   # 0x80000000 >> 4 -> 0x08000000
    p.assert_eq("x12", 0x08000000, 22)
    p.sra("x12", "x10", "x11")   # 0x80000000 >>> 4 -> 0xF8000000
    p.assert_eq("x12", 0xF8000000, 23)
    p.or_("x12", "x10", "x11")
    p.assert_eq("x12", 0x80000004, 24)
    p.and_("x12", "x10", "x11")
    p.assert_eq("x12", 0, 25)

    # Branches: BEQ, BNE, BLT, BGE, BLTU, BGEU (both taken and not-taken)
    p.li("x13", -5)
    p.li("x14", 5)

    p.beq("x13", "x14", "fail_branch")
    p.beq("x13", "x13", "b1")
    p.j("fail_branch")
    p.label("b1")

    p.bne("x13", "x13", "fail_branch")
    p.bne("x13", "x14", "b2")
    p.j("fail_branch")
    p.label("b2")

    p.blt("x14", "x13", "fail_branch")   # 5 <s -5 false
    p.blt("x13", "x14", "b3")            # -5 <s 5 true
    p.j("fail_branch")
    p.label("b3")

    p.bge("x13", "x14", "fail_branch")   # -5 >=s 5 false
    p.bge("x13", "x13", "b4")            # -5 >=s -5 true
    p.j("fail_branch")
    p.label("b4")

    p.bltu("x13", "x14", "fail_branch")  # 0xFFFFFFFB <u 5 false
    p.bltu("x14", "x13", "b5")           # 5 <u 0xFFFFFFFB true
    p.j("fail_branch")
    p.label("b5")

    p.bgeu("x14", "x13", "fail_branch")  # 5 >=u 0xFFFFFFFB false
    p.bgeu("x13", "x14", "b6")           # 0xFFFFFFFB >=u 5 true
    p.j("fail_branch")
    p.label("b6")

    # JAL & JALR (including bit-0 clearing!)
    p.jal("x1", "subroutine_1")
    p.label("jal_ret_expected")
    p.assert_eq("x15", 0xCAFE, 26)
    p.j("after_sub")

    p.label("subroutine_1")
    # Verify return address matches jal_ret_expected
    p.la("x16", "jal_ret_expected")
    p.beq("x1", "x16", "sub1_ra_ok")
    p.fail_test(27)
    p.label("sub1_ra_ok")
    p.li("x15", 0xCAFE)
    # Test JALR odd-address LSB masking (x1 | 1 -> must still jump to aligned ra!)
    p.ori("x1", "x1", 1)
    p.jalr("x17", "x1", 0)

    p.label("after_sub")

    # Memory Load/Store: SW, SH, SB across all byte/half lanes + LW, LH, LHU, LB, LBU
    p.li("x20", 0x2000) # Data RAM area
    p.li("x21", 0xA581B27F)
    p.sw("x21", "x20", 0)
    p.lw("x22", "x20", 0)
    p.assert_eq("x22", 0xA581B27F, 28)

    p.lb("x22", "x20", 0)   # 0x7F -> +127
    p.assert_eq("x22", 0x0000007F, 29)
    p.lb("x22", "x20", 1)   # 0xB2 -> sign-extended 0xFFFFFFB2
    p.assert_eq("x22", 0xFFFFFFB2, 30)
    p.lbu("x22", "x20", 1)  # 0xB2 -> zero-extended 0x000000B2
    p.assert_eq("x22", 0x000000B2, 31)
    p.lb("x22", "x20", 2)   # 0x81 -> sign-extended 0xFFFFFF81
    p.assert_eq("x22", 0xFFFFFF81, 32)
    p.lbu("x22", "x20", 3)  # 0xA5 -> 0x000000A5
    p.assert_eq("x22", 0x000000A5, 33)

    p.lh("x22", "x20", 0)   # 0xB27F -> sign-extended 0xFFFFB27F
    p.assert_eq("x22", 0xFFFFB27F, 34)
    p.lhu("x22", "x20", 0)  # 0xB27F -> 0x0000B27F
    p.assert_eq("x22", 0x0000B27F, 35)
    p.lh("x22", "x20", 2)   # 0xA581 -> 0xFFFFA581
    p.assert_eq("x22", 0xFFFFA581, 36)

    # SB and SH partial overwrites
    p.li("x23", 0x33)
    p.sb("x23", "x20", 1)   # Overwrite byte 1 with 0x33 -> 0xA581337F
    p.lw("x22", "x20", 0)
    p.assert_eq("x22", 0xA581337F, 37)

    p.li("x23", 0x1234)
    p.sh("x23", "x20", 2)   # Overwrite upper halfword -> 0x1234337F
    p.lw("x22", "x20", 0)
    p.assert_eq("x22", 0x1234337F, 38)

    p.fence()
    p.pass_test()

    p.label("fail_branch")
    p.fail_test(99)

    write_hex("program_full_isa.hex", p.build())


# ------------------------------------------------------------------------------
# 2. EXHAUSTIVE HAZARDS & WAIT-STATE STALL VERIFICATION
# ------------------------------------------------------------------------------
def gen_hazards_complete() -> None:
    p = ProgramBuilder()
    p.li("x20", 0x2000)

    # A. Tight RAW chain (EX->EX, MEM->EX, WB->ID regfile write-through)
    p.addi("x1", "x0", 5)
    p.addi("x2", "x1", 10)   # x2 = 15 (EX->EX)
    p.add("x3", "x2", "x1")  # x3 = 20 (EX->EX on x2, MEM->EX on x1)
    p.add("x4", "x3", "x2")  # x4 = 35
    p.add("x5", "x4", "x1")  # x5 = 40 (WB->ID write-through on x1!)
    p.assert_eq("x3", 20, 2)
    p.assert_eq("x4", 35, 3)
    p.assert_eq("x5", 40, 4)

    # B. Load-Use -> ALU (must insert 1 stall & forward from WB)
    p.li("x6", 0x42)
    p.sw("x6", "x20", 0)
    p.lw("x7", "x20", 0)
    p.add("x8", "x7", "x6")  # immediate consumer of LW!
    p.assert_eq("x8", 0x84, 5)

    # C. Load-Use -> SW (both as store data rs2 AND as base address rs1)
    p.lw("x9", "x20", 0)
    p.sw("x9", "x20", 4)     # immediate store of loaded value
    p.lw("x10", "x20", 4)
    p.assert_eq("x10", 0x42, 6)

    p.sw("x20", "x20", 8)
    p.lw("x11", "x20", 8)    # x11 = 0x2000
    p.sw("x8", "x11", 12)    # immediate store using loaded base address!
    p.lw("x12", "x20", 12)
    p.assert_eq("x12", 0x84, 7)

    # D. Store immediately followed by Load from SAME address
    p.li("x13", 0xDEADBEEF)
    p.sw("x13", "x20", 16)
    p.lw("x14", "x20", 16)   # back-to-back write then read
    p.assert_eq("x14", 0xDEADBEEF, 8)

    # E. Load-Use -> Branch Condition
    p.lw("x15", "x20", 16)
    p.beq("x15", "x13", "lw_branch_ok")
    p.fail_test(9)
    p.label("lw_branch_ok")

    # F. Load-Use -> JALR target!
    p.la("x16", "lw_jalr_target")
    p.sw("x16", "x20", 20)
    p.lw("x17", "x20", 20)
    p.jalr("x1", "x17", 0)   # immediate JALR on loaded register!
    p.fail_test(10)
    p.label("lw_jalr_target")

    # G. False-Stall Prevention Check: LW x6 followed by LUI x6 (mcycle delta must be 1!)
    p.csrrs("x21", "mcycle", "x0")
    p.lw("x6", "x20", 0)
    p.lui("x6", 0x55555)
    p.csrrs("x22", "mcycle", "x0")
    p.sub("x23", "x22", "x21")
    # In steady state: lw(1) + lui(1) + csrrs(1) = 3 cycles if ZERO false stall!
    p.assert_eq("x6", 0x55555000, 11)
    p.assert_eq("x23", 3, 12)

    # H. Multi-Cycle Wait-State Bus Stall Stress Test (0x4000_0000 slow peripheral)
    # Also verify hardware minstret vs mcycle accuracy across wait-state stalls!
    p.lui("x24", 0x40000)
    p.csrrs("x21", "mcycle", "x0")
    p.csrrs("x22", "minstret", "x0")
    p.lw("x25", "x24", 0)    # Reads reset value 0xCAFEBABE after 3 stall cycles
    p.addi("x26", "x25", 1)  # Immediately consumes stalled load data!
    p.csrrs("x23", "mcycle", "x0")
    p.csrrs("x29", "minstret", "x0")
    p.assert_eq("x26", 0xCAFEBABF, 13)

    # minstret only advances for real retired instructions, whereas mcycle includes 3 wait states + 1 load-use stall!
    p.sub("x21", "x23", "x21") # mcycle delta
    p.sub("x22", "x29", "x22") # minstret delta
    p.sub("x23", "x21", "x22") # stall cycles = mcycle_delta - minstret_delta >= 4
    p.addi("x1", "x0", 4)
    p.bge("x23", "x1", "stall_cnt_ok")
    p.fail_test(15)
    p.label("stall_cnt_ok")

    p.li("x27", 0x13572468)
    p.sw("x27", "x24", 0)    # 3-cycle wait state store
    p.lw("x28", "x24", 0)    # Immediate wait-state load back
    p.assert_eq("x28", 0x13572468, 14)

    p.pass_test()
    write_hex("program_hazards_complete.hex", p.build())


# ------------------------------------------------------------------------------
# 3. ZICSR, SYNCHRONOUS EXCEPTIONS & CLINT TIMER INTERRUPT
# ------------------------------------------------------------------------------
def gen_csr_traps() -> None:
    p = ProgramBuilder()

    # Set trap handler mtvec
    p.la("x1", "trap_handler")
    p.csrrw("x0", "mtvec", "x1")

    # Initialize test progress counter in s0 (x8), expected next mepc in s1 (x9)
    p.li("s0", 0)

    # Check read-only CSR read with rs1 == x0 (must NOT trap!)
    p.csrrs("x2", "mhartid", "x0")
    p.assert_eq("x2", 0, 2)

    # Check CSRRW / CSRRS / CSRRC / CSRRWI / CSRRSI / CSRRCI on mscratch
    p.li("x3", 0x0000FF00)
    p.csrrw("x0", "mscratch", "x3")
    p.li("x4", 0x00000055)
    p.csrrs("x5", "mscratch", "x4") # old = 0xFF00, new = 0xFF55
    p.assert_eq("x5", 0xFF00, 3)
    p.csrrci("x5", "mscratch", 0x15) # clear bits 0x15 -> 0xFF40
    p.assert_eq("x5", 0xFF55, 4)
    p.csrrsi("x5", "mscratch", 0)    # read only -> 0xFF40
    p.assert_eq("x5", 0xFF40, 5)

    # Check CSR forwarding back-to-back
    p.csrrwi("x6", "mscratch", 19)
    p.csrrs("x7", "mscratch", "x0")
    p.assert_eq("x7", 19, 6)

    # Test 1: ECALL (mcause == 11)
    p.li("s0", 1)
    p.ecall()
    p.assert_eq("s0", 101, 7)

    # Test 2: EBREAK (mcause == 3)
    p.li("s0", 2)
    p.ebreak()
    p.assert_eq("s0", 102, 8)

    # Test 3: Illegal instruction (0x0000000B -> mcause == 2, mtval == 0xB)
    p.li("s0", 3)
    p.word(0x0000000B)
    p.assert_eq("s0", 103, 9)

    # Test 4: Writing Read-Only CSR mhartid -> Illegal instruction (mcause == 2)
    p.li("s0", 4)
    p.csrrwi("x0", "mhartid", 1)
    p.assert_eq("s0", 104, 10)

    # Test 5: Misaligned SW (mcause == 6) MUST NOT corrupt RAM!
    p.li("x20", 0x2000)
    p.li("x21", 0x11223344)
    p.sw("x21", "x20", 0)
    p.li("s0", 5)
    p.sw("x0", "x20", 2)      # misaligned word store to 0x2002!
    p.assert_eq("s0", 105, 11)
    p.lw("x22", "x20", 0)     # verify RAM still holds 0x11223344!
    p.assert_eq("x22", 0x11223344, 12)

    # Test 6: Misaligned LW (mcause == 4)
    p.li("s0", 6)
    p.lh("x22", "x20", 1)     # misaligned halfword load at 0x2001!
    p.assert_eq("s0", 106, 13)

    # Test 7: Misaligned JALR target (mcause == 0)
    # Note: jalr bit 0 is masked by ISA, so target bit 1 = 1 (0x...2) causes instruction misaligned!
    p.li("s0", 7)
    p.la("x23", "jalr_base")
    p.addi("x23", "x23", 2)
    p.li("x24", 0x777)
    p.label("jalr_base")
    p.jalr("x24", "x23", 0)   # misaligned target -> traps, must NOT overwrite x24!
    p.assert_eq("s0", 107, 14)
    p.assert_eq("x24", 0x777, 15)

    # Test 8: CLINT Machine Timer Interrupt (mcause == 0x80000007)
    p.li("s0", 8)
    p.lui("x25", 0x20000)     # CLINT base
    p.lw("x26", "x25", 0)     # read mtime_lo
    p.addi("x26", "x26", 40)  # trigger 40 cycles from now
    p.sw("x0", "x25", 12)     # mtimecmp_hi = 0
    p.sw("x26", "x25", 8)     # mtimecmp_lo = mtime + 40
    p.li("x27", 0x80)         # MTIE bit 7
    p.csrrw("x0", "mie", "x27")
    p.csrrsi("x0", "mstatus", 0x8) # set MIE bit 3

    p.label("wait_irq")
    p.li("x28", 108)
    p.bne("s0", "x28", "wait_irq")

    p.pass_test()

    # ---------------------- Trap Handler ----------------------
    p.label("trap_handler")
    p.csrrs("t0", "mcause", "x0")
    p.csrrs("t1", "mtval", "x0")
    p.csrrs("t2", "mepc", "x0")

    # Check if interrupt (bit 31 set -> negative signed)
    p.blt("t0", "x0", "handle_irq")

    # Synchronous exception: advance mepc += 4 on return!
    p.addi("t2", "t2", 4)
    p.csrrw("x0", "mepc", "t2")

    p.li("t3", 1); p.beq("s0", "t3", "chk_ecall")
    p.li("t3", 2); p.beq("s0", "t3", "chk_ebreak")
    p.li("t3", 3); p.beq("s0", "t3", "chk_ill")
    p.li("t3", 4); p.beq("s0", "t3", "chk_ro")
    p.li("t3", 5); p.beq("s0", "t3", "chk_smis")
    p.li("t3", 6); p.beq("s0", "t3", "chk_lmis")
    p.li("t3", 7); p.beq("s0", "t3", "chk_imis")
    p.fail_test(50)

    p.label("chk_ecall")
    p.assert_eq("t0", 11, 51)
    p.j("trap_done")

    p.label("chk_ebreak")
    p.assert_eq("t0", 3, 52)
    p.j("trap_done")

    p.label("chk_ill")
    p.assert_eq("t0", 2, 53)
    p.assert_eq("t1", 0x0000000B, 54)
    p.j("trap_done")

    p.label("chk_ro")
    p.assert_eq("t0", 2, 55)
    p.j("trap_done")

    p.label("chk_smis")
    p.assert_eq("t0", 6, 56)
    p.assert_eq("t1", 0x2002, 57)
    p.j("trap_done")

    p.label("chk_lmis")
    p.assert_eq("t0", 4, 58)
    p.assert_eq("t1", 0x2001, 59)
    p.j("trap_done")

    p.label("chk_imis")
    p.assert_eq("t0", 0, 60)
    p.j("trap_done")

    p.label("handle_irq")
    p.assert_eq("t0", 0x80000007, 61)
    # Disarm timer by setting mtimecmp_hi = 0xFFFFFFFF
    p.lui("t3", 0x20000)
    p.addi("t4", "x0", -1)
    p.sw("t4", "t3", 12)
    # Note: do NOT advance mepc on interrupt; re-execute interrupted instruction!

    p.label("trap_done")
    p.addi("s0", "s0", 100)
    p.mret()

    write_hex("program_csr_traps.hex", p.build())


# ------------------------------------------------------------------------------
# 4. LOOP BENCHMARK (Self-Checking Sum 1..9 == 45)
# ------------------------------------------------------------------------------
def gen_loop() -> None:
    p = ProgramBuilder()
    p.addi("x1", "x0", 1)
    p.addi("x2", "x0", 10)
    p.addi("x10", "x0", 0)
    p.label("loop")
    p.add("x10", "x10", "x1")
    p.addi("x1", "x1", 1)
    p.bne("x1", "x2", "loop")
    p.assert_eq("x10", 45, 2)
    p.pass_test()
    write_hex("program_loop.hex", p.build())


# ------------------------------------------------------------------------------
# 5. REAL FIRMWARE: Stack Subroutines, Bubble Sort, Fibonacci & UART TX String
# ------------------------------------------------------------------------------
def gen_uart_firmware() -> None:
    p = ProgramBuilder()

    # Setup stack pointer at top of 16KB RAM (0x3FF0)
    p.li("sp", 0x3FF0)

    # 1. Compute Fibonacci(10) = 55 via function call
    p.li("a0", 10)
    p.jal("ra", "fib_iter")
    p.mv("s0", "a0") # s0 = 55
    p.assert_eq("s0", 55, 2)

    # 2. Bubble sort an 8-element signed array in RAM
    p.la("s1", "sort_array")
    p.mv("a0", "s1")
    p.li("a1", 8)
    p.jal("ra", "bubble_sort")

    # 3. Print formatted verification output over hardware UART TX pin
    p.la("a0", "msg_hdr")
    p.jal("ra", "uart_puts")

    p.mv("a0", "s0")
    p.jal("ra", "uart_put_dec")

    p.la("a0", "msg_sort")
    p.jal("ra", "uart_puts")

    # Print sorted elements separated by commas
    p.li("s2", 0)
    p.li("s3", 8)
    p.label("print_loop")
    p.slli("t0", "s2", 2)
    p.add("t0", "s1", "t0")
    p.lw("a0", "t0", 0)
    p.jal("ra", "uart_put_dec")
    p.addi("s2", "s2", 1)
    p.beq("s2", "s3", "print_done")
    p.li("a0", ord(","))
    p.jal("ra", "uart_putc")
    p.j("print_loop")

    p.label("print_done")
    p.li("a0", ord("\n"))
    p.jal("ra", "uart_putc")

    # Wait until UART TX peripheral finishes sending final stop bit before halting!
    p.lui("t0", 0x10000)
    p.label("wait_uart_idle")
    p.lw("t1", "t0", 4)
    p.bne("t1", "x0", "wait_uart_idle")

    p.pass_test()

    # ---------------------- Subroutine: fib_iter(n) ----------------------
    p.label("fib_iter")
    p.li("t0", 0)       # a = 0
    p.li("t1", 1)       # b = 1
    p.li("t2", 0)       # i = 0
    p.label("fib_lp")
    p.beq("t2", "a0", "fib_ret")
    p.add("t3", "t0", "t1")
    p.mv("t0", "t1")
    p.mv("t1", "t3")
    p.addi("t2", "t2", 1)
    p.j("fib_lp")
    p.label("fib_ret")
    p.mv("a0", "t0")
    p.ret()

    # ---------------------- Subroutine: bubble_sort(arr, n) ----------------------
    p.label("bubble_sort")
    p.addi("t0", "a1", -1)  # i = n - 1
    p.label("bs_outer")
    p.bge("x0", "t0", "bs_done")
    p.li("t1", 0)           # j = 0
    p.label("bs_inner")
    p.bge("t1", "t0", "bs_outer_next")
    p.slli("t2", "t1", 2)
    p.add("t2", "a0", "t2")
    p.lw("t3", "t2", 0)
    p.lw("t4", "t2", 4)
    p.bge("t4", "t3", "bs_no_swap") # signed compare!
    p.sw("t4", "t2", 0)
    p.sw("t3", "t2", 4)
    p.label("bs_no_swap")
    p.addi("t1", "t1", 1)
    p.j("bs_inner")
    p.label("bs_outer_next")
    p.addi("t0", "t0", -1)
    p.j("bs_outer")
    p.label("bs_done")
    p.ret()

    # ---------------------- Subroutine: uart_putc(ch) ----------------------
    p.label("uart_putc")
    p.lui("t0", 0x10000)
    p.label("putc_wait")
    p.lw("t1", "t0", 4)
    p.bne("t1", "x0", "putc_wait")
    p.sb("a0", "t0", 0)
    p.ret()

    # ---------------------- Subroutine: uart_puts(ptr) ----------------------
    p.label("uart_puts")
    p.addi("sp", "sp", -12)
    p.sw("ra", "sp", 0)
    p.sw("s4", "sp", 4)
    p.mv("s4", "a0")
    p.label("puts_lp")
    p.lbu("a0", "s4", 0)
    p.beq("a0", "x0", "puts_end")
    p.jal("ra", "uart_putc")
    p.addi("s4", "s4", 1)
    p.j("puts_lp")
    p.label("puts_end")
    p.lw("s4", "sp", 4)
    p.lw("ra", "sp", 0)
    p.addi("sp", "sp", 12)
    p.ret()

    # ---------------------- Subroutine: uart_put_dec(val) ----------------------
    # Prints signed base-10 integer without multiply/divide (repeated subtraction)
    p.label("uart_put_dec")
    p.addi("sp", "sp", -16)
    p.sw("ra", "sp", 0)
    p.sw("s4", "sp", 4)
    p.sw("s5", "sp", 8)
    p.mv("s4", "a0")
    p.bge("s4", "x0", "dec_pos")
    p.li("a0", ord("-"))
    p.jal("ra", "uart_putc")
    p.sub("s4", "x0", "s4")
    p.label("dec_pos")
    p.li("s5", 0) # tens digit
    p.li("t0", 10)
    p.label("div10_lp")
    p.blt("s4", "t0", "div10_done")
    p.addi("s4", "s4", -10)
    p.addi("s5", "s5", 1)
    p.j("div10_lp")
    p.label("div10_done")
    p.beq("s5", "x0", "skip_tens")
    p.addi("a0", "s5", ord("0"))
    p.jal("ra", "uart_putc")
    p.label("skip_tens")
    p.addi("a0", "s4", ord("0"))
    p.jal("ra", "uart_putc")
    p.lw("s5", "sp", 8)
    p.lw("s4", "sp", 4)
    p.lw("ra", "sp", 0)
    p.addi("sp", "sp", 16)
    p.ret()

    # ---------------------- Data Section ----------------------
    p.label("sort_array")
    for val in [-9, 42, 0, 99, -1, 7, 3, 12]:
        p.word(val)

    p.label("msg_hdr")
    p.asciz("TITAN-RV32I OK FIB=")

    p.label("msg_sort")
    p.asciz(" SORT=")

    write_hex("program_uart_firmware.hex", p.build())


if __name__ == "__main__":
    gen_full_isa()
    gen_hazards_complete()
    gen_csr_traps()
    gen_loop()
    gen_uart_firmware()
    print("All self-checking verification HEX suites generated.")
