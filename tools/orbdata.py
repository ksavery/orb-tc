"""Split Orb of Dilaaria's DATA.ORB into the Wolf3D-engine files it bundles.

DATA.ORB (v1.06, md5 011ae5d9) is one file holding what Wolf3D keeps in
separate files, with every directory pointing at absolute file offsets:

  0x00        dword   offset of the audio directory
  0x04        dword   offset of the graphics block (holds the VSWAP offset)
  0x08        MAPHEAD: RLEW tag (0xABCD), two words (4, 32), 100 dword offsets
              of the map headers (absolute; 0 = no map)
  0x19E       GAMEMAPS: "TED6v1.1", then Carmack+RLEW planes and map headers.
              Plane offsets are relative to this block. Map headers (TED6)
              are 64 bytes: 4 plane offsets, 4 plane lengths, width, height,
              a 32-byte name, "!ID!". Plane 3 holds the floor (low byte) and
              ceiling (high byte) texture of each tile.
  audio dir   AUDIOHED: absolute dword offsets (one per chunk + end), AUDIOT follows
  gfx block   dword VSWAP offset; VGAHEAD (3-byte absolute offsets, one per
              chunk + end), VGADICT (1024 bytes), VGAGRAPH
  VSWAP       an ordinary VSWAP (offsets relative to its own start), to the end
"""
import struct

import wolfdata

MAPHEAD = 0x08
GAMEMAPS = 0x19E
MAPSLOTS = 100


class OrbData:
    def __init__(self, data):
        self.data = data
        self.audiodir, self.gfxblock = struct.unpack_from("<2I", data, 0)
        self.rlewtag = struct.unpack_from("<H", data, MAPHEAD)[0]
        if self.rlewtag != 0xABCD or data[GAMEMAPS:GAMEMAPS + 8] != b"TED6v1.1":
            raise ValueError("not an Orb of Dilaaria DATA.ORB (v1.06 layout)")
        self.mapoffsets = struct.unpack_from("<%dI" % MAPSLOTS, data, MAPHEAD + 6)
        self.vswap = struct.unpack_from("<I", data, self.gfxblock)[0]

    # Maps -------------------------------------------------------------------

    def map_headers(self):
        """[(slot, header offset, plane offsets, plane lengths, w, h, name)]"""
        out = []
        d = self.data
        for slot, off in enumerate(self.mapoffsets):
            if not off:
                continue
            pofs = struct.unpack_from("<4I", d, off)
            plen = struct.unpack_from("<4H", d, off + 16)
            w, h = struct.unpack_from("<2H", d, off + 24)
            name = d[off + 28:off + 60].split(b"\0")[0].decode("latin1")
            if d[off + 60:off + 64] != b"!ID!":
                raise ValueError(f"map {slot}: no !ID! after its header")
            out.append((slot, off, pofs, plen, w, h, name))
        return out

    def plane_raw(self, pofs, plen, p):
        start = GAMEMAPS + pofs[p]
        return self.data[start:start + plen[p]]

    def plane(self, pofs, plen, p, w, h):
        raw = self.plane_raw(pofs, plen, p)
        words = wolfdata.carmack_expand(raw[2:], struct.unpack_from("<H", raw, 0)[0])
        return wolfdata.rlew_expand(words, self.rlewtag)[: w * h]

    def maps(self):
        """[wolfdata.Map] with all four planes."""
        out = []
        for slot, off, pofs, plen, w, h, name in self.map_headers():
            planes = [self.plane(pofs, plen, p, w, h) for p in range(4)]
            out.append(wolfdata.Map(slot, name, w, h, planes))
        return out

    def wolf_maps(self, keep):
        """Standard MAPHEAD + GAMEMAPS (3 planes, Carmack data copied as is) for
        the first 'keep' map slots, and a side file with each map's full name
        and plane 3 (see MAPEXTRA_DOC)."""
        gamemaps = bytearray(b"TED5v1.0")
        offsets = [0] * MAPSLOTS
        extra = bytearray(b"ODLX" + struct.pack("<H", keep))
        headers = {h[0]: h for h in self.map_headers()}
        for slot in range(keep):
            if slot not in headers:
                extra += bytes(32) + bytes(8192)
                continue
            _, _, pofs, plen, w, h, name = headers[slot]
            starts = []
            for p in range(3):
                starts.append(len(gamemaps))
                gamemaps += self.plane_raw(pofs, plen, p)
            offsets[slot] = len(gamemaps)
            gamemaps += struct.pack("<3I3H2H", *starts, plen[0], plen[1], plen[2], w, h)
            gamemaps += name.encode("latin1")[:16].ljust(16, b"\0") + b"!ID!"
            extra += name.encode("latin1")[:32].ljust(32, b"\0")
            extra += struct.pack("<%dH" % (w * h), *self.plane(pofs, plen, 3, w, h))
        maphead = struct.pack("<H", self.rlewtag) + struct.pack("<%dI" % MAPSLOTS, *offsets)
        return maphead, bytes(gamemaps), bytes(extra)

    # Audio --------------------------------------------------------------------

    def audio(self):
        """(AUDIOHED, AUDIOT) with offsets relative to AUDIOT, as Wolf3D's are."""
        d = self.data
        offs = []
        k = self.audiodir
        while True:
            v = struct.unpack_from("<I", d, k)[0]
            if offs and (v < offs[-1] or v > self.gfxblock):
                break
            offs.append(v)
            k += 4
        base = offs[0]
        head = struct.pack("<%dI" % len(offs), *(o - base for o in offs))
        return head, d[base:offs[-1]]

    # Graphics -----------------------------------------------------------------

    def graphics(self):
        """(VGAHEAD, VGADICT, VGAGRAPH), VGAHEAD relative to VGAGRAPH."""
        d = self.data
        offs = []
        k = self.gfxblock + 4
        while True:
            v = d[k] | d[k + 1] << 8 | d[k + 2] << 16
            if offs and v != 0xFFFFFF and (v < offs[-1] or v > self.vswap):
                break
            offs.append(v)
            k += 3
        dictstart = k
        base = dictstart + 1024
        if offs[0] != base:
            raise ValueError("VGADICT is not where VGAHEAD says the pictures start")
        head = b"".join((o if o == 0xFFFFFF else o - base).to_bytes(3, "little") for o in offs)
        return head, d[dictstart:base], d[base:offs[-1]]

    def vswap_file(self):
        return self.data[self.vswap:]


MAPEXTRA_DOC = """MAPEXTRA.ODL: "ODLX", word map count, then per map slot a 32-byte
full name (GAMEMAPS only has room for 16) and its plane 3 (64x64 words)."""

# The game palette: ORB.EXE load image, DS:0x2514 (6-bit VGA values)
EXE_DS = 0x52400
EXE_PALETTE = EXE_DS + 0x2514


def palette(image):
    pal = image[EXE_PALETTE:EXE_PALETTE + 768]
    if max(pal) >= 64 or pal[-3:] != bytes([0x26, 0x00, 0x22]):
        raise ValueError("no palette at DS:0x2514 (not the v1.06 ORB.EXE?)")
    return pal


def jasc(pal):
    """The palette as a JASC .pal (values x4, as the TC's Data/Palettes are)."""
    rows = ["JASC-PAL", "0100", "256"]
    for i in range(0, 768, 3):
        rows.append(" ".join(str(v * 4) for v in pal[i:i + 3]))
    return "\n".join(rows) + "\n"
