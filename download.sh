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
  "Vibe4K-Teil1.zip:15124636:c38f93cf0480748523b7873dc6d6146ed94d543a60842b197e3c2bf59cbcbfd9"
  "Vibe4K-Teil2.zip:15124644:ac009165b89fd6a7f04de18713c033ed71d25fc68a06253ae189b13e4ca14e65"
  "Vibe4K-Teil3.zip:15124423:014d5807b9739ce86ff1c0a9b75ac4d3adefd02679d1421e184dd1d25ebdea29"
  "Vibe4K-Teil4.zip:15124583:7dc5eabee032d6efaa811b1097da64b405153b9e4e98f5baba0d9cc45363ac65"
  "Vibe4K-Teil5.zip:15124430:62353bb71258bbc23b07f2d725489e3968ccca831d285d8fd92eebb7bc8487db"
  "Vibe4K-Teil6.zip:15124602:9a9940cd00cb91cb89cdde0b9e7408314b23602b0e7c23f35fa8d6d15d3b0c4f"
  "Vibe4K-Teil7.zip:15124670:0dff29faea536d4da70daa611c5c06662596a8364cbc96d4cd9b4a2e979ef71a"
  "Vibe4K-Teil8.zip:15125176:467e42528f8cd26775afe2c42cdae76ee31d7980da220ef325b7df2860813c91"
  "Vibe4K-Teil9.zip:15124974:d348e7a90c5e1574c55d36e63693b1c28926302f1e4c150770ad5c133266eaae"
  "Vibe4K-Teil10.zip:15125206:74aba46f136baf0978d9177aa54427f685a258b40d17b3f36f8f66aaac5d3d9c"
  "Vibe4K-Teil11.zip:15125416:8ced810c313decff7fb66777fc3f751423201f8bedfc5c221129ac0b652da77b"
  "Vibe4K-Teil12.zip:15125552:7fa34d72106f22743422bdb2ea5c0e3901c80702a99753ffafebe0b1e848f75e"
  "Vibe4K-Teil13.zip:15125554:852511c5b1ec45dafbddbd25edf7841495ed81dc218e1c7ac5a3174345ca6f52"
  "Vibe4K-Teil14.zip:15125645:881871122a2e3080b766c71cf09d11fe085ffc231e99a9c575ade39e112c6420"
  "Vibe4K-Teil15.zip:15125824:b96ca43a64469d10c67f564704c3bf7f0903719de764228187dbcc03238f6bb6"
  "Vibe4K-Teil16.zip:15125779:79ee8ffa5112b5ab906aeea440f1ed9b95b67a4be4db0185a5bacef8fb8ccd13"
  "Vibe4K-Teil17.zip:15125935:b025a1fb14de9a7134e695660bc7e3019ed8097502bd2aa93632de3475483a2b"
  "Vibe4K-Teil18.zip:15126073:29442fcaf014eb55f76f642b5717ca4d4a066a3c23c1b821642fdeee08957dfd"
  "Vibe4K-Teil19.zip:15126224:3c2905ecd2f905b255f1285c2f7e61ce57c491776e828b4c1cc041a1c8ff971b"
  "Vibe4K-Teil20.zip:15126513:fab34986fdd275b1648d3ab434398b23e7850dfcc2370241c18d079f93c1944e"
  "Vibe4K-Teil21.zip:15127521:a018b2905395e8194179a9b50f2af171f2d91484635f7bcbd050caf263e404b1"
  "Vibe4K-Teil22.zip:15128732:567f786f4f0fab623117e40ee181c7b26b916f6c1a7b8e9322008916aa05cbc1"
  "Vibe4K-Teil23.zip:15129904:4e07dcc20433ccc0faf2c4f102ef531c4cea0684e9770561ee52bd21dcec0fec"
  "Vibe4K-Teil24.zip:15129559:6db1bdec3977967295ac0380eb6efc6a35bd7559bacd1d5671bbc1027bd34756"
  "Vibe4K-Teil25.zip:15130476:a915016b0c6a0147d4cee9076834bacb483a9f3275694beb17e9cbdd939dc6b2"
  "Vibe4K-Teil26.zip:15130782:003e300dbc19b1832ca7d7375ebf934ae8669cb4bea07317566f07f4e29be5a3"
  "Vibe4K-Teil27.zip:15131549:da96de74d50d3cec5c6035c119eb934af8c3d4a3df5e096b4966edf2305e1223"
  "Vibe4K-Teil28.zip:15131718:33af1708368044ed7634361d5664406871d8f31cdf0a506430dba392adc78e9e"
  "Vibe4K-Teil29.zip:15132118:40524cd25aae1242228ca1041db16a00c3fc3e4c49a42a70d8d68cc18ece5c89"
  "Vibe4K-Teil30.zip:15134414:8b5c09a44e35c0da4cb38bb3b335e620e7463865c05a72d12614dd538aa6b848"
  "Vibe4K-Teil31.zip:15137372:f6584e83960987efda20f430bbb7ba255fca3915d19cedd9cfb3619d5f214669"
  "Vibe4K-Teil32.zip:15142655:0a995c7da5a323f980314bf8ccc85e2b6aec92c5b67a0d5de86e760fcda56e57"
  "Vibe4K-Teil33.zip:15153755:61b87457ee744a59986e30fe02e97a0593a1634679c3abd629f98ca4b5f60a53"
  "Vibe4K-Teil34.zip:15161336:88b8a8391822a580d24f03e2e4268ab2aa5e166c69ff90b84eeeb5fceee8d84a"
  "Vibe4K-Teil35.zip:15165637:56f2fdbeca1e2c17f3b91189103e74404ef2a9cdc0c369b36d32539b631fd806"
  "Vibe4K-Teil36.zip:15171045:9482603a90ba1edd00acc230389fb2a3b0da7c561a5c3440eb6dacfc38450c16"
  "Vibe4K-Teil37.zip:15175193:a78fa6507427046bc99fd7f36504cb0a64bbc38d911b0a5b016f0f1562a7c22c"
  "Vibe4K-Teil38.zip:15180979:6161235ef91697dc4123165ccb84fdf9bcfad928ada4ed2f4bca4c7045f2ed76"
  "Vibe4K-Teil39.zip:15189327:889f7ca18f922674e2e021bdcc7abae9e1bf025b30dde511957d660c76217b4f"
  "Vibe4K-Teil40.zip:15213456:580b29bdc13a3af85166f0930080d02f2edbd3c1e192092ad5b3680bf09a9cf2"
  "Vibe4K-Teil41.zip:15403733:195093078fcc7ee8b45513fe37788e151d7b9094cf77b6aab17cf6406e143571"
  "Vibe4K-Teil42.zip:1833974:29fe137877604c2944daad218398f585d36bc377bc88f386aa42889d5f1ebf4f"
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
echo "Im Spiel: Optionen -> Ressourcenpakete -> ALLE 'Vibe Texturepack 4K - Teil x/42' aktivieren -> F3+T"
