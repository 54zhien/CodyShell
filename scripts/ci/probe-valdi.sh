#!/usr/bin/env bash
# M0 toolchain probe. Never aborts the job: every step records its exit code so
# one missing dependency does not hide the rest of the picture.

set -uo pipefail

LOG="${PWD}/probe.log"
: > "${LOG}"
exec > >(tee -a "${LOG}") 2>&1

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

section "build (iOS ${VALDI_BUILD_MODE:-device})"
if [ "${VALDI_BUILD_MODE:-device}" = "simulator" ]; then
  run "valdi build ios (simulator)" valdi build ios --build_config debug --simulator --application //:y_app_ios
else
  # rules_apple refuses to package a device app without a provisioning_profile
  # attribute. We only need the packaged, ad-hoc signed .app so the IPA can be
  # re-signed on-device, so embed a throwaway profile and force the ad-hoc
  # identity instead of a real certificate.
  python3 - <<'PY'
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
  run "valdi build ios (device)" valdi build ios --build_config release --no-simulator \
    --application //:y_app_ios --bazel_args="--ios_signing_cert_name=-"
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
