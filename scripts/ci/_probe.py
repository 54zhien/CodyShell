import sys, zstandard
p = r"D:\OrcaWorkspace\CodyShell\shell\prebuilt\cel.valdimodule"
b = open(p,"rb").read()
raw = zstandard.ZstdDecompressor().decompress(b, max_output_size=1<<26)
print("magic", raw[:4].hex(), "declared", int.from_bytes(raw[4:8],"little"), "actual", len(raw)-8)
off = 8
for i in range(6):
    if off + 4 > len(raw): break
    v = int.from_bytes(raw[off:off+4],"little")
    padded = bool(v & 0x80000000); size = v & 0x7fffffff
    print(f"entry {i}: off={off} field={v:08x} padded={padded} size={size} -> ", end="")
    off += 4
    print(repr(raw[off:off+min(size,40)]))
    off += size
    if padded:
        pad = (-size) % 8
        print(f"   skipping {pad} pad -> next off {off+pad}")
        off += pad
