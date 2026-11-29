import plistlib

p = r"D:\OrcaWorkspace\CodyShell\ipa\x\Payload\y.app\Info.plist"
d = plistlib.load(open(p, "rb"))
for k in [
    "CFBundleIdentifier",
    "CFBundleShortVersionString",
    "CFBundleVersion",
    "MinimumOSVersion",
    "DTPlatformVersion",
    "UIDeviceFamily",
    "CFBundleExecutable",
]:
    print(k, "=", d.get(k))
