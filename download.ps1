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
  @{ n="Vibe4K-Teil1.zip"; b=15123200; s="cb9b12c31b89ed2ec7e2c18bc3fc0b40e77aeed639a3c42e59680a067205c400" },
  @{ n="Vibe4K-Teil2.zip"; b=15123171; s="93e230fee0cd4828383800b59566c27a20965330f5b95870ac4355e23988af53" },
  @{ n="Vibe4K-Teil3.zip"; b=15123397; s="ef65922b68845990d4677fcd129beaa6327e70a0c65253b9b2a2792fd45e4103" },
  @{ n="Vibe4K-Teil4.zip"; b=15123066; s="500fd739a5f886238b004faebfba449b335da6cbde1233f320d4cfd9a22f997f" },
  @{ n="Vibe4K-Teil5.zip"; b=15128941; s="f1bda9764b6432325c0ea459b5f3f63a12bbda53f0a312a36451db70e5aca505" },
  @{ n="Vibe4K-Teil6.zip"; b=15131229; s="70e7a36c6c244167e271d58ec7986108a59ed34d7f4c307f54941636d3ec7cc6" },
  @{ n="Vibe4K-Teil7.zip"; b=15132786; s="5dd42870d444bb8423b65fda31a12848a7a52dfb391c940e599930700f1dc1a5" },
  @{ n="Vibe4K-Teil8.zip"; b=15135077; s="ceed186ca5cfac38b6ba23ab3ee8fcf3c9602d3b8d2f4bb54e1bf6bb5e787bff" },
  @{ n="Vibe4K-Teil9.zip"; b=15134962; s="ed4f356da4299184a7ff0c599c7dc5c7fb85fb446530d83ea1a6d75a3f415c09" },
  @{ n="Vibe4K-Teil10.zip"; b=15139530; s="e645382b03793cda8bcd4ae15a15448278cfa548e9a5106b6bdd03ff088bb493" },
  @{ n="Vibe4K-Teil11.zip"; b=15142609; s="567d9b8d1a61b3b2d8b97ddfdcb25ea87afa36fdc1058d674bb573bf48fd284c" },
  @{ n="Vibe4K-Teil12.zip"; b=15154730; s="bce9292260e22c2a8ffd24cbfe8ca0295918e67a24699b311e0102f8b4cd630a" },
  @{ n="Vibe4K-Teil13.zip"; b=15162889; s="ec8f4f60afb7fe0b2a4e9a1658c9aead226890c78607ae468a77e52dbf45133b" },
  @{ n="Vibe4K-Teil14.zip"; b=15168203; s="8894575158b2fb404ac3a7026adfc68afd3e2720e5bb87be81f66ca71b9a4d6e" },
  @{ n="Vibe4K-Teil15.zip"; b=15172128; s="4abcc48929396d718dcf61a419221595b88b21daf7445af16d531a87c63fb531" },
  @{ n="Vibe4K-Teil16.zip"; b=15176311; s="fd5135a60a61d3d5c8468f922b4014940dda5bfb9a8fd7af72933fc5e2ed6210" },
  @{ n="Vibe4K-Teil17.zip"; b=15182565; s="372b3dcc11831dc7b50db83fa25dc429fc508ff6c0e690063f6e3cae350c4037" },
  @{ n="Vibe4K-Teil18.zip"; b=15194513; s="c5e1e9a619f75ac2973161aefd59465b3d0a6253dbab61840bdbe2644803f252" },
  @{ n="Vibe4K-Teil19.zip"; b=15226656; s="5ea03722200c49912a960cfca185f578588f77cf388d8d029890f0f164a48481" },
  @{ n="Vibe4K-Teil20.zip"; b=15546294; s="449a81839487f2fd2b460cffa6573c49c5a6e8ad9bf59357cee75d3336eab9fe" },
  @{ n="Vibe4K-Teil21.zip"; b=431390; s="1e60f0402ab73ec7287db9f77ee470efeb91f27da6a92d8242f9f3ce4c1e05cc" }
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
Write-Host "Im Spiel: Optionen -> Ressourcenpakete -> ALLE 'Vibe Texturepack 4K - Teil x/21' aktivieren (linke Spalte, oben) -> Fertig -> F3+T"
