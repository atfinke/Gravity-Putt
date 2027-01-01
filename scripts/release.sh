#!/bin/bash
set -euo pipefail
REPOSITORY_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
TOOLS=${APPLE_RELEASE_TOOLS_DIR:-$HOME/apple-release-tools}
if ! TOOLS=$(cd "$TOOLS" 2>/dev/null && pwd -P) ||
  [ "$(git -C "$TOOLS" rev-parse HEAD 2>/dev/null || true)" != 0a05c33d93befb896dda906ccfb11fd483d9f3a4 ] ||
  [ "$(git hash-object "$TOOLS/release.sh" 2>/dev/null || true)" != 1f158ba599756aacb2f3a1c6c787906fc3da7e2e ]; then
  echo 'Install atfinke/apple-release-tools at v1.0.2 and set APPLE_RELEASE_TOOLS_DIR to its checkout.' >&2
  exit 1
fi
cd "$REPOSITORY_ROOT"
exec "$TOOLS/release.sh" "$@"
