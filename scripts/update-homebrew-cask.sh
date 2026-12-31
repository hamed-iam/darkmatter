#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -ne 3 ]; then
  echo "usage: $0 <version> <dmg-sha256> <tap-dir>" >&2
  exit 1
fi

VERSION="${1#v}"
SHA256="$2"
TAP_DIR="$3"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TEMPLATE="$ROOT/packaging/homebrew/dark-matter.rb.tmpl"

if ! [[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+([.-][0-9A-Za-z.-]+)?$ ]]; then
  echo "error: invalid version: $VERSION" >&2
  exit 1
fi
if ! [[ "$SHA256" =~ ^[0-9a-f]{64}$ ]]; then
  echo "error: invalid SHA256: $SHA256" >&2
  exit 1
fi
if [ ! -f "$TEMPLATE" ]; then
  echo "error: missing cask template: $TEMPLATE" >&2
  exit 1
fi

mkdir -p "$TAP_DIR/Casks"
sed -e "s/__VERSION__/$VERSION/g" -e "s/__SHA256__/$SHA256/g" "$TEMPLATE" > "$TAP_DIR/Casks/dark-matter.rb"
echo "Updated $TAP_DIR/Casks/dark-matter.rb to v$VERSION ($SHA256)"
