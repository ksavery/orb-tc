"""Decompress the load image of an LZEXE 0.91 packed DOS executable.

Only the code/data image is recovered (no relocations or new header), which
is enough to search the original program's data tables.

unpacked_exe() also rebuilds a runnable executable (relocations decoded),
used to patch a scratch copy of ORB.EXE for comparisons in DOSBox.

usage: unlzexe.py EXE-SOURCE OUT.bin [--exe]
"""
import struct
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import wolfdata


class Bits:
    def __init__(self, data, pos):
        self.data, self.pos = data, pos
        self.load()

    def load(self):
        self.buf = struct.unpack_from("<H", self.data, self.pos)[0]
        self.pos += 2
        self.count = 16

    def bit(self):
        b = self.buf & 1
        self.buf >>= 1
        self.count -= 1
        if self.count == 0:
            self.load()
        return b

    def byte(self):
        b = self.data[self.pos]
        self.pos += 1
        return b


def unpack(exe):
    if exe[0x1C:0x20] != b"LZ91":
        raise ValueError("not an LZEXE 0.91 executable")
    header_paras = struct.unpack_from("<H", exe, 8)[0]
    image = exe[header_paras * 16:]
    bits = Bits(image, 0)
    out = bytearray()
    while True:
        if bits.bit():
            out.append(bits.byte())
            continue
        if not bits.bit():
            length = bits.bit() * 2 + bits.bit() + 2
            span = bits.byte() - 0x100
        else:
            lo, hi = bits.byte(), bits.byte()
            span = lo | ((hi & 0xF8) << 5) | 0xE000
            span -= 0x10000
            length = hi & 7
            if length:
                length += 2
            else:
                length = bits.byte()
                if length == 0:
                    break
                if length == 1:
                    continue  # segment boundary marker
                length += 1
        for _ in range(length):
            out.append(out[len(out) + span])
    return bytes(out)


def relocations(exe):
    """LZEXE 0.91's relocation table (compressed at stub + 0x158) as
    (segment, offset) pairs, as unlzexe.c's reloc91 reads it."""
    header_paras, = struct.unpack_from("<H", exe, 8)
    cs, = struct.unpack_from("<H", exe, 0x16)
    pos = (header_paras + cs) * 16 + 0x158
    seg = off = 0
    out = []
    while True:
        span = exe[pos]
        pos += 1
        if span == 0:
            span, = struct.unpack_from("<H", exe, pos)
            pos += 2
            if span == 0:
                seg += 0x0FFF
                continue
            if span == 1:
                break
        off += span
        seg += (off & ~0x0F) >> 4
        off &= 0x0F
        out.append((seg, off))
    return out


def unpacked_exe(exe):
    """A runnable unpacked MZ executable (image, relocations and the original
    entry registers the stub keeps at its start)."""
    image = unpack(exe)
    header_paras, = struct.unpack_from("<H", exe, 8)
    cs, = struct.unpack_from("<H", exe, 0x16)
    stub = (header_paras + cs) * 16
    ip0, cs0, sp0, ss0 = struct.unpack_from("<4H", exe, stub)
    relocs = relocations(exe)
    hdr_size = 0x1C + 4 * len(relocs)
    hdr_paras = (hdr_size + 15) // 16
    total = hdr_paras * 16 + len(image)
    minalloc, maxalloc = struct.unpack_from("<2H", exe, 0x0A)
    # The packed file asks for room to unpack into; the image now holds that
    lastpage, pages = struct.unpack_from("<2H", exe, 2)
    packed = (pages * 512 - (512 - lastpage if lastpage else 0)) - header_paras * 16
    minalloc = max(0, minalloc - (len(image) - packed + 15) // 16)
    header = bytearray(hdr_paras * 16)
    struct.pack_into("<2s13H", header, 0, b"MZ", total % 512, (total + 511) // 512,
                     len(relocs), hdr_paras, minalloc, maxalloc, ss0, sp0, 0, ip0, cs0, 0x1C, 0)
    for k, (seg, off) in enumerate(relocs):
        struct.pack_into("<2H", header, 0x1C + 4 * k, off, seg)
    return bytes(header) + image


if __name__ == "__main__":
    src = wolfdata.read(sys.argv[1])
    data = unpacked_exe(src) if "--exe" in sys.argv else unpack(src)
    Path(sys.argv[2]).write_bytes(data)
    print(f"{len(data)} bytes")
