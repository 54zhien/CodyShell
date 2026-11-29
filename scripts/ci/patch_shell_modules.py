"""Rewrite shell module archives so they run on OSS Valdi.

The ChatGPT shell was compiled against a Valdi fork whose `valdi_tsx` exposes
`src/CompilerIntrinsics.isVersionAtLeast`. OSS Valdi has no such file, so the
require fails at runtime before any component renders.

The whole API is a one-liner:

    isVersionAtLeast(v) => v === Number.MAX_SAFE_INTEGER || runtime.apiVersion >= v

so we inline it at packaging time instead of shipping a forked module.
"""

import pathlib
import re
import sys

import zstandard

PADDING_BIT = 0x80000000
REQUIRE_RE = re.compile(
    r"""require\(\s*(['"])valdi_tsx/src/CompilerIntrinsics\1\s*\)"""
)
INLINE = (
    "({isVersionAtLeast:function(v){return v===Number.MAX_SAFE_INTEGER"
    "||runtime.apiVersion>=v}})"
)


def padding(size: int) -> int:
    return ((size + 7) & ~7) - size


def read_valdi_data(buf: bytes, off: int):
    raw = int.from_bytes(buf[off : off + 4], "little")
    off += 4
    size = raw & ~PADDING_BIT
    data = buf[off : off + size]
    off += size
    if raw & PADDING_BIT:
        off += padding(size)
    return data, off


def write_valdi_data(out: bytearray, data: bytes):
    out += (len(data) | PADDING_BIT).to_bytes(4, "little")
    out += data
    out += b"\x00" * padding(len(data))


def unpack(blob: bytes):
    if blob[:4] == b"\x28\xb5\x2f\xfd":
        blob = zstandard.ZstdDecompressor().decompress(blob, max_output_size=64 << 20)
    magic = blob[:4]
    off = 8
    entries = []
    while off < len(blob):
        name, off = read_valdi_data(blob, off)
        data, off = read_valdi_data(blob, off)
        entries.append((name, data))
    return magic, entries


def pack(magic: bytes, entries) -> bytes:
    body = bytearray()
    for name, data in entries:
        write_valdi_data(body, name)
        write_valdi_data(body, data)
    header = magic + len(body).to_bytes(4, "little")
    return zstandard.ZstdCompressor(level=19).compress(header + bytes(body))


def main(paths):
    total_files = 0
    changed_files = 0
    for path in paths:
        p = pathlib.Path(path)
        magic, entries = unpack(p.read_bytes())
        touched = 0
        out_entries = []
        for name, data in entries:
            if name.endswith(b".js"):
                total_files += 1
                text = data.decode("utf-8", "surrogateescape")
                new_text, n = REQUIRE_RE.subn(INLINE, text)
                if n:
                    touched += 1
                    changed_files += 1
                    data = new_text.encode("utf-8", "surrogateescape")
            out_entries.append((name, data))
        if touched:
            p.write_bytes(pack(magic, out_entries))
            print(f"{p.name}: rewrote {touched} file(s)")
    print(f"scanned {total_files} js entries, rewrote {changed_files}")


if __name__ == "__main__":
    main(sys.argv[1:])
