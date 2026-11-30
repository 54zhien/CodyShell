#!/usr/bin/env bash
# M0 toolchain probe. Never aborts the job: every step records its exit code so
# one missing dependency does not hide the rest of the picture.

set -uo pipefail

LOG="${PWD}/probe.log"
: > "${LOG}"
exec > >(tee -a "${LOG}") 2>&1

run_timeout() {
  local secs="$1"; shift
  "$@" & local pid=$!
  ( sleep "$secs"; kill -TERM "$pid" 2>/dev/null ) & local watchdog=$!
  wait "$pid"; local rc=$?
  kill "$watchdog" 2>/dev/null || true
  if [ "$rc" -eq 143 ]; then echo "---- killed after ${secs}s"; fi
  return "$rc"
}
section() {
  echo
  echo "=============================================================="
  echo "== $*"
  echo "=============================================================="
}

run() {
  local name="$1"; shift
  echo
  echo "---- ${name}"
  local start; start=$(date +%s)
  "$@" || echo "---- ${name}: exit=$?"
  echo "---- ${name}: $(( $(date +%s) - start ))s"
}

export HOMEBREW_NO_AUTO_UPDATE=1
export HOMEBREW_NO_INSTALL_CLEANUP=1
export CI=1

section "host"
run "sw_vers" sw_vers
run "uname" uname -a
run "xcodebuild -version" xcodebuild -version
run "xcode-select -p" xcode-select -p
run "sdk" xcrun --sdk iphoneos --show-sdk-version
run "simulators" xcrun simctl list devices available

section "node"
run "node -v" node -v
run "npm -v" npm -v
run "valdi --version" valdi --version

section "doctor (before dev_setup)"
run "valdi doctor" valdi doctor

section "dev_setup"
run "valdi dev_setup" valdi dev_setup

section "doctor (after dev_setup)"
run "valdi doctor" valdi doctor

section "bootstrap"
rm -rf /tmp/probe
mkdir -p /tmp/probe/app
cd /tmp/probe/app
run "valdi bootstrap" bash -c 'yes y | valdi bootstrap'
echo "---- tree"
ls -la
find . -maxdepth 3 -type f | head -60; echo "MODULE.bazel:"; ls -la MODULE.bazel 2>/dev/null || true
find . -maxdepth 2 -name "*.yaml" -o -maxdepth 2 -name "*.bzl" -o -maxdepth 2 -name "package.json" | head -40

section "wire shell modules"
mkdir -p /tmp/probe/app/shell_prebuilt /tmp/probe/app/shell_assets
if ls "${GITHUB_WORKSPACE}"/shell/prebuilt/*.valdimodule >/dev/null 2>&1; then
  cp "${GITHUB_WORKSPACE}"/shell/prebuilt/*.valdimodule /tmp/probe/app/shell_prebuilt/
  echo "copied $(ls /tmp/probe/app/shell_prebuilt | wc -l) shell modules"
else
  echo "no prebuilt shell modules in repo"
fi
if ls "${GITHUB_WORKSPACE}"/shell/assets/* >/dev/null 2>&1; then
  cp "${GITHUB_WORKSPACE}"/shell/assets/* /tmp/probe/app/shell_assets/
  echo "copied shell assets: $(ls /tmp/probe/app/shell_assets | tr '\n' ' ')"
fi
python3 - <<'PY'
import os
import pathlib
import re

p = pathlib.Path("/tmp/probe/app/BUILD.bazel")
s = p.read_text()
if "shell_prebuilt" not in s:
    s = s.replace(
        "valdi_application(",
        'valdi_application(\n    resources = glob(["shell_prebuilt/*.valdimodule", "shell_assets/*"]),',
        1,
    )
    print("BUILD.bazel: resources patched")
s, n = re.subn(
    r'root_component_path = "[^"]*"',
    'root_component_path = "'
    + os.environ.get("ROOT_COMPONENT", "CodexFeatureRoot@codex_feature/src/CodexFeatureRoot")
    + '"',
    s,
    count=1,
)
print(f"BUILD.bazel: root_component_path rewritten ({n})")
p.write_text(s)
print("---- BUILD.bazel")
print(s)
PY
echo "---- app sources"
find modules -name "*.tsx" -o -name "*.ts" | head -30

section "patch valdi_tsx"
cd /tmp/probe/app
echo "---- prefetch"
bazel fetch //:y_app_ios --repo_env=VALDI_PLATFORM_DEPENDENCIES=ios >/tmp/probe/fetch.log 2>&1 || echo "fetch exited $?"
OUT=$(bazel info output_base 2>/dev/null || true)
echo "output_base: ${OUT:-none}"
for candidate in "$OUT/external/valdi~" "$OUT/external/valdi"; do
  if [ -d "$candidate" ]; then
    rm -rf /tmp/valdi-src
    cp -RL "$candidate" /tmp/valdi-src
    echo "copied valdi from $candidate"
    break
  fi
done
if [ -d /tmp/valdi-src/src/valdi_modules/src/valdi/valdi_tsx/src ]; then
  cat > /tmp/valdi-src/src/valdi_modules/src/valdi/valdi_tsx/src/CompilerIntrinsics.ts <<'TS'
export function isVersionAtLeast(version: number): boolean {
  const rt: any = (globalThis as any).runtime;
  return version === Number.MAX_SAFE_INTEGER || (rt != null && rt.apiVersion >= version);
}
TS
  echo "added valdi_tsx/src/CompilerIntrinsics.ts"
else
  echo "valdi source not found, skipping patch"
fi

CORE_SRC=/tmp/valdi-src/src/valdi_modules/src/valdi/valdi_core/src
if [ -d "$CORE_SRC" ]; then
  cat > "$CORE_SRC/ValdiRuntimeProvider.ts" <<'TS'
export function getValdiRuntime(): any {
  return (globalThis as any).runtime;
}
TS
  echo "added valdi_core/src/ValdiRuntimeProvider.ts"
fi

section "build (iOS ${VALDI_BUILD_MODE:-device})"
if [ "${VALDI_BUILD_MODE:-device}" = "simulator" ]; then
  run "valdi build ios (simulator)" valdi build ios --build_config debug --simulator --application //:y_app_ios --bazel_args="--override_module=valdi=/tmp/valdi-src"

else
  # rules_apple refuses to package a device app without a provisioning_profile
  # attribute. We only need the packaged, ad-hoc signed .app so the IPA can be
  # re-signed on-device, so embed a throwaway profile and force the ad-hoc
  # identity instead of a real certificate.
  python3 - <<'PY'
import os
import pathlib
p = pathlib.Path("/tmp/probe/app/BUILD.bazel")
s = p.read_text()
if "ios_provisioning_profile" not in s:
    s = s.replace(
        "valdi_application(",
        'valdi_application(\n    ios_provisioning_profile = "//:dummy.mobileprovision",',
        1,
    )
    p.write_text(s)
    print("patched BUILD.bazel")
else:
    print("BUILD.bazel already patched")
print(s.splitlines()[0:8])
PY
  printf 'placeholder' > /tmp/probe/app/dummy.mobileprovision

  # rules_apple extracts entitlements from the profile with `security cms -D`
  # (falling back to `openssl smime -verify -noverify`), so the placeholder has
  # to be a real CMS-signed plist. A throwaway self-signed certificate is enough:
  # we sign ad-hoc anyway and the profile is replaced when the IPA is re-signed.
  cat > /tmp/probe/profile.plist <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>AppIDName</key>
	<string>Valdi AdHoc</string>
	<key>ApplicationIdentifierPrefix</key>
	<array>
		<string>ABCDE12345</string>
	</array>
	<key>CreationDate</key>
	<date>2026-01-01T00:00:00Z</date>
	<key>Platform</key>
	<array>
		<string>iOS</string>
	</array>
	<key>IsXcodeManaged</key>
	<false/>
	<key>Entitlements</key>
	<dict>
		<key>application-identifier</key>
		<string>ABCDE12345.com.website.y</string>
		<key>com.apple.developer.team-identifier</key>
		<string>ABCDE12345</string>
		<key>get-task-allow</key>
		<true/>
		<key>keychain-access-groups</key>
		<array>
			<string>ABCDE12345.*</string>
		</array>
	</dict>
	<key>ExpirationDate</key>
	<date>2027-01-01T00:00:00Z</date>
	<key>Name</key>
	<string>Valdi AdHoc</string>
	<key>TeamIdentifier</key>
	<array>
		<string>ABCDE12345</string>
	</array>
	<key>TeamName</key>
	<string>Valdi</string>
	<key>TimeToLive</key>
	<integer>365</integer>
	<key>UUID</key>
	<string>00000000-0000-0000-0000-000000000000</string>
	<key>Version</key>
	<integer>1</integer>
</dict>
</plist>
PLIST

  openssl req -x509 -newkey rsa:2048 -nodes -days 2 \
    -keyout /tmp/probe/adhoc.key -out /tmp/probe/adhoc.crt \
    -subj "/CN=Valdi AdHoc" >/dev/null 2>&1
  openssl smime -sign -nodetach -in /tmp/probe/profile.plist \
    -signer /tmp/probe/adhoc.crt -inkey /tmp/probe/adhoc.key \
    -outform der -out /tmp/probe/app/dummy.mobileprovision
  security cms -D -i /tmp/probe/app/dummy.mobileprovision >/dev/null && echo "profile decodes with security cms" || echo "security cms decode failed (openssl fallback expected)"
  run "valdi build ios (device)" run_timeout 3600 valdi build ios --build_config release --no-simulator \
    --application //:y_app_ios --bazel_args="--ios_signing_cert_name=- --override_module=valdi=/tmp/valdi-src"
fi

section "package"
mkdir -p "${GITHUB_WORKSPACE:-/tmp}/out"
cp /tmp/probe/app/bazel-bin/*.ipa "${GITHUB_WORKSPACE:-/tmp}/out/" 2>/dev/null || echo "no ipa in bazel-bin"
ls -la "${GITHUB_WORKSPACE:-/tmp}/out" || true
for f in "${GITHUB_WORKSPACE:-/tmp}"/out/*.ipa; do
  [ -e "$f" ] || continue
  echo "---- $f"
  unzip -l "$f" | head -20
  rm -rf /tmp/ipa && mkdir -p /tmp/ipa && unzip -q "$f" -d /tmp/ipa
  bin=$(find /tmp/ipa/Payload -maxdepth 2 -type f -perm -111 | head -1)
  echo "binary: $bin"
  lipo -info "$bin" || true
  codesign -dv "$bin" 2>&1 | head -5 || true
  echo "---- valdimodule in bundle"
  ls -la /tmp/ipa/Payload/*/*.valdimodule 2>/dev/null | head -20 || echo "none"
  find /tmp/ipa/Payload -maxdepth 2 -name "embedded.mobileprovision" -print
done
section "build surface"
run "valdi build --help" valdi build --help
run "valdi install --help" valdi install --help
run "valdi projectsync --help" valdi projectsync --help

section "versions after setup"
run "bazelisk" bazelisk version
run "java" java -version
run "watchman" watchman --version

section "done"
echo "probe finished: $(date -u +%FT%TZ)"
