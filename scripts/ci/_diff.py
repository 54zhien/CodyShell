import sys, pathlib
sys.path.insert(0, r"D:\OrcaWorkspace\CodyShell\scripts\ci")
import valdimodule as V

chat = r"D:\OrcaWorkspace\CodyShell\shell\_chatgpt_valdi_core.valdimodule"
oss  = r"D:\OrcaWorkspace\CodyShell\ipa\x\Payload\y.app\valdi_core.valdimodule"

def names(p):
    _, entries = V.unpack(p)
    return {n.decode() for n, _ in entries}

c, o = names(chat), names(oss)
print("chatgpt entries", len(c), "oss entries", len(o))
missing = sorted(n for n in c - o if not n.startswith("test/"))
print("missing in oss:", len(missing))
for n in missing: print("  ", n)
