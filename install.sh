#!/bin/bash
# Installs (or reinstalls) the latest Mairy into Applications.
#
#   curl -fsSL https://raw.githubusercontent.com/MaiStudioCO/mairy/main/install.sh | bash
#
# The diary lives in ~/Library/Application Support/Mairy and is never touched by this.
set -euo pipefail
REPO="${MAIRY_REPO:-MaiStudioCO/mairy}"
URL="https://github.com/$REPO/releases/latest/download/Mairy.zip"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "Downloading Mairy…"
curl -fL --progress-bar "$URL" -o "$TMP/Mairy.zip"
ditto -x -k "$TMP/Mairy.zip" "$TMP"

DEST="/Applications"
[[ -w "$DEST" ]] || { DEST="$HOME/Applications"; mkdir -p "$DEST"; }

if pgrep -xq Mairy; then
  echo "Closing Mairy…"
  osascript -e 'quit app "Mairy"' >/dev/null 2>&1 || true
  sleep 2
fi

rm -rf "$DEST/Mairy.app"
mv "$TMP/Mairy.app" "$DEST/Mairy.app"
xattr -dr com.apple.quarantine "$DEST/Mairy.app" 2>/dev/null || true

echo "Mairy is installed in $DEST. Opening it now."
echo "From now on Mairy updates itself (Büyükler › Ayarlar)."
open "$DEST/Mairy.app"
