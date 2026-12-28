#!/usr/bin/env bash
# Packages the `dmctl` headless client for Linux or Windows (used in CI and release).
# Usage: scripts/package-cli.sh <linux|windows> [binary-path]
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

PLATFORM="${1:?usage: package-cli.sh <linux|windows> [binary-path]}"
VERSION="${VERSION:-0.1.0}"
DIST="$ROOT/dist/$PLATFORM"
mkdir -p "$DIST"

if [[ -z "${2:-}" ]]; then
  echo "==> Building dmctl [release]"
  swift build -c release --product dmctl
fi

case "$PLATFORM" in
  linux)
    BIN="${2:-$(swift build -c release --show-bin-path)/dmctl}"
    [[ -f "$BIN" ]] || { echo "error: $BIN not found" >&2; exit 1; }
    STAGE="$(mktemp -d)"
    cp "$BIN" "$STAGE/dmctl"
    chmod +x "$STAGE/dmctl"
    ARCHIVE="$DIST/dmctl-$VERSION-linux-$(uname -m).tar.gz"
    tar -czf "$ARCHIVE" -C "$STAGE" dmctl
    rm -rf "$STAGE"
    ;;
  windows)
    BIN="${2:-$(swift build -c release --product dmctl --show-bin-path)/dmctl.exe}"
    [[ -f "$BIN" ]] || { echo "error: $BIN not found" >&2; exit 1; }
    ARCHIVE="$DIST/dmctl-$VERSION-windows-x86_64.zip"
    if command -v zip >/dev/null 2>&1; then
      (cd "$(dirname "$BIN")" && zip -q -j "$ARCHIVE" "$(basename "$BIN")")
    else
      # Git Bash paths (/d/a/...) must be translated for PowerShell cmdlets.
      WIN_BIN="$(cygpath -w "$BIN" 2>/dev/null || echo "$BIN")"
      WIN_ARCHIVE="$(cygpath -w "$ARCHIVE" 2>/dev/null || echo "$ARCHIVE")"
      powershell.exe -NoProfile -Command "Compress-Archive -Path '$WIN_BIN' -DestinationPath '$WIN_ARCHIVE' -Force"
    fi
    ;;
  *)
    echo "error: unknown platform $PLATFORM" >&2
    exit 1
    ;;
esac

echo "Packaged $ARCHIVE"
