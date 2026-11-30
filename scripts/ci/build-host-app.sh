#!/usr/bin/env bash
# Build a thin host app around ChatGPT's own Valdi runtime.
#
# The shell (CodexFeatureRoot and the 120 Valdi modules) was compiled against
# OpenAI's Valdi fork: its module loader takes a package descriptor and its
# valdi_core ships 61 modules that open-source Valdi does not have. Instead of
# porting that fork, reuse the runtime that already matches it:
# OpenAIXPlat.framework, which contains both the fork's native Valdi and every
# native bridge the shell expects, plus its own module bundles.
#
# Output: out/CodyShell.ipa (arm64, unsigned — re-sign on device).

set -euo pipefail

ROOT="${GITHUB_WORKSPACE:-$(pwd)}"
IPA="${ROOT}/ChatGPT_1.2026.321.ipa"
if [ ! -f "$IPA" ]; then
  echo "---- fetch base ipa from the release"
  rm -rf /tmp/baseipa && mkdir -p /tmp/baseipa
  gh release download base-ipa -R 54zhien/CodyShell -p '*.ipa' -D /tmp/baseipa --clobber
  IPA=$(ls /tmp/baseipa/*.ipa | head -1)
fi
OUT="${ROOT}/out"
WORK="/tmp/hostapp"

rm -rf "$WORK"
mkdir -p "$WORK/payload" "$OUT"

echo "---- unzip base app"
unzip -q "$IPA" -d "$WORK/base"

APP="$WORK/payload/CodyShell.app"
cp -R "$WORK/base/Payload/ChatGPT.app" "$APP"
rm -f "$APP/ChatGPT" "$APP/ChatGPT.debug.dylib"
rm -rf "$APP/_CodeSignature"

echo "---- main.m"
cat > "$WORK/main.m" <<'MM'
#import <Foundation/Foundation.h>

extern void SCValdiAppMain(int argc, const char *argv[], NSString *rootComponentPath);

int main(int argc, char *argv[]) {
  @autoreleasepool {
    SCValdiAppMain(argc, (const char **)argv, @"CodexFeatureRoot@codex_feature/src/CodexFeatureRoot");
  }
  return 0;
}
MM

SDK=$(xcrun --sdk iphoneos --show-sdk-path)
echo "---- compile ($SDK)"
xcrun --sdk iphoneos clang \
  -arch arm64 \
  -miphoneos-version-min=18.0 \
  -fobjc-arc \
  -isysroot "$SDK" \
  -F "$APP/Frameworks" \
  -framework OpenAIXPlat \
  -framework Foundation \
  -framework UIKit \
  -Wl,-rpath,@executable_path/Frameworks \
  -Wl,-headerpad_max_install_names \
  "$WORK/main.m" \
  -o "$APP/CodyShell"

echo "---- Info.plist"
PB=/usr/libexec/PlistBuddy
$PB -c "Set :CFBundleExecutable CodyShell" "$APP/Info.plist"
$PB -c "Set :CFBundleIdentifier com.imzhien.cody" "$APP/Info.plist"
$PB -c "Set :CFBundleName Cody" "$APP/Info.plist"
$PB -c "Set :CFBundleDisplayName Cody" "$APP/Info.plist" 2>/dev/null || true

echo "---- package"
mkdir -p "$WORK/ipa/Payload"
rm -rf "$WORK/ipa/Payload/CodyShell.app"
mv "$APP" "$WORK/ipa/Payload/CodyShell.app"
(cd "$WORK/ipa" && zip -qry "$OUT/CodyShell.ipa" Payload)
ls -lh "$OUT/CodyShell.ipa"
APP="$WORK/ipa/Payload/CodyShell.app"
echo "---- layout"
ls "$APP" | head -20
echo "---- frameworks"
ls "$APP/Frameworks" | head -8
echo "---- modules in framework"
ls "$APP/Frameworks/OpenAIXPlat.framework" | grep -c valdimodule || true
