#!/usr/bin/env bash
# Vibe Texturepack 4K - Auto-Downloader (alle Teile, Retry + SHA256)
set -u
BASE="https://raw.githubusercontent.com/noahtheis13-sudo/Shader-2/main/"
OUT="${1:-$HOME/.minecraft/resourcepacks}"
mkdir -p "$OUT"
FILES=(
  "Vibe4K-Teil1.zip:25125055:ddae685350a3e13944d3ac9388ac0b4c49dfc50367a974bf604a564af4e551e1"
  "Vibe4K-Teil2.zip:25124826:db601f6d04d5806b4933c6f5782e313ced44f751dad4b0b8b8fa2c1770b29a0c"
  "Vibe4K-Teil3.zip:25125372:c6474251f6ec6a62d54462bd977fdd86876bea47ca7445769bd3c4fc803c21da"
  "Vibe4K-Teil4.zip:25125524:507b50546294b97b1b952f095661bc75e1912333871b6416b51575bb3dff0bba"
  "Vibe4K-Teil5.zip:25125794:7fc23c5734a1dc8312d524965cbca2982f5a0c159b7e5a8d38eb5b623d7520dd"
  "Vibe4K-Teil6.zip:25126255:f1e0287949751a7fbae55b51b66e2a07be8d5a0f2bfc103894be17bacabf82a6"
  "Vibe4K-Teil7.zip:25126878:92715acd406b7e7391505e9d2f425799e4d5f09174af642004cd02a50174e368"
  "Vibe4K-Teil8.zip:25127195:c9e78cf97430e30efbf8684dfdf1a096dff109c3754e305040bcb3f95a2d7ff2"
  "Vibe4K-Teil9.zip:25127253:884b6dcee5ab6037b215aab6ae569e8ff1419df044c9d8b9aaf6a4e35976cd60"
  "Vibe4K-Teil10.zip:25127687:ccbb8ec6c5e5445d135a7b8b37ff75efbe6e64cf97f5fb2ddbe5c69a185058e7"
  "Vibe4K-Teil11.zip:25128109:0a1fb75adf573947e6a9bfd171be002eebe02a2c441a2d891dc4da913cef3731"
  "Vibe4K-Teil12.zip:25128215:6cc86948d5908f1660d3e971977730dc96c584939b0ab8f76c7e3b3a6760b84a"
  "Vibe4K-Teil13.zip:25131461:857c05dd32363dda83152f5890b3296d46b3ef614141d3c9c9b5025bf536e698"
  "Vibe4K-Teil14.zip:25133593:7b3dfdd316f78d2738c54cbc159bf0b8e0a5ff1f469b707dd7d434ae01f27fcd"
  "Vibe4K-Teil15.zip:25135037:327458809d3297dbe97242ff68d64f506ec88cd8c4cb61e917c2142ba45f13b5"
  "Vibe4K-Teil16.zip:25135886:69924d9758b6207c814f3447041baf18e432ffe8d8e391f4e146a65f75226c62"
  "Vibe4K-Teil17.zip:25137161:d73cfe5530b2d8387786afbd46dba6fe378de8bfeb7a35a7ce7e73c4fbacaa84"
  "Vibe4K-Teil18.zip:25140224:b6a06f5b7bb0bd3b461a7502cb8aff1cb94481dbbfbdcb386099097747e06bc1"
  "Vibe4K-Teil19.zip:25149863:ec34018cd90c565808ce824820a2cbadd5b662c32f047cc7422ec2f973a58bfe"
  "Vibe4K-Teil20.zip:25172945:682fb5a9d91216d715ea3829b0d62011c0762aa1b94bdc5a1b75ecc9c7b9a565"
  "Vibe4K-Teil21.zip:25191704:9a86276e4f79df48183d810f5ddee23e14fffc776815ed0985c309c4bdf0b77a"
  "Vibe4K-Teil22.zip:25204982:781425366eafed18f0721687d63168db3c439c00afbbdb0ec56d6f77c6db3a3d"
  "Vibe4K-Teil23.zip:25219342:f38b0ef1950d47159991fc8b5d9d4c76a3d011acc5bf75ae5904e1eef8c4923a"
  "Vibe4K-Teil24.zip:25259426:01c2497e8012bf95821ae6262b7dfc84e5bd327786d7802cc814e9d743d2bb2d"
  "Vibe4K-Teil25.zip:17117106:5aa3cfd12296c2f999f05945da1805af4291b1a222b2ed4796cdcad086207c46"
)
ok=0; total=${#FILES[@]}
for e in "${FILES[@]}"; do
  n="${e%%:*}"; rest="${e#*:}"; b="${rest%%:*}"; s="${rest#*:}"
  dest="$OUT/$n"; tries=0
  while [ $tries -lt 6 ]; do
    tries=$((tries+1))
    curl -fL --retry 3 --connect-timeout 15 -o "$dest" "$BASE$n" || true
    sz=$(stat -c%s "$dest" 2>/dev/null || stat -f%z "$dest" 2>/dev/null || echo 0)
    if [ "$sz" = "$b" ]; then
      h=$(sha256sum "$dest" 2>/dev/null | cut -d" " -f1 || shasum -a 256 "$dest" | cut -d" " -f1)
      if [ "$h" = "$s" ]; then echo "OK  $n (Versuch $tries)"; ok=$((ok+1)); break; fi
      echo "Hash falsch: $n Versuch $tries"
    else
      echo "Groesse falsch: $n $sz statt $b (Versuch $tries)"
    fi
    sleep 2
  done
done
echo "FERTIG: $ok/$total Teile geprueft in $OUT"
echo "Im Spiel: Optionen -> Ressourcenpakete -> ALLE 'Vibe Texturepack 4K - Teil x/25' aktivieren -> F3+T"
