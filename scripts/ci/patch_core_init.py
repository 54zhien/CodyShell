"""Make the ChatGPT fork's valdi_core boot on the OSS Valdi runtime.

The fork bundle assumes a CommonJS `module` global that OSS Valdi never
defines, so its Init.js throws "Cannot read property 'package' of undefined" (or
a ReferenceError) before the first render. Each reference is guarded; the
runtime then falls back to `runtime.package`, which OSS provides.
"""

import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).parent))
import valdimodule  # noqa: E402

ARCHIVE = pathlib.Path(r"D:\OrcaWorkspace\CodyShell\shell\core\valdi_core.valdimodule")
ENTRY = b"src/Init.js"

GUARD = 'typeof module!=="undefined"&&module'

REPLACEMENTS = [
    ("if(module&&module.loader)return;", f"if({GUARD}&&module.loader)return;"),
    (
        "const r=module.package||runtime.package",
        f"const r=({GUARD}&&module.package)||runtime.package",
    ),
    (
        "module.nativeModulesReady?",
        f"({GUARD}&&module.nativeModulesReady)?",
    ),
]


def main():
    magic, entries = valdimodule.unpack(str(ARCHIVE))
    out = []
    changed = 0
    for name, data in entries:
        if name == ENTRY:
            text = data.decode("utf-8")
            for old, new in REPLACEMENTS:
                if new in text:
                    continue
                count = text.count(old)
                if count != 1:
                    raise SystemExit(f"expected 1 match for {old!r}, found {count}")
                text = text.replace(old, new)
                changed += 1
            data = text.encode("utf-8")
        out.append((name, data))
    if changed:
        ARCHIVE.write_bytes(valdimodule.pack(magic, out))
    print(f"patched {changed} reference(s)")


if __name__ == "__main__":
    main()
