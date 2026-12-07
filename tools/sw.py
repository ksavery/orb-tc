"""Disassembly helpers for ORB.EXE's load image (run/ORB.ODL).

  sw.py IMAGE switch ADDR [FIRST]   cases of the jump-table switch whose
                                    'jmp cs:[bx+table]' is at or after ADDR
  sw.py IMAGE dis START [LEN]       plain disassembly
  sw.py IMAGE func ADDR             disassemble the function containing ADDR
  sw.py IMAGE callers SEG:OFF       far calls to a routine
  sw.py IMAGE segs                  code segment bases (from far calls)

Code segment bases come from the far calls in the image (lcall seg:off →
linear seg*16+off); a switch's segment is the nearest base at or below it.
"""
import re
import struct
import subprocess
import sys
from functools import lru_cache

DS = 0x52400


def disasm(image, start, stop):
    out = subprocess.run(["objdump", "-D", "-b", "binary", "-m", "i8086",
                          "--start-address=%#x" % start, "--stop-address=%#x" % stop, image],
                         capture_output=True, text=True).stdout
    for line in out.splitlines():
        parts = line.split("\t")
        if len(parts) >= 3 and parts[0].strip().endswith(":"):
            yield int(parts[0].strip()[:-1], 16), " ".join(parts[2].split())


@lru_cache(None)
def segments(image):
    data = open(image, "rb").read()[:DS]
    segs = set()
    for m in re.finditer(rb"\x9a(..)(..)", data, re.S):
        off, seg = struct.unpack("<HH", m.group(1) + m.group(2))
        if seg * 16 < DS:
            segs.add(seg)
    return sorted(segs)


def seg_of(image, addr):
    best = 0
    for s in segments(image):
        if s * 16 <= addr:
            best = s * 16
    return best


def func_start(image, addr):
    data = open(image, "rb").read()
    a = addr
    while a > 0:
        # Borland far functions: push bp; mov bp,sp (55 8b ec) — preceded by a ret
        if data[a:a + 3] == b"\x55\x8b\xec" and data[a - 1] in (0xc3, 0xcb, 0xca, 0xc2):
            return a
        a -= 1
    return addr


def switch(image, addr, first=0):
    data = open(image, "rb").read()
    a = addr
    while data[a:a + 3] != b"\x2e\xff\xa7":
        a += 1
    table = struct.unpack_from("<H", data, a + 3)[0]
    # count: cmp bx,N before it
    m = None
    for k in range(a - 1, a - 24, -1):
        if data[k:k + 2] == b"\x83\xfb":
            m = data[k + 2] + 1
            break
        if data[k:k + 2] == b"\x81\xfb":
            m = struct.unpack_from("<H", data, k + 2)[0] + 1
            break
    # The switch's segment: the base (from far calls) that puts every case near it
    base = seg_of(image, a)
    for s in reversed(segments(image)):
        b = s * 16
        if b > a or a - b > 0xffff:
            continue
        words = struct.unpack_from("<%dH" % m, data, b + table)
        if all(abs(b + w - a) < 0x1800 for w in words):
            base = b
            break
    words = struct.unpack_from("<%dH" % m, data, base + table)
    groups = {}
    for i, w in enumerate(words):
        groups.setdefault(base + w, []).append(i + first)
    print(f"switch at {a:#x}: CS {base:#x}, table {base + table:#x}, {m} entries")
    for t in sorted(groups, key=lambda t: groups[t][0]):
        body = []
        for ad, ins in disasm(image, t, t + 0x120):
            body.append(ins)
            if ins.startswith(("jmp", "ret", "lret")):
                break
        print(f"case {','.join(map(str, groups[t]))} @{t:#x}: " + "; ".join(body))


def main():
    image, cmd = sys.argv[1], sys.argv[2]
    args = [int(x, 0) if re.match(r"^(0x)?[0-9a-fA-F]+$", x) else x for x in sys.argv[3:]]
    if cmd == "switch":
        switch(image, *args)
    elif cmd in ("dis", "func"):
        start = func_start(image, args[0]) if cmd == "func" else args[0]
        length = args[1] if len(args) > 1 else 0x400
        for ad, ins in disasm(image, start, start + length):
            print(f"{ad:6x}: {ins}")
            if cmd == "func" and ins in ("lret", "ret") and ad > args[0]:
                break
    elif cmd == "callers":
        seg, off = (int(x, 16) for x in sys.argv[3].split(":"))
        data = open(image, "rb").read()[:DS]
        pat = b"\x9a" + struct.pack("<HH", off, seg)
        print([hex(m.start()) for m in re.finditer(re.escape(pat), data)])
    elif cmd == "segs":
        print(" ".join("%#x" % (s * 16) for s in segments(image)))


if __name__ == "__main__":
    main()
