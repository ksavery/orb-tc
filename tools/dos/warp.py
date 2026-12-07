import sys, struct
D = sys.argv[1]; n = int(sys.argv[2])
d = bytearray(open(D + '/ORBU.EXE', 'rb').read())
base = struct.unpack_from('<H', d, 8)[0] * 16
at = base + 0x48d5  # NewGame: two redundant zero stores -> mov word [0x792c] (mapon), n
assert d[at:at + 6] == bytes.fromhex('a34879a34679'), d[at:at + 6].hex()
d[at:at + 6] = bytes([0xc7, 0x06, 0x2c, 0x79, n & 0xff, n >> 8])
open(D + '/ORBW.EXE', 'wb').write(d)
print('ORBW.EXE starts on map slot', n)
