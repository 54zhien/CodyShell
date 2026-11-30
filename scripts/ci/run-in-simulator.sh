#!/usr/bin/env bash
# Boots a simulator, installs the freshly built app, launches the shell root
# component and captures a screenshot plus the process log.

set -uo pipefail

OUT="${GITHUB_WORKSPACE:-/tmp}/out"
mkdir -p "$OUT"

echo "---- workspace"
ls -la /tmp/probe/app 2>&1 | head -20
echo "---- bazel-bin"
ls -la /tmp/probe/app/bazel-bin 2>&1 | head -25
APP=$(find -L /tmp/probe/app/bazel-bin -maxdepth 4 -name "*.app" -type d 2>/dev/null | head -1)
if [ -z "$APP" ]; then
  IPA=$(find -L /tmp/probe/app/bazel-bin -maxdepth 2 -name "*.ipa" 2>/dev/null | head -1)
  if [ -n "$IPA" ]; then
    echo "unpacking $IPA"
    rm -rf /tmp/simipa && mkdir -p /tmp/simipa
    unzip -q "$IPA" -d /tmp/simipa
    APP=$(find /tmp/simipa/Payload -maxdepth 1 -name "*.app" -type d 2>/dev/null | head -1)
  fi
fi
echo "app bundle: ${APP:-none}"
if [ -z "$APP" ]; then
  echo "no app bundle, nothing to launch"
  exit 0
fi

DEVICE=$(xcrun simctl list devices available -j | python3 -c "import json,sys; d=json.load(sys.stdin)['devices']; print(next(x['name'] for k,v in d.items() if 'iOS' in k for x in v if x['name'].startswith('iPhone')))" 2>/dev/null || echo "iPhone 17")
bash "${GITHUB_WORKSPACE}/scripts/ci/overlay-core-modules.sh" "$APP"
echo "device: $DEVICE"

xcrun simctl boot "$DEVICE" 2>/dev/null || true
for i in $(seq 1 60); do
  if xcrun simctl list devices | grep -q "$DEVICE (.*) (Booted)"; then echo "booted after ${i}0s"; break; fi
  sleep 10
done

xcrun simctl install booted "$APP" && echo "installed"
xcrun simctl launch booted com.website.y 2>&1 | head -5
sleep 10

xcrun simctl io booted screenshot "$OUT/screenshot.png" 2>&1 | head -3
xcrun simctl spawn booted log show --last 3m --predicate 'process == "y"' > "$OUT/app.log" 2>&1 || true
echo "---- app log tail"
grep -iE 'error|exception|fatal|valdi|component|module' "$OUT/app.log" | tail -40 || true
tail -30 "$OUT/app.log" 2>/dev/null || true
