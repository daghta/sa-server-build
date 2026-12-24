#!/usr/bin/env python3
"""png2dtx.py - convert PNGs to LithTech .DTX (BPP_32, uncompressed).

The header is built from DtxHeader in
  Johnson_Engine/Runtime/shared/src/dtxmgr.h
and the payload layout from dtx_Create() in dtxmgr.cpp: after the header
come the mip levels back to back, each CalcImageSize(bpp,w,h) bytes,
halving in size every level, and for BPP_32 a row is exactly w*4 bytes
(no padding).  BPP_32 pixels are 0xAARRGGBB little endian, i.e. the bytes
in memory are B,G,R,A.

    python3 png2dtx.py in.png out.dtx [--mips N]
"""
import struct
import sys
from PIL import Image

DTX_COMMANDSTRING_LEN = 128
# DTX_FULLBRITE | DTX_SECTIONSFIXED, the value the shipped UI textures use
DTX_IFLAGS = (1 << 0) | (1 << 3)
CURRENT_DTX_VERSION = -5
LT_RESTYPE_DTX = 0
BPP_32 = 3          # BPPIdent: BPP_8P=0, BPP_8=1, BPP_16=2, BPP_32=3
MAX_DTX_MIPMAPS = 16


def header(w, h, nmips, extra=None):
    extra = extra or bytearray(12)
    extra[1] = nmips          # mipmaps to use at runtime
    extra[2] = BPP_32         # bpp ident
    return struct.pack(
        '<IiHHHHii12s128s',
        LT_RESTYPE_DTX,       # m_ResType
        CURRENT_DTX_VERSION,  # m_Version
        w, h,                 # m_BaseWidth, m_BaseHeight
        nmips,                # m_nMipmaps
        0,                    # m_nSections
        DTX_IFLAGS,           # m_IFlags
        0,                    # m_UserFlags
        bytes(extra),         # m_Extra[12]
        b'',                  # m_CommandString[128]
    )


def to_bgra(im):
    im = im.convert('RGBA')
    r, g, b, a = im.split()
    return Image.merge('RGBA', (b, g, r, a)).tobytes()


def convert(src, dst, mips=1):
    im = Image.open(src)
    w, h = im.size
    if w > 65535 or h > 65535:
        raise SystemExit('texture too large')
    if mips < 1:
        mips = 1
    mips = min(mips, MAX_DTX_MIPMAPS)

    out = bytearray(header(w, h, mips))
    cw, ch = w, h
    for i in range(mips):
        if i == 0:
            level = im
        else:
            level = im.resize((cw, ch), Image.LANCZOS)
        out += to_bgra(level)
        cw = max(1, cw // 2)
        ch = max(1, ch // 2)
    with open(dst, 'wb') as f:
        f.write(bytes(out))
    return len(out)


if __name__ == '__main__':
    if len(sys.argv) < 3:
        raise SystemExit(__doc__)
    src, dst = sys.argv[1], sys.argv[2]
    mips = 1
    if '--mips' in sys.argv:
        mips = int(sys.argv[sys.argv.index('--mips') + 1])
    n = convert(src, dst, mips)
    print('%s -> %s  %d bytes' % (src, dst, n))
