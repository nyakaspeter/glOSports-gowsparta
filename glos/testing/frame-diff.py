# Compares two PNG frames (same size, 8-bit RGB/RGBA): mean absolute difference per channel and the
# share of pixels differing by more than 24 in any channel; writes a side-by-side image if asked.
#   python3 -I frame-diff.py a.png b.png [side-by-side.png]
import struct, sys, zlib
def read_png(path):
    d = open(path, 'rb').read(); assert d[:8] == b'\x89PNG\r\n\x1a\n'
    o, idat, w = 8, b'', 0
    while o < len(d):
        n, t = struct.unpack('>I4s', d[o:o + 8]); c = d[o + 8:o + 8 + n]; o += 12 + n
        if t == b'IHDR': w, h, bd, ct = struct.unpack('>IIBB', c[:10]); bpp = {2: 3, 6: 4}[ct]
        elif t == b'IDAT': idat += c
    raw = zlib.decompress(idat); stride = w * bpp; out = bytearray(); prev = bytearray(stride); p = 0
    for _ in range(h):
        f = raw[p]; line = bytearray(raw[p + 1:p + 1 + stride]); p += 1 + stride
        for i in range(stride):
            a = line[i - bpp] if i >= bpp else 0; b = prev[i]; c = prev[i - bpp] if i >= bpp else 0
            if f == 1: line[i] = (line[i] + a) & 255
            elif f == 2: line[i] = (line[i] + b) & 255
            elif f == 3: line[i] = (line[i] + (a + b) // 2) & 255
            elif f == 4:
                pa, pb, pc = abs(b - c), abs(a - c), abs(a + b - 2 * c)
                line[i] = (line[i] + (a if pa <= pb and pa <= pc else b if pb <= pc else c)) & 255
        out += bytes(line[k] for k in range(stride) if k % bpp < 3) if bpp == 4 else line; prev = line
    return w, h, out
def write_png(path, w, h, rgb):
    raw = b''.join(b'\0' + rgb[y * w * 3:(y + 1) * w * 3] for y in range(h))
    ch = lambda t, c: struct.pack('>I', len(c)) + t + c + struct.pack('>I', zlib.crc32(t + c) & 0xffffffff)
    open(path, 'wb').write(b'\x89PNG\r\n\x1a\n' + ch(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 2, 0, 0, 0)) + ch(b'IDAT', zlib.compress(raw)) + ch(b'IEND', b''))
w, h, a = read_png(sys.argv[1]); w2, h2, b = read_png(sys.argv[2]); assert (w, h) == (w2, h2)
diff = sum(abs(x - y) for x, y in zip(a, b)) / len(a)
big = sum(1 for i in range(0, len(a), 3) if max(abs(a[i + k] - b[i + k]) for k in range(3)) > 24) / (w * h)
print(f"{sys.argv[2]}: mean |diff| {diff:.2f}, pixels off by >24: {100 * big:.1f}%")
if len(sys.argv) > 3:
    sbs = b''.join(a[y * w * 3:(y + 1) * w * 3] + b[y * w * 3:(y + 1) * w * 3] for y in range(h))
    write_png(sys.argv[3], 2 * w, h, sbs)
