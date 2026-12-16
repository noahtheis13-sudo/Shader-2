#!/usr/bin/env bash
# Vibe Texturepack 4K - Auto-Downloader (Multi-Host + Retry + SHA256 + Zip-Check + git-Fallback)
set -u
OUT="${1:-$HOME/.minecraft/resourcepacks}"
mkdir -p "$OUT"
HOSTS=(
  "https://raw.githubusercontent.com/noahtheis13-sudo/Shader-2/main/"
  "https://github.com/noahtheis13-sudo/Shader-2/raw/main/"
  "https://raw.githack.com/noahtheis13-sudo/Shader-2/main/"
  "https://cdn.jsdelivr.net/gh/noahtheis13-sudo/Shader-2@main/"
  "https://cdn.statically.io/gh/noahtheis13-sudo/Shader-2/main/"
)
FILES=(
  "Vibe4K-Teil1.zip:15125078:fc8a9a0f749305345bc914a1c0422d34226d80ee52ec35423db80203e1c1502e"
  "Vibe4K-Teil2.zip:15124853:aa8316fa567cf3eb9ac1bff827962d2d665024c840817e9d753ccf0658c1e675"
  "Vibe4K-Teil3.zip:15125223:87b75846f84bfabf4d13ea6a9ff801fb6020cd28ba1012826f3631942db8d95d"
  "Vibe4K-Teil4.zip:15124884:43a7a6201737a78753daed8c813d2e65f56522dba621a26613e325d430246f52"
  "Vibe4K-Teil5.zip:15125813:fb8d01a3d55617aa2293fa7c4eed13e1e19016887fbfdc7d5ea008ca349ee51b"
  "Vibe4K-Teil6.zip:15127238:52529f791316bfff81a9c1a09c79ff02621e25260cf665ebb1705c3bbfe1c50e"
  "Vibe4K-Teil7.zip:15127050:67143c317c9839850c5af5b9fb192eec2f5050cb4ccc108083c4e6dddd718802"
  "Vibe4K-Teil8.zip:15127456:a4b05f702ecdb4a15e16fdf605de8b87e71e23f2d10d0afdc0d68fe7a078b8ae"
  "Vibe4K-Teil9.zip:15127468:3a62382f93614660ac9366bb20aa4ed31727419ad3f908bef35053053c65efab"
  "Vibe4K-Teil10.zip:15127352:8b129e0dea820f1af6ab65c2829da9a2fdbe8958eccf6b0d01e499f6160ad9c5"
  "Vibe4K-Teil11.zip:15127688:97f21467de92f3ae65c5d259967a4a3481b91285ea84ceebdafbca142b82e99a"
  "Vibe4K-Teil12.zip:15128187:1d30392ae47aabdd8a912b4fd0ec612bda30c92a6b7472912ee8da4d55a8cc7f"
  "Vibe4K-Teil13.zip:15129170:0b0bfcb6dbc7380964186078a48ddecdf5fc82b306ed66b46864e7d72239e2f9"
  "Vibe4K-Teil14.zip:15132298:0472cd35b6f4898fc1a9b2836586377a7f703d6027fc3de82cbbf25fee49250e"
  "Vibe4K-Teil15.zip:15133400:eeefd704198e6cc81b08a630850e1f83359a0a0e778beb4ec8feef87e0b5c114"
  "Vibe4K-Teil16.zip:15134329:ffb855cf282bd3febbe603b60bd01473f3f37c7798dbbead521a4d318128d934"
  "Vibe4K-Teil17.zip:15134025:d7e050a166d562d03b5c837d4c5fd76d40e615074b1fec964e5de7a55246c126"
  "Vibe4K-Teil18.zip:15136820:3a3c386bc4dfcb713a5e6cc2c214a3c6e6fe38491bb9682df0bb065e358bc8cb"
  "Vibe4K-Teil19.zip:15136277:90a21b0998c25840474c9cadac9ad760d08b1e7ef5cc16d3eff04229c9d65ce0"
  "Vibe4K-Teil20.zip:15137581:89103c352ab5e812f5e879aa86912cb259264d2451356c4aacfda271a4145248"
  "Vibe4K-Teil21.zip:15138786:e4f4af8e14c99995d2aa8a63648e3e83b5caf015adcad7d9a0f5ae73aebe0eb3"
  "Vibe4K-Teil22.zip:15141419:3dbbe1a9eca165b2be17a8f403311bf049d87aec3e378379ccca5e98b29d7e9c"
  "Vibe4K-Teil23.zip:15143368:810db0e4010de777d466ec997d937b34c2bbae6cf4c1a39d27f521f3dfd78ba5"
  "Vibe4K-Teil24.zip:15146937:85bef90859344710484da4baf6229897e0d17f41e7768663b56be666cf6768e3"
  "Vibe4K-Teil25.zip:15157451:431727eba7437cce7948b2dc3a3b1a383a3f1f2e3721433f50c6dff8a2978812"
  "Vibe4K-Teil26.zip:15165015:c13b6d55b98bb5ee9e8baf0c4e8d43a26a175e50e96dc76a8bede4c5f8cbab93"
  "Vibe4K-Teil27.zip:15170649:ca51a76f39141fb16ffc07da0512b7908e6d99b72ce4c63df350eab9f246ff93"
  "Vibe4K-Teil28.zip:15174049:223f1191053b7fbf99ded3d411a7855dfda21e1dbd12007da73151174ec045f1"
  "Vibe4K-Teil29.zip:15178835:9d073271617b269555988ea2176bc86e72eaa4c4503ccaeae01b2c80851088fa"
  "Vibe4K-Teil30.zip:15185273:5ade0a3edb81cc990ca07dc0fef9d73b8f5d36abd4529fa6c1e9ce418759e214"
  "Vibe4K-Teil31.zip:15199695:e8a3b20a4844582a458ae0f77032ae865b508081552dbc2f3c1132b8ef14248c"
  "Vibe4K-Teil32.zip:15265244:8caf9a6c8b26b2547b6c13d2c65afd7828c25c50759dd39204aa748d5a7fc985"
  "Vibe4K-Teil33.zip:6591345:0baf0fc703aa783ff68bc0fa978acb190574e65f4d46db16908b16fdbc94d57e"
)
zip_ok() { python3 -c "import zipfile,sys; z=zipfile.ZipFile(sys.argv[1]); sys.exit(0 if 'pack.mcmeta' in z.namelist() else 1)" "$1" 2>/dev/null; }
ok=0; total=${#FILES[@]}; fail=""
for e in "${FILES[@]}"; do
  n="${e%%:*}"; rest="${e#*:}"; b="${rest%%:*}"; s="${rest#*:}"
  dest="$OUT/$n"; done=0
  for h in "${HOSTS[@]}"; do
    [ $done -eq 1 ] && break
    tries=0
    while [ $tries -lt 3 ] && [ $done -eq 0 ]; do
      tries=$((tries+1))
      curl -fL --retry 2 --connect-timeout 15 --max-time 300 -o "$dest" "$h$n" 2>/dev/null || echo "  $n <- $h : curl-Fehler"
      sz=$(stat -c%s "$dest" 2>/dev/null || stat -f%z "$dest" 2>/dev/null || echo 0)
      if [ "$sz" = "$b" ]; then
        x=$(sha256sum "$dest" 2>/dev/null | cut -d" " -f1 || shasum -a 256 "$dest" 2>/dev/null | cut -d" " -f1)
        if [ "$x" = "$s" ] && zip_ok "$dest"; then echo "OK  $n von $h (Versuch $tries)"; ok=$((ok+1)); done=1; fi
      else
        echo "  Pruefung falsch: $n von $h ($sz statt $b Bytes)"
      fi
      sleep 1
    done
  done
  [ $done -eq 0 ] && fail="$fail $n"
done
echo "FERTIG: $ok/$total Teile geprueft (Hash+Zip) in $OUT"
if [ -n "$fail" ]; then
  echo "FEHLGESCHLAGEN:$fail"
  echo "Fallback: diagnose.sh ausfuehren + Output melden, oder git:"
  if command -v git >/dev/null 2>&1; then
    git clone --depth 1 https://github.com/noahtheis13-sudo/Shader-2.git /tmp/Shader-2-clone && {
      dest="$OUT/VibeTexturepack4K"; mkdir -p "$dest"
      cp /tmp/Shader-2-clone/pack.mcmeta /tmp/Shader-2-clone/pack.png "$dest/"
      cp -r /tmp/Shader-2-clone/assets "$dest/"
      echo "Ordner-Paket fertig: $dest"
    }
  fi
fi
echo "Im Spiel: Optionen -> Ressourcenpakete -> ALLE 'Vibe Texturepack 4K - Teil x/33' aktivieren -> F3+T"
