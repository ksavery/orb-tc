"""Run pieces of ORB.EXE's code under unicorn (real-mode x86) to read off
logic that's easier to execute than to transcribe.

  sprite_offset(obclass, variant, temp, shape) -> sprite added to the state's shape
      DrawScaleds (load image 0x134d3-0x13869): per-shape, per-class switch

Needs unicorn (tools/.venv: python3 -m venv tools/.venv && tools/.venv/bin/pip install unicorn).
"""
import struct
from pathlib import Path

from unicorn import Uc, UC_ARCH_X86, UC_MODE_16, UC_HOOK_CODE
from unicorn.x86_const import (UC_X86_REG_CS, UC_X86_REG_DS, UC_X86_REG_SS, UC_X86_REG_ES,
                               UC_X86_REG_IP, UC_X86_REG_SP, UC_X86_REG_BP, UC_X86_REG_SI,
                               UC_X86_REG_DI, UC_X86_REG_BX)

DS = 0x5240
ROOT = Path(__file__).resolve().parent.parent


class Exe:
    def __init__(self, image=ROOT / "run/ORB.ODL"):
        self.image = Path(image).read_bytes()
        self.uc = Uc(UC_ARCH_X86, UC_MODE_16)
        self.uc.mem_map(0, 0x100000)
        self.uc.mem_write(0, self.image)

    def reset_data(self):
        self.uc.mem_write(0x52400, self.image[0x52400:])

    def w(self, off, val):  # word at DS:off
        self.uc.mem_write(DS * 16 + (off & 0xffff), struct.pack("<H", val & 0xffff))

    def b(self, off, val):
        self.uc.mem_write(DS * 16 + (off & 0xffff), bytes([val & 0xff]))

    def run(self, cs, start, stop, regs, limit=20000):
        uc = self.uc
        uc.reg_write(UC_X86_REG_CS, cs)
        uc.reg_write(UC_X86_REG_DS, DS)
        uc.reg_write(UC_X86_REG_ES, DS)
        uc.reg_write(UC_X86_REG_SS, 0x9000)
        uc.reg_write(UC_X86_REG_SP, 0xfff0)
        uc.reg_write(UC_X86_REG_BP, 0xff00)
        for r, v in regs.items():
            uc.reg_write(r, v)
        uc.emu_start(cs * 16 + start, cs * 16 + stop, count=limit)


ACTOR = 0xF000     # a scratch objtype in DS
VIS = 0xF100       # a scratch vissprite


def sprite_offset(exe, obclass, variant, temp, shape):
    exe.reset_data()
    exe.w(ACTOR + 4, obclass)
    exe.b(ACTOR + 0x34, variant)
    exe.w(ACTOR + 0x30, temp)
    exe.w(VIS + 4, shape)
    exe.w(-0x22cf, VIS)
    cs = 0x107d  # the wall/door/draw module's segment (door page table cs:0xda5 = 0x11575)
    exe.run(cs, 0x134d3 - cs * 16, 0x13869 - cs * 16, {UC_X86_REG_SI: ACTOR, UC_X86_REG_BX: VIS})
    di = exe.uc.reg_read(UC_X86_REG_DI)
    return di - 0x10000 if di & 0x8000 else di


if __name__ == "__main__":
    import sys
    e = Exe()
    oc, var, temp, shape = (int(a, 0) for a in sys.argv[1:5])
    print(sprite_offset(e, oc, var, temp, shape))
