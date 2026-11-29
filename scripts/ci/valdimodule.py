"""Read/write Valdi .valdimodule archives.

Layout (byte-exact, verified by round-trip on shipped archives):

    zstd( magic[4] | bodyLength:u32le | body )

where body is a sequence of entries, each

    length:u32le (bit 31 set when padded) | bytes | zero padding to a 4 byte boundary

`length` counts only the bytes, not the length field or the padding.
"""

import pathlib
import sys

import zstandard

PADDING_BIT = 0x80000000
ALIGN = 4


def _read(buf: bytes, off: int):
    raw = int.from_bytes(buf[off : off + 4], "little")
    size = raw & ~PADDING_BIT
    off += 4
    data = buf[off : off + size]
    off += size
    if raw & PADDING_BIT:
        off += (-size) % ALIGN
    return data, off


def unpack(path: str):
    blob = pathlib.Path(path).read_bytes()
    raw = (
        zstandard.ZstdDecompressor().decompress(blob, max_output_size=64 << 20)
        if blob[:4] == b"\x28\xb5\x2f\xfd"
        else blob
    )
    magic = raw[:4]
    off = 8
    entries = []
    while off < len(raw):
        name, off = _read(raw, off)
        data, off = _read(raw, off)
        entries.append((name, data))
    return magic, entries


def pack(magic: bytes, entries, level: int = 19) -> bytes:
    body = bytearray()
    for name, data in entries:
        for chunk in (name, data):
            pad = (-len(chunk)) % ALIGN
            body += (len(chunk) | (PADDING_BIT if pad else 0)).to_bytes(4, "little")
            body += chunk
            body += b"\x00" * pad
    header = magic + len(body).to_bytes(4, "little")
    return zstandard.ZstdCompressor(level=level).compress(header + bytes(body))


def main(argv):
    if not argv:
        print("usage: valdimodule.py <archive> [entry-prefix]")
        return
    magic, entries = unpack(argv[0])
    print(f"magic={magic.hex()} entries={len(entries)}")
    prefix = argv[1] if len(argv) > 1 else ""
    for name, data in entries:
        text = name.decode("utf-8", "replace")
        if prefix and not text.startswith(prefix):
            continue
        print(f"{len(data):8d}  {text}")


if __name__ == "__main__":
    main(sys.argv[1:])
