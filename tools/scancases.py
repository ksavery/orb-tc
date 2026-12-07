"""List what ORB.EXE's ScanInfoPlane does with each object (plane 1) code.

ScanInfoPlane (load image 0xc5f5) switches on code-1 through a jump table of
0x3a0 words at CS:0x803 (codes 1-928; higher codes go to the default case,
see docs/PORTING.md). This groups the codes by case and disassembles each
case up to its jump back to the loop, naming the far calls we've identified.

usage: scancases.py ORB.ODL [--raw]
"""
import struct
import subprocess
import sys

CS = 0xc5f5 - 0xc5f5 % 16  # found below from the table; kept for reference
FUNC = 0xc5f5
TABLE = 0x803
COUNT = 0x3a0
LOOP = 0xcc30  # back to the scan loop

# Far calls (segment:offset as objdump prints them) identified so far
CALLS = {
    "$0x198d,$0x12": "SpawnStatic(x, y, type)",
    "$0x198d,$0x287": "SpawnDoor(x, y, vertical, lock)",
    "$0x1727,$0x20bb": "SpawnPlayer(x, y, dir)",
}


def disasm(image, start, stop):
    out = subprocess.run(["objdump", "-D", "-b", "binary", "-m", "i8086",
                          "--start-address=%#x" % start, "--stop-address=%#x" % stop, image],
                         capture_output=True, text=True).stdout
    for line in out.splitlines():
        parts = line.split("\t")
        if len(parts) >= 3 and parts[0].strip().endswith(":"):
            yield int(parts[0].strip()[:-1], 16), " ".join(parts[2].split())


def find_cs(data):
    """The code segment base: the one that puts every table target inside the function."""
    for base in range(FUNC - 0x10000 + 16 & ~15, FUNC + 1, 16):
        if base < 0:
            continue
        words = struct.unpack_from("<%dH" % COUNT, data, base + TABLE)
        if all(FUNC <= base + w < LOOP + 0x60 for w in words):
            return base
    raise SystemExit("no code segment base fits the jump table")


def main():
    image = sys.argv[1]
    data = open(image, "rb").read()
    cs = find_cs(data)
    words = struct.unpack_from("<%dH" % COUNT, data, cs + TABLE)
    groups = {}
    for i, w in enumerate(words):
        groups.setdefault(cs + w, []).append(i + 1)
    print(f"CS base {cs:#x}, {len(groups)} distinct cases")
    for target in sorted(groups, key=lambda t: groups[t][0]):
        codes = groups[target]
        if target == LOOP:
            continue
        body = []
        for addr, ins in disasm(image, target, target + 0x100):
            if ins == "jmp %#x" % LOOP:
                break
            for k, v in CALLS.items():
                ins = ins.replace("lcall  " + k, "lcall " + v).replace("lcall " + k, "lcall " + v)
            body.append(ins)
            if ins.startswith("ret") or ins.startswith("lret"):
                break
        print(f"{ranges(codes)} @{target:#x}: " + "; ".join(body))


def ranges(codes):
    out, start, prev = [], codes[0], codes[0]
    for c in codes[1:] + [None]:
        if c != prev + 1 if c is not None else True:
            out.append(str(start) if start == prev else f"{start}-{prev}")
            start = c
        prev = c if c is not None else prev
    return ",".join(out)


if __name__ == "__main__":
    main()
