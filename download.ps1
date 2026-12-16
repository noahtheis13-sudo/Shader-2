# Vibe Texturepack 4K - Auto-Downloader (Multi-Host + Retry + SHA256 + Zip-Check + git-Fallback)
param([string]$OutDir = "$env:APPDATA\.minecraft\resourcepacks")
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName System.IO.Compression.FileSystem
function Test-PackZip([string]$p) {
  try {
    $z = [System.IO.Compression.ZipFile]::OpenRead($p)
    $ok = $false
    foreach ($e in $z.Entries) { if ($e.FullName -eq "pack.mcmeta") { $ok = $true; break } }
    $z.Dispose()
    return $ok
  } catch { return $false }
}
$hosts = @(
  "https://raw.githubusercontent.com/noahtheis13-sudo/Shader-2/main/",
  "https://github.com/noahtheis13-sudo/Shader-2/raw/main/",
  "https://raw.githack.com/noahtheis13-sudo/Shader-2/main/",
  "https://cdn.jsdelivr.net/gh/noahtheis13-sudo/Shader-2@main/",
  "https://cdn.statically.io/gh/noahtheis13-sudo/Shader-2/main/"
)
$files = @(
  @{ n="Vibe4K-Teil1.zip"; b=15124636; s="c38f93cf0480748523b7873dc6d6146ed94d543a60842b197e3c2bf59cbcbfd9" },
  @{ n="Vibe4K-Teil2.zip"; b=15124644; s="ac009165b89fd6a7f04de18713c033ed71d25fc68a06253ae189b13e4ca14e65" },
  @{ n="Vibe4K-Teil3.zip"; b=15124423; s="014d5807b9739ce86ff1c0a9b75ac4d3adefd02679d1421e184dd1d25ebdea29" },
  @{ n="Vibe4K-Teil4.zip"; b=15124583; s="7dc5eabee032d6efaa811b1097da64b405153b9e4e98f5baba0d9cc45363ac65" },
  @{ n="Vibe4K-Teil5.zip"; b=15124430; s="62353bb71258bbc23b07f2d725489e3968ccca831d285d8fd92eebb7bc8487db" },
  @{ n="Vibe4K-Teil6.zip"; b=15124602; s="9a9940cd00cb91cb89cdde0b9e7408314b23602b0e7c23f35fa8d6d15d3b0c4f" },
  @{ n="Vibe4K-Teil7.zip"; b=15124670; s="0dff29faea536d4da70daa611c5c06662596a8364cbc96d4cd9b4a2e979ef71a" },
  @{ n="Vibe4K-Teil8.zip"; b=15125176; s="467e42528f8cd26775afe2c42cdae76ee31d7980da220ef325b7df2860813c91" },
  @{ n="Vibe4K-Teil9.zip"; b=15124974; s="d348e7a90c5e1574c55d36e63693b1c28926302f1e4c150770ad5c133266eaae" },
  @{ n="Vibe4K-Teil10.zip"; b=15125206; s="74aba46f136baf0978d9177aa54427f685a258b40d17b3f36f8f66aaac5d3d9c" },
  @{ n="Vibe4K-Teil11.zip"; b=15125416; s="8ced810c313decff7fb66777fc3f751423201f8bedfc5c221129ac0b652da77b" },
  @{ n="Vibe4K-Teil12.zip"; b=15125552; s="7fa34d72106f22743422bdb2ea5c0e3901c80702a99753ffafebe0b1e848f75e" },
  @{ n="Vibe4K-Teil13.zip"; b=15125554; s="852511c5b1ec45dafbddbd25edf7841495ed81dc218e1c7ac5a3174345ca6f52" },
  @{ n="Vibe4K-Teil14.zip"; b=15125645; s="881871122a2e3080b766c71cf09d11fe085ffc231e99a9c575ade39e112c6420" },
  @{ n="Vibe4K-Teil15.zip"; b=15125824; s="b96ca43a64469d10c67f564704c3bf7f0903719de764228187dbcc03238f6bb6" },
  @{ n="Vibe4K-Teil16.zip"; b=15125779; s="79ee8ffa5112b5ab906aeea440f1ed9b95b67a4be4db0185a5bacef8fb8ccd13" },
  @{ n="Vibe4K-Teil17.zip"; b=15125935; s="b025a1fb14de9a7134e695660bc7e3019ed8097502bd2aa93632de3475483a2b" },
  @{ n="Vibe4K-Teil18.zip"; b=15126073; s="29442fcaf014eb55f76f642b5717ca4d4a066a3c23c1b821642fdeee08957dfd" },
  @{ n="Vibe4K-Teil19.zip"; b=15126224; s="3c2905ecd2f905b255f1285c2f7e61ce57c491776e828b4c1cc041a1c8ff971b" },
  @{ n="Vibe4K-Teil20.zip"; b=15126513; s="fab34986fdd275b1648d3ab434398b23e7850dfcc2370241c18d079f93c1944e" },
  @{ n="Vibe4K-Teil21.zip"; b=15127521; s="a018b2905395e8194179a9b50f2af171f2d91484635f7bcbd050caf263e404b1" },
  @{ n="Vibe4K-Teil22.zip"; b=15128732; s="567f786f4f0fab623117e40ee181c7b26b916f6c1a7b8e9322008916aa05cbc1" },
  @{ n="Vibe4K-Teil23.zip"; b=15129904; s="4e07dcc20433ccc0faf2c4f102ef531c4cea0684e9770561ee52bd21dcec0fec" },
  @{ n="Vibe4K-Teil24.zip"; b=15129559; s="6db1bdec3977967295ac0380eb6efc6a35bd7559bacd1d5671bbc1027bd34756" },
  @{ n="Vibe4K-Teil25.zip"; b=15130476; s="a915016b0c6a0147d4cee9076834bacb483a9f3275694beb17e9cbdd939dc6b2" },
  @{ n="Vibe4K-Teil26.zip"; b=15130782; s="003e300dbc19b1832ca7d7375ebf934ae8669cb4bea07317566f07f4e29be5a3" },
  @{ n="Vibe4K-Teil27.zip"; b=15131549; s="da96de74d50d3cec5c6035c119eb934af8c3d4a3df5e096b4966edf2305e1223" },
  @{ n="Vibe4K-Teil28.zip"; b=15131718; s="33af1708368044ed7634361d5664406871d8f31cdf0a506430dba392adc78e9e" },
  @{ n="Vibe4K-Teil29.zip"; b=15132118; s="40524cd25aae1242228ca1041db16a00c3fc3e4c49a42a70d8d68cc18ece5c89" },
  @{ n="Vibe4K-Teil30.zip"; b=15134414; s="8b5c09a44e35c0da4cb38bb3b335e620e7463865c05a72d12614dd538aa6b848" },
  @{ n="Vibe4K-Teil31.zip"; b=15137372; s="f6584e83960987efda20f430bbb7ba255fca3915d19cedd9cfb3619d5f214669" },
  @{ n="Vibe4K-Teil32.zip"; b=15142655; s="0a995c7da5a323f980314bf8ccc85e2b6aec92c5b67a0d5de86e760fcda56e57" },
  @{ n="Vibe4K-Teil33.zip"; b=15153755; s="61b87457ee744a59986e30fe02e97a0593a1634679c3abd629f98ca4b5f60a53" },
  @{ n="Vibe4K-Teil34.zip"; b=15161336; s="88b8a8391822a580d24f03e2e4268ab2aa5e166c69ff90b84eeeb5fceee8d84a" },
  @{ n="Vibe4K-Teil35.zip"; b=15165637; s="56f2fdbeca1e2c17f3b91189103e74404ef2a9cdc0c369b36d32539b631fd806" },
  @{ n="Vibe4K-Teil36.zip"; b=15171045; s="9482603a90ba1edd00acc230389fb2a3b0da7c561a5c3440eb6dacfc38450c16" },
  @{ n="Vibe4K-Teil37.zip"; b=15175193; s="a78fa6507427046bc99fd7f36504cb0a64bbc38d911b0a5b016f0f1562a7c22c" },
  @{ n="Vibe4K-Teil38.zip"; b=15180979; s="6161235ef91697dc4123165ccb84fdf9bcfad928ada4ed2f4bca4c7045f2ed76" },
  @{ n="Vibe4K-Teil39.zip"; b=15189327; s="889f7ca18f922674e2e021bdcc7abae9e1bf025b30dde511957d660c76217b4f" },
  @{ n="Vibe4K-Teil40.zip"; b=15213456; s="580b29bdc13a3af85166f0930080d02f2edbd3c1e192092ad5b3680bf09a9cf2" },
  @{ n="Vibe4K-Teil41.zip"; b=15403733; s="195093078fcc7ee8b45513fe37788e151d7b9094cf77b6aab17cf6406e143571" },
  @{ n="Vibe4K-Teil42.zip"; b=1833974; s="29fe137877604c2944daad218398f585d36bc377bc88f386aa42889d5f1ebf4f" }
)
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$ok=0; $fail=@()
foreach ($f in $files) {
  $dest = Join-Path $OutDir $f.n; $done=$false
  foreach ($h in $hosts) {
    if ($done) { break }
    $tries=0
    while ($tries -lt 3 -and -not $done) {
      $tries++
      try { Invoke-WebRequest -Uri ($h+$f.n) -OutFile $dest -UseBasicParsing -TimeoutSec 180 } catch { Write-Host "  $($f.n) <- $h : $($_.Exception.Message)" }
      if ((Test-Path $dest) -and (Get-Item $dest).Length -eq $f.b) {
        $x=(Get-FileHash $dest -Algorithm SHA256).Hash.ToLower()
        if ($x -eq $f.s -and (Test-PackZip $dest)) { $ok++; Write-Host "OK  $($f.n) von $h (Versuch $tries)"; $done=$true }
        else { Write-Host "  Pruefung falsch (hash/zip): $($f.n) von $h" }
      } else { if (Test-Path $dest) { Write-Host "  Groesse falsch: $($f.n) von $h : $((Get-Item $dest).Length) statt $($f.b)" } }
      if (-not $done) { Start-Sleep -Seconds 1 }
    }
  }
  if (-not $done) { $fail += $f.n }
}
Write-Host "FERTIG: $ok / $($files.Count) Teile geprueft (Hash+Zip) in $OutDir"
if ($fail.Count -gt 0) {
  Write-Host "FEHLGESCHLAGEN: $($fail -join ", ")"
  Write-Host "Fallback-Optionen: 1) diagnose.ps1 ausfuehren + Output schicken  2) OHNE git: auf github.com/noahtheis13-sudo/Shader-2 -> Code -> Download ZIP -> entpacken -> Shader-2-main nach resourcepacks  3) manuell ueber DOWNLOAD.txt (Hosts: githack / github.com/raw / jsdelivr / statically)"
  if (-not (Get-Command git -ErrorAction SilentlyContinue)) { Write-Host "git nicht installiert -> nimm stattdessen: github.com/noahtheis13-sudo/Shader-2 -> Code -> Download ZIP -> entpacken -> Shader-2-main nach resourcepacks" }
  if (Get-Command git -ErrorAction SilentlyContinue) {
    Write-Host "git-Fallback: clone das ganze Repo als EIN Ordner-Paket ..."
    $clone = Join-Path $env:TEMP "Shader-2-clone"
    if (-not (Test-Path (Join-Path $clone "pack.mcmeta"))) { git clone --depth 1 https://github.com/noahtheis13-sudo/Shader-2.git $clone }
    $dest2 = Join-Path $OutDir "VibeTexturepack4K"
    New-Item -ItemType Directory -Force -Path $dest2 | Out-Null
    Copy-Item (Join-Path $clone "pack.mcmeta") -Destination $dest2 -Force
    Copy-Item (Join-Path $clone "pack.png") -Destination $dest2 -Force
    Copy-Item (Join-Path $clone "assets") -Destination $dest2 -Recurse -Force
    Write-Host "Ordner-Paket fertig: $dest2  (im Spiel als 'Vibe Texturepack 4K' aktivieren)"
  }
}
Write-Host "Im Spiel: Optionen -> Ressourcenpakete -> ALLE 'Vibe Texturepack 4K - Teil x/42' aktivieren (linke Spalte, oben) -> Fertig -> F3+T"
