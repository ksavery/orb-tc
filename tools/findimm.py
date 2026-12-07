"""List the functions in ORB.EXE's image that compare against given values
(cmp reg/mem, imm16), to find where special map codes are handled.

usage: findimm.py IMAGE VALUE [VALUE ...]   (decimal or 0x hex)
"""
import re
import struct
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import sw

CMP_PREFIXES = [b"\x81\xfb", b"\x81\xff", b"\x81\xfe", b"\x81\xf9", b"\x81\xfa", b"\x81\x7e",
                b"\x81\x3f", b"\x81\x7f", b"\x81\x7c"]


def main():
    image = sys.argv[1]
    data = open(image, "rb").read()[:sw.DS]
    for arg in sys.argv[2:]:
        v = int(arg, 0)
        imm = struct.pack("<H", v)
        funcs = set()
        for m in re.finditer(re.escape(imm), data):
            a = m.start()
            if data[a - 1] == 0x3D or data[a - 2:a] in CMP_PREFIXES or data[a - 3:a - 1] in CMP_PREFIXES \
                    or data[a - 4:a - 2] == b"\x26\x81" or data[a - 3:a - 1] == b"\x26\x81":
                funcs.add(sw.func_start(image, a))
        print(v, " ".join("%#x" % f for f in sorted(funcs)))


if __name__ == "__main__":
    main()
