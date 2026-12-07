"""Build run/Orb-data.pk3 from the staged Orb of Dilaaria data: what the mod
needs from the player's copy, in forms the engine reads (never committed).

  Data/Palettes/ODL.pal      the game palette (ORB.EXE DS:0x2514)
  Graphics/ODL/<chunk>.png   VGAGRAPH pictures (three fonts first: pictures from chunk 4)
  TEXTURES.ODL               names for them (ODLV<chunk>), sky panoramas, wall patches
  Graphics/ODL/SKY<p>.png    sky panoramas from VSWAP pages <p>...
  Graphics/ODL/PATCH*.png    walls with their patches drawn on (object codes 1001-3024)
  LANGUAGE.ODL               messages (chunk 202), books (201)
  Data/ODL/Help.txt          Read This! (chunk 190); End.txt (200); Bestiary/<n>.txt (203+)
  Sounds/ODL/*.wav, SNDINFO.ODL   digitized (VSWAP, DigiMap DS:0xd4) and AdLib sounds as orb/sndXX
  Music/ODLMUS<nn>.lmp       the 26 songs (AUDIOT 309-334), wrapped as the TC's are
  MAPINFO.ODL                the 65 maps: names, songs (header word 7), level numbers 8001+

The AdLib renderer is tools/adlibsfx.cpp compiled against a Wolf4SDL fmopl.cpp
($WOLF4SDL, default ~/Projects/areyep-ref/eod4sdl); without one, PC-speaker-free
silence for those sounds.

usage: assets.py STAGED-DIR
"""
import io
import os
import shutil
import struct
import subprocess
import sys
import tempfile
import wave
import zipfile
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).parent))
import clouds
import fonts
import orbdata
import vgagraph
import wolfdata

ROOT = Path(__file__).resolve().parent.parent
FIRSTPIC = 4
NUMSOUNDS = 103
ADLIB_START = 103
MUSIC_START = 309
DIGIMAP = orbdata.EXE_DS + 0xD4  # sound numbers in sample order, ending with 103
TEXT_HELP, TEXT_END, TEXT_BOOKS, TEXT_MESSAGES = 190, 200, 201, 202
TEXT_ARTICLES = range(203, 214)
TRANSPARENT = 0xFF  # patch pages' see-through colour
PATCH_BASE = 161    # patch n is VSWAP page 161 + n (0x10e04)


SIGNON = 0x38A70  # VL_MemToScreen source at 0x587b (segment 0x38a7)


def png(im):
    buf = io.BytesIO()
    im.save(buf, "PNG")
    return buf.getvalue()


def wav(pcm, rate=7042):
    buf = io.BytesIO()
    with wave.open(buf, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(1)
        w.setframerate(rate)
        w.writeframes(pcm)
    return buf.getvalue()


def digi_sounds(vs):
    info = vs.chunk(vs.chunks - 1)
    out = []
    for i in range(len(info) // 4):
        start, length = struct.unpack_from("<2H", info, 4 * i)
        if start == 0xFFFF:
            break
        data, page = b"", vs.sound_start + start
        while len(data) < length and page < vs.chunks - 1:
            data += vs.chunk(page)
            page += 1
        out.append(data[:length])
    return out


def digimap(image):
    out, k = {}, DIGIMAP
    while True:
        s = struct.unpack_from("<H", image, k)[0]
        if s == NUMSOUNDS:
            return out
        out[s] = (k - DIGIMAP) // 2
        k += 2


def adlib_sounds(staged):
    ref = Path(os.environ.get("WOLF4SDL", Path.home() / "Projects/areyep-ref/eod4sdl"))
    if not (ref / "fmopl.cpp").exists():
        print(f"warning: no fmopl.cpp under {ref}; skipping AdLib sounds")
        return {}
    exe = ROOT / "run" / "adlibsfx"
    src = ROOT / "tools" / "adlibsfx.cpp"
    if not exe.exists() or exe.stat().st_mtime < src.stat().st_mtime:
        cxx = shutil.which(os.environ.get("CXX", "g++"))
        if not cxx:
            print("warning: no C++ compiler; skipping AdLib sounds")
            return {}
        subprocess.run([cxx, "-O2", "-w", f"-I{ref}", str(src), str(ref / "fmopl.cpp"), "-o", str(exe)], check=True)
    with tempfile.TemporaryDirectory() as tmp:
        subprocess.run([str(exe), str(staged / "AUDIOHED.ODL"), str(staged / "AUDIOT.ODL"),
                        str(ADLIB_START), str(NUMSOUNDS), tmp], check=True, stdout=subprocess.DEVNULL)
        return {int(p.stem[5:]): p.read_bytes() for p in Path(tmp).glob("ADLIB*.wav")}


def imf_lump(chunk):
    """A song as the TC wraps them: ADLIB header, 32-bit length, IMF data (the
    last event's delay dropped so it loops at once, as id's player does)."""
    length = struct.unpack("<H", chunk[:2])[0]
    data = bytearray(chunk[2:])
    if length >= 4:
        data[length - 2:length] = b"\x00\x00"
    return b"ADLIB\x01\x00\x00\x01" + struct.pack("<I", length) + bytes(data)


def wall_image(vs, page, pal):
    data = vs.wall(page)
    im = Image.new("RGB", (64, 64))
    px = im.load()
    for x in range(64):
        for y in range(64):
            px[x, y] = pal[data[x * 64 + y]]
    return im, data


def patched(vs, wall, patch, pal):
    im, _ = wall_image(vs, wall, pal)
    data = vs.wall(patch)
    px = im.load()
    for x in range(64):
        for y in range(64):
            c = data[x * 64 + y]
            if c != TRANSPARENT:
                px[x, y] = pal[c]
    return im


def roll(im, dx):
    out = Image.new(im.mode, im.size)
    out.paste(im.crop((im.width - dx, 0, im.width, im.height)), (0, 0))
    out.paste(im.crop((0, 0, im.width - dx, im.height)), (dx, 0))
    return out


MOONCOL = 256  # page 93's north window in the sky texture
SKYROWS = 96  # the panorama's height, matched on The Tower Gates' mountains
MOONROWS = 66  # Asunder's moon height, matched against DOS v1.06


def sky(vs, first, pal, pages=4, shift=0):
    """A panorama of 'pages' wall pages side by side, four times round the sky
    (256 texels to each 90 degrees, as the sky spans step).
    The sky spans (0x1293c mode 3) stretch its 64 rows from the horizon to the
    top of the view, so the 128-high sky is the panorama doubled in height."""
    im = Image.new("RGB", (64 * pages * 4, 64))
    for k in range(pages * 4):
        # Page 117 is the fire sky (0x12d43): slot k shows 117 + (k + shift) % 8
        page = first + (k % pages + shift) % 8 if first == 117 else first + k % pages
        part, _ = wall_image(vs, page, pal)
        im.paste(part, (64 * k, 0))
    # DOS: texel = column * 256 / view width + a 90-degree phase (0x129d9),
    # so the centre shows texel 128 facing a cardinal direction and texels
    # run rightward. UZDoom centres column 0 and runs leftward: its column j
    # is DOS's texel (128 - j) mod 256
    period = im.crop((0, 0, 256, 64))
    flipped = Image.new("RGB", im.size)
    for j in range(im.width):
        flipped.paste(period.crop(((128 - j) % 256, 0, (128 - j) % 256 + 1, 64)), (j, 0))
    im = flipped
    if first == 93:
        # Page 93 shows only between 54 and 126 degrees (0x12cf0: the moon,
        # once), black (colormap entry 0) elsewhere
        keep = Image.new("RGB", im.size, (0, 0, 0))
        span = 256 * 36 // 90
        keep.paste(im.crop((MOONCOL - span, 0, MOONCOL + span, 64)), (MOONCOL - span, 0))
        im = keep
    out = Image.new("RGB", (im.width, 128), im.getpixel((0, 0)))
    # Keep the top of the moon's glow in place and leave black sky below it.
    rows = MOONROWS if first == 93 else SKYROWS
    out.paste(im.resize((im.width, rows), Image.NEAREST), (0, 128 - SKYROWS))
    return out


def play_border(pal):
    """The TC's 3x3-cell view border in Orb's colours (DrawPlayBorder 0xd77e):
    palette 5 around the view, a palette 0 line above and left of it, palette 10
    below and right."""
    im = Image.new("RGB", (9, 9), pal[5])
    px = im.load()
    for k in range(9):
        px[k, 2] = px[2, k] = pal[0]   # top and left cells' inner edge
        px[k, 6] = px[6, k] = pal[10]  # bottom and right cells' inner edge
    return im


def language(messages, books, image):
    def esc(t):
        return t.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")
    out = ["[enu default]\n"]
    # CP_NewGame's four difficulty strings, each in a 42-byte menu record.
    for n, start in enumerate(range(0x38402, 0x384AA, 42)):
        label = image[start:start + 42].split(b"\0", 1)[0].decode("latin1")
        out.append(f'ORB_SKILL_{n} = "{esc(label)}";\n')
    for line in messages.replace("\r", "").split("\n"):
        parts = line.split(" ", 2)
        if len(parts) == 3 and parts[0].isdigit() and parts[1].isdigit():
            out.append(f'ORB_MSG_{int(parts[1])}_{int(parts[0])} = "{esc(parts[2].strip())}";\n')
    for n, text in enumerate(books.replace("\r", "").split("^X")):
        text = text.strip("\n")
        if text.strip():
            out.append(f'ORB_BOOK_{n + 1} = "{esc(text)}";\n')
    return "".join(out)


def mapinfo(staged):
    maps = wolfdata.read_maps((staged / "MAPHEAD.ODL").read_bytes(), (staged / "GAMEMAPS.ODL").read_bytes())
    extra = (staged / "MAPEXTRA.ODL").read_bytes()
    out = ["// Generated by tools/assets.py: Orb of Dilaaria's maps (next maps come from the exits: OrbLevel.Exit)\n"]
    for m in maps:
        name = extra[6 + m.index * (32 + 8192):][:32].split(b"\0")[0].decode("latin1").replace('"', "'")
        song = m.planes[2][7] if len(m.planes[2]) > 7 else 0
        scene = m.index + 1 if m.index < 30 else m.planes[2][0]
        # LevelCompleted (0xb4c5) reads quarter-minutes and defaults to two minutes.
        par = (m.planes[2][63] or 8) * 15 if scene % 5 else 0
        out.append(f'\nmap ODL_{m.index + 1:02d} "{name}"\n{{\n\tlevelnum = {8001 + m.index}\n'
                   f'\tmusic = ODLMUS{song:02d}\n\tpar = {par}\n\tnext = ODL_{m.index + 2:02d}\n}}\n')
    return "".join(out), maps


def main():
    staged = Path(sys.argv[1])
    image = (staged / "ORB.ODL").read_bytes()
    pal6 = orbdata.palette(image)
    pal = [tuple(v * 4 for v in pal6[i:i + 3]) for i in range(0, 768, 3)]
    vg = vgagraph.VGAGraph(*((staged / f"{n}.ODL").read_bytes() for n in ("VGAHEAD", "VGAGRAPH", "VGADICT")))
    vs = wolfdata.VSwap((staged / "VSWAP.ODL").read_bytes())
    out = staged / "Orb-data.pk3"
    tex = ["// Generated by tools/assets.py from the staged data\n"]

    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("Data/Palettes/ODL.pal", orbdata.jasc(pal6))

        npics = 0
        for i, (w, h) in enumerate(vg.picsizes):
            n = i + FIRSTPIC
            try:
                im = vg.picture(n, pal, first=FIRSTPIC)
            except (IndexError, ValueError):
                continue
            z.writestr("Graphics/ODL/%04d.png" % n, png(im))
            tex.append('Graphic ODLV%04d, %d, %d { Patch "Graphics/ODL/%04d.png", 0, 0 }\n' % (n, w, h, n))
            npics += 1

        # The sign-on screen, linked into ORB.EXE (tools/signon.py)
        so = image[SIGNON:SIGNON + 64000]
        im = Image.new("RGB", (320, 200))
        im.putdata([pal[b] for b in so])
        z.writestr("Graphics/ODL/SIGNON.png", png(im))
        tex.append('Graphic ODLSIGN, 320, 200 { Patch "Graphics/ODL/SIGNON.png", 0, 0 }\n')

        # The runes of the manual's first heading (VGAGRAPH font 3, ^F3): a
        # font folder; the texts' ^Fn become the TC's ^F[name]
        _, runes = fonts.glyphs(vg.chunk(3))
        for c, im in runes.items():
            rgba = Image.new("RGBA", im.size, (255, 255, 255, 0))
            if c != 32:  # the help reader steps over spaces; the font's own is a dot
                rgba.putalpha(im)
            z.writestr("fonts/ODLRunes/%04X.png" % c, png(rgba))

        # Texts
        fontnames = {"^F1": "^F[SmallFont]", "^F2": "^F[BigFont]", "^F3": "^F[ODLRunes]"}

        def text(n):
            t = vg.chunk(n).decode("latin1")
            for k, v in fontnames.items():
                t = t.replace(k, v)
            return t
        z.writestr("LANGUAGE.ODL", language(text(TEXT_MESSAGES), text(TEXT_BOOKS), image))
        z.writestr("Data/ODL/Help.txt", text(TEXT_HELP).replace("\r", "").split("^E")[0])
        z.writestr("Data/ODL/End.txt", text(TEXT_END).replace("\r", "").split("^E")[0])
        for n in TEXT_ARTICLES:
            z.writestr("Data/ODL/Bestiary/%d.txt" % n, text(n).replace("\r", "").split("^E")[0])

        # Maps and music
        info, maps = mapinfo(staged)
        z.writestr("MAPINFO.ODL", info)
        head = (staged / "AUDIOHED.ODL").read_bytes()
        audiot = (staged / "AUDIOT.ODL").read_bytes()
        offs = struct.unpack("<%dI" % (len(head) // 4), head)
        songs = 0
        for n in range(MUSIC_START, len(offs) - 1):
            z.writestr("Music/ODLMUS%02d.lmp" % (n - MUSIC_START), imf_lump(audiot[offs[n]:offs[n + 1]]))
            songs += 1

        # Sounds: digitized where the DigiMap has one, else the AdLib version
        dmap = digimap(image)
        digis = digi_sounds(vs)
        for d, pcm in enumerate(digis):
            z.writestr("Sounds/ODL/ODS%03d.wav" % d, wav(pcm))
        adlib = adlib_sounds(staged)
        for s, data in adlib.items():
            z.writestr("Sounds/ODL/OAL%03d.wav" % s, data)
        snd = ["// Generated by tools/assets.py: orb/sndXX is Orb's sound XX (hex)\n"]
        for s in range(NUMSOUNDS):
            if s in dmap and dmap[s] < len(digis):
                snd.append("orb/snd%02x ODS%03d\n" % (s, dmap[s]))
            elif s in adlib:
                snd.append("orb/snd%02x OAL%03d\n" % (s, s))
        z.writestr("SNDINFO.ODL", "".join(snd))

        # Skies (header word 12 / +10 per area set) and wall patches used in the maps
        skies, patches = set(), set()
        for m in maps:
            for setn in range(5):
                w = 12 + 10 * setn
                if w < len(m.planes[2]) and 63 <= m.planes[2][w] < vs.sprite_start:
                    skies.add(m.planes[2][w])
            for i, code in enumerate(m.planes[1]):
                for base in (1000, 2000, 3000):
                    if base < code <= base + 24 and 0 < m.planes[0][i] < 64:
                        patches.add((m.planes[0][i] - 1, code - base))
        skies.add(113)
        # The fire sky steps two pages every 8 of Orb's tics (0x12d49)
        anim = ["// Generated by tools/assets.py\n"]
        if 117 in skies:
            for step in range(1, 4):
                name = "ODLSK117%d" % step
                z.writestr("Graphics/ODL/%s.png" % name, png(sky(vs, 117, pal, shift=2 * step)))
                tex.append('Texture %s, 1024, 128 { Patch "Graphics/ODL/%s.png", 0, 0 }\n' % (name, name))
            anim.append("texture ODLSKY117\n\tpic ODLSKY117 tics 4\n" + "".join("\tpic ODLSK117%d tics 4\n" % k for k in range(1, 4)))
        z.writestr("ANIMDEFS.ODL", "".join(anim))
        for p in sorted(skies):
            z.writestr("Graphics/ODL/SKY%d.png" % p, png(sky(vs, p, pal)))
            tex.append('Texture ODLSKY%d, 1024, 128 { Patch "Graphics/ODL/SKY%d.png", 0, 0 }\n' % (p, p))
        for wall, n in sorted(patches):
            name = "ODLP%03d%02d" % (wall, n)
            z.writestr("Graphics/ODL/%s.png" % name, png(patched(vs, wall, PATCH_BASE + n, pal)))
            tex.append('WallTexture %s, 64, 64 { Patch "Graphics/ODL/%s.png", 0, 0 }\n' % (name, name))
        # Split doors (lock 6, codes 102/103): the door's two halves as sprites
        # that slide apart (OrbSplitDoor)
        door, _ = wall_image(vs, vs.sprite_start - 8 + 6, pal)  # lock 6: DOORWALL+6
        for k, letter in enumerate("AB"):
            half = door.crop((32 * k, 0, 32 * k + 32, 64))
            z.writestr("Graphics/ODL/DOORHALF%s.png" % letter, png(half))
            tex.append('Sprite ODSP%s0, 32, 64 { Offset 16, 64 Patch "Graphics/ODL/DOORHALF%s.png", 0, 0 }\n' % (letter, letter))
        # Clouds (header words 15-18, +10 per area set): ORB.EXE's own cloud
        # maps (tools/clouds.py), 256x256 at a texel a unit; gaps, where Orb
        # shows the sky through them, take the sky's top colour
        exe = clouds.emu.Exe(staged / "ORB.ODL")
        for slot, m in enumerate(maps):
            if not m:
                continue
            for setn in range(5):
                if not m.planes[2][15 + 10 * setn]:
                    continue
                cm = clouds.clouds(m.planes[2][:64], setn, exe)
                page = m.planes[2][12 + 10 * setn] or 113
                gap = sky(vs, page, pal).getpixel((0, 0))
                im = Image.new("RGB", (256, 256))
                im.putdata([gap if b == 0xFF else pal[b] for b in cm])
                name = "ODLCL%02d%d" % (slot, setn)
                z.writestr("Graphics/ODL/%s.png" % name, png(im))
                tex.append('Flat %s, 256, 256 { Patch "Graphics/ODL/%s.png", 0, 0 }\n' % (name, name))
        # The night sky (0x11a09, header words 10 and 11): 400 stars, fixed in
        # direction, palette 0x1f + depth (0-15) + twinkle (0-8): white into
        # the reds. Drawn 4x finer than the sky's texels so a star is a pixel.
        import random
        rnd = random.Random(0x11A09)
        stars = Image.new("RGB", (4096, 512), (0, 0, 0))
        for _ in range(400):
            x, y = rnd.randrange(4096), rnd.randrange(16, 500)
            c = pal[min(0xFF, 0x1F + rnd.randrange(16) + rnd.choice((0, 2, 4, 6, 8)))]
            stars.paste(c, (x, y, min(4096, x + 2), y + 2))
        z.writestr("Graphics/ODL/STARS.png", png(stars))
        tex.append('Texture ODLSTARS, 4096, 512 { XScale 4 YScale 4 Patch "Graphics/ODL/STARS.png", 0, 0 }\n')

        # Rain drops (0x11c07): three pixels, palette base + distance (0-13),
        # +1 and +2 above it; bases 0x10 grey, 0x20 red, 0x60 green, 0x90 blue
        for base in (0x10, 0x20, 0x60, 0x90):
            for d in range(14):
                im = Image.new("RGB", (1, 3))
                for k in range(3):
                    im.putpixel((0, 2 - k), pal[base + d + k])
                name = "ODLRN%02X%X" % (base, d)
                z.writestr("Graphics/ODL/%s.png" % name, png(im))
                tex.append('Sprite %s, 1, 3 { Offset 0, 3 Patch "Graphics/ODL/%s.png", 0, 0 }\n' % (name, name))
        z.writestr("TEXTURES.ODL", "".join(tex))
        z.writestr("Graphics/Borders/HUDBorder.png", png(play_border(pal)))

    print(f"{out}: {npics} pictures, {songs} songs, {len(digis)} digitized + {len(adlib)} AdLib sounds, "
          f"{len(skies)} skies, {len(patches)} patched walls")


if __name__ == "__main__":
    main()
