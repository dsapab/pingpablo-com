#!/usr/bin/env bash
# Update the self-hosted TypeIt library (assets/js/typeit.umd.js) to the
# latest npm release.
#
# 1. Compare the installed version (assets/js/typeit.version) with npm's latest.
# 2. Download the release tarball from the npm registry and verify it against
#    the SHA-512 the registry publishes for it.
# 3. Extract dist/index.umd.js and replace the current copy.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SITE_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
JS_DIR="$SITE_DIR/assets/js"
TARGET="$JS_DIR/typeit.umd.js"
VERSION_FILE="$JS_DIR/typeit.version"
REGISTRY_URL="https://registry.npmjs.org/typeit/latest"

for cmd in curl jq openssl tar; do
  if ! command -v "$cmd" &> /dev/null; then
    echo "Error: required command '$cmd' not found"
    exit 1
  fi
done

CURRENT="$(cat "$VERSION_FILE" 2> /dev/null || echo "none")"

# 1. Check for a newer version
META="$(curl -fsSL "$REGISTRY_URL")"
LATEST="$(jq -r '.version' <<< "$META")"
TARBALL_URL="$(jq -r '.dist.tarball' <<< "$META")"
EXPECTED="$(jq -r '.dist.integrity' <<< "$META")"

echo "TypeIt installed: $CURRENT, latest on npm: $LATEST"

if [ "$CURRENT" = "$LATEST" ] && [ -f "$TARGET" ]; then
  echo "[OK] - TypeIt is up to date"
  exit 0
fi

if [[ "$EXPECTED" != sha512-* ]]; then
  echo "Error: registry did not publish a SHA-512 integrity value ($EXPECTED)"
  exit 1
fi

TEMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TEMP_DIR"' EXIT

# 2. Download the tarball and verify its checksum
curl -fsSL "$TARBALL_URL" -o "$TEMP_DIR/typeit.tgz"
ACTUAL="sha512-$(openssl dgst -sha512 -binary "$TEMP_DIR/typeit.tgz" | openssl base64 -A)"

if [ "$ACTUAL" != "$EXPECTED" ]; then
  echo "Checksum does not match! Aborting..."
  echo "  expected: $EXPECTED"
  echo "  actual:   $ACTUAL"
  exit 1
fi
echo "[OK] - Checksum verified against the npm registry"

# 3. Extract the browser build and replace the current copy
tar -xzf "$TEMP_DIR/typeit.tgz" -C "$TEMP_DIR" package/dist/index.umd.js
mkdir -p "$JS_DIR"
mv "$TEMP_DIR/package/dist/index.umd.js" "$TARGET"
printf '%s\n' "$LATEST" > "$VERSION_FILE"

echo "[OK] - TypeIt updated: $CURRENT -> $LATEST"
