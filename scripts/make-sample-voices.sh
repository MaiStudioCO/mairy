#!/usr/bin/env bash
# Makes the fictional sample voices in Samples/ with macOS's Turkish voice (Yelda).
# Used only for screenshots and tests; never real recordings.
set -euo pipefail
cd "$(dirname "$0")/.."
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
i=1
while IFS= read -r line; do
  say -v Yelda -o "$TMP/v.aiff" "$line"
  afconvert -f m4af -d aac -c 1 "$TMP/v.aiff" "Samples/voice-$i.m4a"
  i=$((i + 1))
done <<'TEXT'
Bugün babamla parka gittik. Çok yaprak vardı, ben sarı olanları topladım.
Sonra bir kedi gördük ama kedi bizden kaçtı.
Balonum vardı, kırmızı. Rüzgâr geldi ve balon gökyüzüne gitti.
Anneannemle kurabiye yaptık, yıldız olanlar benimdi.
Denizde taş topladık, bir tanesi kalp gibiydi.
Okulda saklambaç oynadık ama ben bulundum.
TEXT
echo "✓ Samples/voice-1…6.m4a"
