#!/usr/bin/env bash
# Vibe Texturepack 4K - Host-Diagnose
HOSTS=(
  "https://raw.githubusercontent.com/noahtheis13-sudo/Shader-2/main/"
  "https://github.com/noahtheis13-sudo/Shader-2/raw/main/"
  "https://raw.githack.com/noahtheis13-sudo/Shader-2/main/"
  "https://cdn.jsdelivr.net/gh/noahtheis13-sudo/Shader-2@main/"
  "https://cdn.statically.io/gh/noahtheis13-sudo/Shader-2/main/"
)
TEST="Vibe4K-Teil1.zip"; EXPECT=15125078; SHA="fc8a9a0f749305345bc914a1c0422d34226d80ee52ec35423db80203e1c1502e"
for h in "${HOSTS[@]}"; do
  out=$(curl -fL --connect-timeout 15 --max-time 120 -s -o /tmp/diag.zip -w "%{http_code} %{size_download} %{time_total}" "$h$TEST" 2>&1) || out="CURL-FEHLER: $out"
  if [ -f /tmp/diag.zip ]; then
    x=$(sha256sum /tmp/diag.zip 2>/dev/null | cut -d" " -f1 || shasum -a 256 /tmp/diag.zip 2>/dev/null | cut -d" " -f1)
    [ "$x" = "$SHA" ] && ok=JA || ok=NEIN
    echo "$h  -> $out  sha_ok=$ok"
  else
    echo "$h  -> $out"
  fi
  rm -f /tmp/diag.zip
done
echo "soll: bytes=$EXPECT sha_ok=JA -> diese Zeile bitte melden"
