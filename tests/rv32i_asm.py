# ==============================================================================
# Project: Titan-RV32I SoC
# Module:  rv32i_asm.py
# Description: Clean RV32I + Zicsr symbolic assembler with labels, pseudo-ops,
#              CSR addresses, data directives, and TOHOST verification macros.
# ==============================================================================

from typing import List, Dict, Tuple, Union

REG_MAP: Dict[str, int] = {
    **{f"x{i}": i for i in range(32)},
    "zero": 0, "ra": 1, "sp": 2, "gp": 3, "tp": 4,
    "t0": 5, "t1": 6, "t2": 7,
    "s0": 8, "fp": 8, "s1": 9,
    **{f"a{i}": 10 + i for i in range(8)},
    **{f"s{i}": 16 + i for i in range(2, 12)},
    **{f"t{i}": 25 + i for i in range(3, 7)},
}

CSR_MAP: Dict[str, int] = {
    "mstatus":   0x300,
    "mie":       0x304,
    "mtvec":     0x305,
    "mscratch":  0x340,
    "mepc":      0x341,
    "mcause":    0x342,
    "mtval":     0x343,
    "mip":       0x344,
    "mcycle":    0xB00,
    "minstret":  0xB02,
    "mcycleh":   0xB80,
    "minstreth": 0xB82,
    "mvendorid": 0xF11,
    "marchid":   0xF12,
    "mimpid":    0xF13,
    "mhartid":   0xF14,
}


def reg(r: Union[int, str]) -> int:
    if isinstance(r, int):
        assert 0 <= r < 32
        return r
    return REG_MAP[r]


def enc_r(funct7: int, rs2: int, rs1: int, funct3: int, rd: int, opcode: int = 0x33) -> int:
    return ((funct7 & 0x7F) << 25) | ((rs2 & 0x1F) << 20) | ((rs1 & 0x1F) << 15) | ((funct3 & 0x7) << 12) | ((rd & 0x1F) << 7) | (opcode & 0x7F)


def enc_i(imm: int, rs1: int, funct3: int, rd: int, opcode: int = 0x13) -> int:
    return ((imm & 0xFFF) << 20) | ((rs1 & 0x1F) << 15) | ((funct3 & 0x7) << 12) | ((rd & 0x1F) << 7) | (opcode & 0x7F)


def enc_s(imm: int, rs2: int, rs1: int, funct3: int, opcode: int = 0x23) -> int:
    imm &= 0xFFF
    return (((imm >> 5) & 0x7F) << 25) | ((rs2 & 0x1F) << 20) | ((rs1 & 0x1F) << 15) | ((funct3 & 0x7) << 12) | ((imm & 0x1F) << 7) | (opcode & 0x7F)


def enc_b(offset: int, rs2: int, rs1: int, funct3: int, opcode: int = 0x63) -> int:
    assert -4096 <= offset <= 4094 and (offset % 2 == 0), f"Bad branch offset: {offset}"
    imm = offset & 0x1FFE
    b12 = (imm >> 12) & 1
    b10_5 = (imm >> 5) & 0x3F
    b4_1 = (imm >> 1) & 0xF
    b11 = (imm >> 11) & 1
    return (b12 << 31) | (b10_5 << 25) | ((rs2 & 0x1F) << 20) | ((rs1 & 0x1F) << 15) | ((funct3 & 0x7) << 12) | (b4_1 << 8) | (b11 << 7) | (opcode & 0x7F)


def enc_u(imm20: int, rd: int, opcode: int) -> int:
    return ((imm20 & 0xFFFFF) << 12) | ((rd & 0x1F) << 7) | (opcode & 0x7F)


def enc_j(offset: int, rd: int, opcode: int = 0x6F) -> int:
    assert -1048576 <= offset <= 1048574 and (offset % 2 == 0), f"Bad JAL offset: {offset}"
    imm = offset & 0x1FFFFE
    b20 = (imm >> 20) & 1
    b10_1 = (imm >> 1) & 0x3FF
    b11 = (imm >> 11) & 1
    b19_12 = (imm >> 12) & 0xFF
    return (b20 << 31) | (b10_1 << 21) | (b11 << 20) | (b19_12 << 12) | ((rd & 0x1F) << 7) | (opcode & 0x7F)


class ProgramBuilder:
    """Two-pass RV32I + Zicsr assembler."""

    def __init__(self) -> None:
        self.items: List[Tuple[str, tuple]] = []
        self.labels: Dict[str, int] = {}
        self.pc: int = 0

    def label(self, name: str) -> None:
        assert name not in self.labels, f"Duplicate label: {name}"
        self.labels[name] = self.pc

    def _emit(self, kind: str, *args) -> None:
        self.items.append((kind, args))
        self.pc += 4

    def word(self, val: int) -> None:
        self._emit("word", val)

    def asciz(self, text: str) -> None:
        raw = text.encode("ascii") + b"\x00"
        while len(raw) % 4 != 0:
            raw += b"\x00"
        for i in range(0, len(raw), 4):
            w = int.from_bytes(raw[i:i+4], "little")
            self.word(w)

    # Pseudo-ops
    def nop(self) -> None:
        self.addi("x0", "x0", 0)

    def li(self, rd, val: int) -> None:
        val32 = val & 0xFFFFFFFF
        signed = val32 if val32 < 0x80000000 else val32 - 0x100000000
        if -2048 <= signed <= 2047:
            self.addi(rd, "x0", signed)
        else:
            lo = signed & 0xFFF
            if lo >= 2048:
                lo -= 4096
            hi = (val32 - lo) >> 12
            self.lui(rd, hi & 0xFFFFF)
            if lo != 0:
                self.addi(rd, rd, lo)

    def mv(self, rd, rs) -> None:
        self.addi(rd, rs, 0)

    def j(self, target_label: str) -> None:
        self.jal("x0", target_label)

    def ret(self) -> None:
        self.jalr("x0", "ra", 0)

    # R-type
    def add(self, rd, rs1, rs2):  self._emit("r", 0x00, rs2, rs1, 0x0, rd)
    def sub(self, rd, rs1, rs2):  self._emit("r", 0x20, rs2, rs1, 0x0, rd)
    def sll(self, rd, rs1, rs2):  self._emit("r", 0x00, rs2, rs1, 0x1, rd)
    def slt(self, rd, rs1, rs2):  self._emit("r", 0x00, rs2, rs1, 0x2, rd)
    def sltu(self, rd, rs1, rs2): self._emit("r", 0x00, rs2, rs1, 0x3, rd)
    def xor(self, rd, rs1, rs2):  self._emit("r", 0x00, rs2, rs1, 0x4, rd)
    def srl(self, rd, rs1, rs2):  self._emit("r", 0x00, rs2, rs1, 0x5, rd)
    def sra(self, rd, rs1, rs2):  self._emit("r", 0x20, rs2, rs1, 0x5, rd)
    def or_(self, rd, rs1, rs2):  self._emit("r", 0x00, rs2, rs1, 0x6, rd)
    def and_(self, rd, rs1, rs2): self._emit("r", 0x00, rs2, rs1, 0x7, rd)

    # I-type ALU
    def addi(self, rd, rs1, imm):  self._emit("i", imm, rs1, 0x0, rd, 0x13)
    def slti(self, rd, rs1, imm):  self._emit("i", imm, rs1, 0x2, rd, 0x13)
    def sltiu(self, rd, rs1, imm): self._emit("i", imm, rs1, 0x3, rd, 0x13)
    def xori(self, rd, rs1, imm):  self._emit("i", imm, rs1, 0x4, rd, 0x13)
    def ori(self, rd, rs1, imm):   self._emit("i", imm, rs1, 0x6, rd, 0x13)
    def andi(self, rd, rs1, imm):  self._emit("i", imm, rs1, 0x7, rd, 0x13)
    def slli(self, rd, rs1, shamt): self._emit("i", shamt & 0x1F, rs1, 0x1, rd, 0x13)
    def srli(self, rd, rs1, shamt): self._emit("i", shamt & 0x1F, rs1, 0x5, rd, 0x13)
    def srai(self, rd, rs1, shamt): self._emit("i", 0x400 | (shamt & 0x1F), rs1, 0x5, rd, 0x13)

    # Loads
    def lb(self, rd, rs1, imm=0):  self._emit("i", imm, rs1, 0x0, rd, 0x03)
    def lh(self, rd, rs1, imm=0):  self._emit("i", imm, rs1, 0x1, rd, 0x03)
    def lw(self, rd, rs1, imm=0):  self._emit("i", imm, rs1, 0x2, rd, 0x03)
    def lbu(self, rd, rs1, imm=0): self._emit("i", imm, rs1, 0x4, rd, 0x03)
    def lhu(self, rd, rs1, imm=0): self._emit("i", imm, rs1, 0x5, rd, 0x03)

    # Stores
    def sb(self, rs2, rs1, imm=0): self._emit("s", imm, rs2, rs1, 0x0)
    def sh(self, rs2, rs1, imm=0): self._emit("s", imm, rs2, rs1, 0x1)
    def sw(self, rs2, rs1, imm=0): self._emit("s", imm, rs2, rs1, 0x2)

    # Branches (target can be label string or integer byte offset)
    def beq(self, rs1, rs2, target):  self._emit("b", target, rs2, rs1, 0x0)
    def bne(self, rs1, rs2, target):  self._emit("b", target, rs2, rs1, 0x1)
    def blt(self, rs1, rs2, target):  self._emit("b", target, rs2, rs1, 0x4)
    def bge(self, rs1, rs2, target):  self._emit("b", target, rs2, rs1, 0x5)
    def bltu(self, rs1, rs2, target): self._emit("b", target, rs2, rs1, 0x6)
    def bgeu(self, rs1, rs2, target): self._emit("b", target, rs2, rs1, 0x7)

    # Jumps & Upper Immediates
    def lui(self, rd, imm20):   self._emit("u", imm20, rd, 0x37)
    def auipc(self, rd, imm20): self._emit("u", imm20, rd, 0x17)
    def jal(self, rd, target):  self._emit("j", target, rd)
    def jalr(self, rd, rs1, imm=0): self._emit("i", imm, rs1, 0x0, rd, 0x67)
    def la(self, rd, target_label: str) -> None:
        self._emit("la", rd, target_label)
        self.pc += 4  # la expands to auipc + addi (8 bytes)

    # System & Zicsr
    def fence(self):  self.word(0x0000000F)
    def ecall(self):  self.word(0x00000073)
    def ebreak(self): self.word(0x00100073)
    def mret(self):   self.word(0x30200073)
    def wfi(self):    self.word(0x10500073)

    def _csr(self, funct3: int, rd, csr_name, src) -> None:
        caddr = CSR_MAP[csr_name] if isinstance(csr_name, str) else csr_name
        self._emit("i", caddr, src, funct3, rd, 0x73)

    def csrrw(self, rd, csr, rs1):  self._csr(0x1, rd, csr, rs1)
    def csrrs(self, rd, csr, rs1):  self._csr(0x2, rd, csr, rs1)
    def csrrc(self, rd, csr, rs1):  self._csr(0x3, rd, csr, rs1)
    def csrrwi(self, rd, csr, zimm): self._csr(0x5, rd, csr, zimm)
    def csrrsi(self, rd, csr, zimm): self._csr(0x6, rd, csr, zimm)
    def csrrci(self, rd, csr, zimm): self._csr(0x7, rd, csr, zimm)

    # Verification helper macros
    def pass_test(self) -> None:
        self.lui("t6", 0x30000)
        self.addi("t5", "x0", 1)
        self.sw("t5", "t6", 0)
        halt = f"_halt_{self.pc}"
        self.label(halt)
        self.j(halt)

    def fail_test(self, code: int) -> None:
        assert code != 1 and code != 0
        self.lui("t6", 0x30000)
        self.li("t5", code)
        self.sw("t5", "t6", 0)
        halt = f"_fail_{self.pc}"
        self.label(halt)
        self.j(halt)

    def assert_eq(self, r_actual, expected: int, fail_code: int) -> None:
        self.li("t4", expected)
        ok_lbl = f"_ok_{self.pc}_{fail_code}"
        self.beq(r_actual, "t4", ok_lbl)
        self.fail_test(fail_code)
        self.label(ok_lbl)

    def build(self) -> List[int]:
        words: List[int] = []
        cur_pc = 0
        for kind, args in self.items:
            if kind == "word":
                words.append(args[0] & 0xFFFFFFFF)
                cur_pc += 4
            elif kind == "r":
                f7, rs2, rs1, f3, rd = args
                words.append(enc_r(f7, reg(rs2), reg(rs1), f3, reg(rd)))
                cur_pc += 4
            elif kind == "i":
                imm, rs1, f3, rd, opc = args
                src = rs1 if isinstance(rs1, int) else reg(rs1)
                words.append(enc_i(imm, src, f3, reg(rd), opc))
                cur_pc += 4
            elif kind == "s":
                imm, rs2, rs1, f3 = args
                words.append(enc_s(imm, reg(rs2), reg(rs1), f3))
                cur_pc += 4
            elif kind == "b":
                target, rs2, rs1, f3 = args
                off = (self.labels[target] - cur_pc) if isinstance(target, str) else target
                words.append(enc_b(off, reg(rs2), reg(rs1), f3))
                cur_pc += 4
            elif kind == "u":
                imm20, rd, opc = args
                words.append(enc_u(imm20, reg(rd), opc))
                cur_pc += 4
            elif kind == "j":
                target, rd = args
                off = (self.labels[target] - cur_pc) if isinstance(target, str) else target
                words.append(enc_j(off, reg(rd)))
                cur_pc += 4
            elif kind == "la":
                rd, target_label = args
                delta = self.labels[target_label] - cur_pc
                lo = delta & 0xFFF
                if lo >= 2048:
                    lo -= 4096
                hi = ((delta - lo) >> 12) & 0xFFFFF
                words.append(enc_u(hi, reg(rd), 0x17))       # auipc rd, hi
                words.append(enc_i(lo, reg(rd), 0x0, reg(rd), 0x13)) # addi rd, rd, lo
                cur_pc += 8
        return words
