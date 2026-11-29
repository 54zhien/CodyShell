"""Unpack a .valdimodule container.

Format (compiler/compiler/Compiler/Sources/Utils/ValdiModuleBuilder.swift):
  zstd( magic:u32 | payloadLength:u32 | (nameLen:u32 name)(dataLen:u32 data) ... )
where a length field's top bit means the entry is padded to an 8-byte boundary.
"""

import sys
import zstandard

sys.stdout.reconfigure(encoding="utf-8", errors="backslashreplace")

MAGIC_SIZE = 4
PADDING_BIT = 0x80000000


def padding(size: int) -> int:
    aligned = (size + 7) & ~7
    return aligned - size


def read_valdi_data(buf: bytes, off: int):
    raw = int.from_bytes(buf[off : off + 4], "little")
    off += 4
    size = raw & ~PADDING_BIT
    data = buf[off : off + size]
    off += size
    if raw & PADDING_BIT:
        off += padding(size)
    return data, off


def unpack(path: str):
    blob = open(path, "rb").read()
    if blob[:4] == b"\x28\xb5\x2f\xfd":
        blob = zstandard.ZstdDecompressor().decompress(blob, max_output_size=64 << 20)
    if blob[:4] != b"VALD":
        print("unexpected magic:", blob[:4])
    total = int.from_bytes(blob[4:8], "little")
    off = 8
    entries = []
    while off < len(blob):
        name, off = read_valdi_data(blob, off)
        data, off = read_valdi_data(blob, off)
        entries.append((name.decode("utf-8", "replace"), data))
    print(f"{path}: {len(blob)} bytes, declared {total}, {len(entries)} entries")
    for name, data in entries:
        print(f"  {len(data):>9}  {name}")
    return entries


if __name__ == "__main__":
    for p in sys.argv[1:]:
        unpack(p)
