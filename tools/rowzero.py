"""Where ORB.EXE reads the level header in plane 2's first row: every
'es:[constant]' access shortly after 'mov es, mapsegs[2]' (DS:-0x79b8),
grouped by header word, with the function it is in.

usage: rowzero.py IMAGE
"""
import re
import struct
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import sw

LOAD = bytes([0x8e, 0x06, 0x48, 0x86])  # mov es, [0x8648] (= DS:-0x79b8)
# es-prefixed forms with a 16-bit absolute address: mov ax/al, cmp word/byte imm
FORMS = [(b"\x26\xa1", 2), (b"\x26\xa0", 2), (b"\x26\x83\x3e", 3), (b"\x26\x81\x3e", 3),
         (b"\x26\x80\x3e", 3), (b"\x26\x8b\x1e", 3), (b"\x26\x8b\x16", 3), (b"\x26\x8b\x0e", 3),
         (b"\x26\xff\x36", 3), (b"\x26\x8a\x1e", 3), (b"\x26\x8a\x16", 3)]


def main():
    image = sys.argv[1]
    data = open(image, "rb").read()[:sw.DS]
    words = {}
    for m in re.finditer(re.escape(LOAD), data):
        a = m.start() + 4
        window = data[a:a + 44]
        for form, n in FORMS:
            k = window.find(form)
            if 0 <= k <= 38:
                off = struct.unpack_from("<H", window, k + n)[0]
                if off < 128:
                    words.setdefault(off // 2, set()).add(sw.func_start(image, a))
    for w in sorted(words):
        print(f"word {w:3}: " + " ".join("%#x" % f for f in sorted(words[w])))


if __name__ == "__main__":
    main()
