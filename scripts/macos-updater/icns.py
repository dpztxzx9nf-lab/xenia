#!/usr/bin/env python3
"""Build a macOS .icns from the PNG images inside the Windows launcher icon."""
import struct
import sys
from pathlib import Path

TYPES = {
    16: b"icp4",
    32: b"icp5",
    64: b"icp6",
    128: b"ic07",
    256: b"ic08",
}


def ico_pngs(data):
    count = struct.unpack_from("<H", data, 4)[0]
    images = {}
    offset = 6
    for _ in range(count):
        width, height, _, _, _, _, size, start = struct.unpack_from("<BBBBHHII", data, offset)
        offset += 16
        width = width or 256
        height = height or 256
        blob = data[start:start + size]
        if width == height and blob.startswith(b"\x89PNG\r\n\x1a\n"):
            images[width] = blob
    return images


def icns_from_ico(ico_path, dest):
    images = ico_pngs(Path(ico_path).read_bytes())
    chunks = []
    for size, kind in TYPES.items():
        blob = images.get(size)
        if blob:
            chunks.append(kind + struct.pack(">I", 8 + len(blob)) + blob)
    if not chunks:
        raise SystemExit("launcher icon has no usable PNG sizes")
    body = b"".join(chunks)
    Path(dest).write_bytes(b"icns" + struct.pack(">I", 8 + len(body)) + body)


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit("usage: icns.py <Xenia.ico> <Xenia.icns>")
    icns_from_ico(sys.argv[1], sys.argv[2])
