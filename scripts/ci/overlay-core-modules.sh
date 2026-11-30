#!/usr/bin/env bash
# Replace the OSS Valdi core bundles inside a built .app with the ones the
# ChatGPT shell was compiled against (they are supersets: fork-only modules such
# as valdi_core/src/ValdiRuntimeProvider only exist there).

set -uo pipefail

APP="${1:?usage: overlay-core-modules.sh <app bundle>}"
CORE="${GITHUB_WORKSPACE:-/tmp}/shell/core"

[ -d "$APP" ] || { echo "overlay: no app bundle at $APP"; exit 0; }
[ -d "$CORE" ] || { echo "overlay: no core modules at $CORE"; exit 0; }

for f in "$CORE"/*.valdimodule; do
  [ -e "$f" ] || continue
  cp "$f" "$APP/$(basename "$f")" && echo "overlay: $(basename "$f")"
done

rm -rf "$APP/_CodeSignature"
echo "overlay: dropped _CodeSignature (simulator ignores it, device re-signs anyway)"
