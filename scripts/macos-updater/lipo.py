#!/usr/bin/env python3
"""Create a universal Mach-O from thin arm64 and x86_64 slices."""
import struct
import sys
from pathlib import Path

FAT_MAGIC = 0xCAFEBABE
CPU_TYPE_X86_64 = 0x01000007
CPU_TYPE_ARM64 = 0x0100000C
ALIGN = 14  # 2^14 = 16384, matching common Apple slice alignment


def slice_info(data):
    magic = struct.unpack_from("<I", data, 0)[0]
    if magic not in (0xFEEDFACF, 0xCFFAEDFE):
        raise SystemExit("expected a 64-bit Mach-O slice")
    return struct.unpack_from("<II", data, 4)  # CPU type and subtype


def align_up(value, bits):
    mask = (1 << bits) - 1
    return (value + mask) & ~mask


def lipo(slices, dest):
    entries = []
    for path in slices:
        data = Path(path).read_bytes()
        entries.append((slice_info(data), data))
    header_size = 8 + 20 * len(entries)
    fat = bytearray(header_size)
    struct.pack_into(">II", fat, 0, FAT_MAGIC, len(entries))
    # Each entry must repeat its slice's own subtype, and nothing may follow the last slice:
    # codesign refuses the file otherwise.
    for i, ((cpu, subtype), data) in enumerate(entries):
        start = align_up(len(fat), ALIGN)
        fat.extend(b"\0" * (start - len(fat)))
        struct.pack_into(">IIIII", fat, 8 + 20 * i, cpu, subtype, start, len(data), ALIGN)
        fat.extend(data)
    Path(dest).write_bytes(fat)


if __name__ == "__main__":
    if len(sys.argv) != 4:
        raise SystemExit("usage: lipo.py <amd64-macho> <arm64-macho> <universal-out>")
    lipo(sys.argv[1:3], sys.argv[3])
