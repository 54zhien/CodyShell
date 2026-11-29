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
mkdir -p /tmp/probe
cd /tmp/probe
{
  echo "---- valdi bootstrap"
  valdi bootstrap || echo "---- valdi bootstrap: exit=$?"
} 2>&1 | tee bootstrap.log
echo "---- tree"
ls -la
find . -maxdepth 2 -name "*.yaml" -o -maxdepth 2 -name "*.bzl" -o -maxdepth 2 -name "package.json" | head -40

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
