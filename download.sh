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
  "Vibe4K-Teil1.zip:15123200:cb9b12c31b89ed2ec7e2c18bc3fc0b40e77aeed639a3c42e59680a067205c400"
  "Vibe4K-Teil2.zip:15123171:93e230fee0cd4828383800b59566c27a20965330f5b95870ac4355e23988af53"
  "Vibe4K-Teil3.zip:15123397:ef65922b68845990d4677fcd129beaa6327e70a0c65253b9b2a2792fd45e4103"
  "Vibe4K-Teil4.zip:15123066:500fd739a5f886238b004faebfba449b335da6cbde1233f320d4cfd9a22f997f"
  "Vibe4K-Teil5.zip:15128941:f1bda9764b6432325c0ea459b5f3f63a12bbda53f0a312a36451db70e5aca505"
  "Vibe4K-Teil6.zip:15131229:70e7a36c6c244167e271d58ec7986108a59ed34d7f4c307f54941636d3ec7cc6"
  "Vibe4K-Teil7.zip:15132786:5dd42870d444bb8423b65fda31a12848a7a52dfb391c940e599930700f1dc1a5"
  "Vibe4K-Teil8.zip:15135077:ceed186ca5cfac38b6ba23ab3ee8fcf3c9602d3b8d2f4bb54e1bf6bb5e787bff"
  "Vibe4K-Teil9.zip:15134962:ed4f356da4299184a7ff0c599c7dc5c7fb85fb446530d83ea1a6d75a3f415c09"
  "Vibe4K-Teil10.zip:15139530:e645382b03793cda8bcd4ae15a15448278cfa548e9a5106b6bdd03ff088bb493"
  "Vibe4K-Teil11.zip:15142609:567d9b8d1a61b3b2d8b97ddfdcb25ea87afa36fdc1058d674bb573bf48fd284c"
  "Vibe4K-Teil12.zip:15154730:bce9292260e22c2a8ffd24cbfe8ca0295918e67a24699b311e0102f8b4cd630a"
  "Vibe4K-Teil13.zip:15162889:ec8f4f60afb7fe0b2a4e9a1658c9aead226890c78607ae468a77e52dbf45133b"
  "Vibe4K-Teil14.zip:15168203:8894575158b2fb404ac3a7026adfc68afd3e2720e5bb87be81f66ca71b9a4d6e"
  "Vibe4K-Teil15.zip:15172128:4abcc48929396d718dcf61a419221595b88b21daf7445af16d531a87c63fb531"
  "Vibe4K-Teil16.zip:15176311:fd5135a60a61d3d5c8468f922b4014940dda5bfb9a8fd7af72933fc5e2ed6210"
  "Vibe4K-Teil17.zip:15182565:372b3dcc11831dc7b50db83fa25dc429fc508ff6c0e690063f6e3cae350c4037"
  "Vibe4K-Teil18.zip:15194513:c5e1e9a619f75ac2973161aefd59465b3d0a6253dbab61840bdbe2644803f252"
  "Vibe4K-Teil19.zip:15226656:5ea03722200c49912a960cfca185f578588f77cf388d8d029890f0f164a48481"
  "Vibe4K-Teil20.zip:15546294:449a81839487f2fd2b460cffa6573c49c5a6e8ad9bf59357cee75d3336eab9fe"
  "Vibe4K-Teil21.zip:431390:1e60f0402ab73ec7287db9f77ee470efeb91f27da6a92d8242f9f3ce4c1e05cc"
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
echo "Im Spiel: Optionen -> Ressourcenpakete -> ALLE 'Vibe Texturepack 4K - Teil x/21' aktivieren -> F3+T"
