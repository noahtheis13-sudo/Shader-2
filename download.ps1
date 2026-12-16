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
  @{ n="Vibe4K-Teil1.zip"; b=15125078; s="fc8a9a0f749305345bc914a1c0422d34226d80ee52ec35423db80203e1c1502e" },
  @{ n="Vibe4K-Teil2.zip"; b=15124853; s="aa8316fa567cf3eb9ac1bff827962d2d665024c840817e9d753ccf0658c1e675" },
  @{ n="Vibe4K-Teil3.zip"; b=15125223; s="87b75846f84bfabf4d13ea6a9ff801fb6020cd28ba1012826f3631942db8d95d" },
  @{ n="Vibe4K-Teil4.zip"; b=15124884; s="43a7a6201737a78753daed8c813d2e65f56522dba621a26613e325d430246f52" },
  @{ n="Vibe4K-Teil5.zip"; b=15125813; s="fb8d01a3d55617aa2293fa7c4eed13e1e19016887fbfdc7d5ea008ca349ee51b" },
  @{ n="Vibe4K-Teil6.zip"; b=15127238; s="52529f791316bfff81a9c1a09c79ff02621e25260cf665ebb1705c3bbfe1c50e" },
  @{ n="Vibe4K-Teil7.zip"; b=15127050; s="67143c317c9839850c5af5b9fb192eec2f5050cb4ccc108083c4e6dddd718802" },
  @{ n="Vibe4K-Teil8.zip"; b=15127456; s="a4b05f702ecdb4a15e16fdf605de8b87e71e23f2d10d0afdc0d68fe7a078b8ae" },
  @{ n="Vibe4K-Teil9.zip"; b=15127468; s="3a62382f93614660ac9366bb20aa4ed31727419ad3f908bef35053053c65efab" },
  @{ n="Vibe4K-Teil10.zip"; b=15127352; s="8b129e0dea820f1af6ab65c2829da9a2fdbe8958eccf6b0d01e499f6160ad9c5" },
  @{ n="Vibe4K-Teil11.zip"; b=15127688; s="97f21467de92f3ae65c5d259967a4a3481b91285ea84ceebdafbca142b82e99a" },
  @{ n="Vibe4K-Teil12.zip"; b=15128187; s="1d30392ae47aabdd8a912b4fd0ec612bda30c92a6b7472912ee8da4d55a8cc7f" },
  @{ n="Vibe4K-Teil13.zip"; b=15129170; s="0b0bfcb6dbc7380964186078a48ddecdf5fc82b306ed66b46864e7d72239e2f9" },
  @{ n="Vibe4K-Teil14.zip"; b=15132298; s="0472cd35b6f4898fc1a9b2836586377a7f703d6027fc3de82cbbf25fee49250e" },
  @{ n="Vibe4K-Teil15.zip"; b=15133400; s="eeefd704198e6cc81b08a630850e1f83359a0a0e778beb4ec8feef87e0b5c114" },
  @{ n="Vibe4K-Teil16.zip"; b=15134329; s="ffb855cf282bd3febbe603b60bd01473f3f37c7798dbbead521a4d318128d934" },
  @{ n="Vibe4K-Teil17.zip"; b=15134025; s="d7e050a166d562d03b5c837d4c5fd76d40e615074b1fec964e5de7a55246c126" },
  @{ n="Vibe4K-Teil18.zip"; b=15136820; s="3a3c386bc4dfcb713a5e6cc2c214a3c6e6fe38491bb9682df0bb065e358bc8cb" },
  @{ n="Vibe4K-Teil19.zip"; b=15136277; s="90a21b0998c25840474c9cadac9ad760d08b1e7ef5cc16d3eff04229c9d65ce0" },
  @{ n="Vibe4K-Teil20.zip"; b=15137581; s="89103c352ab5e812f5e879aa86912cb259264d2451356c4aacfda271a4145248" },
  @{ n="Vibe4K-Teil21.zip"; b=15138786; s="e4f4af8e14c99995d2aa8a63648e3e83b5caf015adcad7d9a0f5ae73aebe0eb3" },
  @{ n="Vibe4K-Teil22.zip"; b=15141419; s="3dbbe1a9eca165b2be17a8f403311bf049d87aec3e378379ccca5e98b29d7e9c" },
  @{ n="Vibe4K-Teil23.zip"; b=15143368; s="810db0e4010de777d466ec997d937b34c2bbae6cf4c1a39d27f521f3dfd78ba5" },
  @{ n="Vibe4K-Teil24.zip"; b=15146937; s="85bef90859344710484da4baf6229897e0d17f41e7768663b56be666cf6768e3" },
  @{ n="Vibe4K-Teil25.zip"; b=15157451; s="431727eba7437cce7948b2dc3a3b1a383a3f1f2e3721433f50c6dff8a2978812" },
  @{ n="Vibe4K-Teil26.zip"; b=15165015; s="c13b6d55b98bb5ee9e8baf0c4e8d43a26a175e50e96dc76a8bede4c5f8cbab93" },
  @{ n="Vibe4K-Teil27.zip"; b=15170649; s="ca51a76f39141fb16ffc07da0512b7908e6d99b72ce4c63df350eab9f246ff93" },
  @{ n="Vibe4K-Teil28.zip"; b=15174049; s="223f1191053b7fbf99ded3d411a7855dfda21e1dbd12007da73151174ec045f1" },
  @{ n="Vibe4K-Teil29.zip"; b=15178835; s="9d073271617b269555988ea2176bc86e72eaa4c4503ccaeae01b2c80851088fa" },
  @{ n="Vibe4K-Teil30.zip"; b=15185273; s="5ade0a3edb81cc990ca07dc0fef9d73b8f5d36abd4529fa6c1e9ce418759e214" },
  @{ n="Vibe4K-Teil31.zip"; b=15199695; s="e8a3b20a4844582a458ae0f77032ae865b508081552dbc2f3c1132b8ef14248c" },
  @{ n="Vibe4K-Teil32.zip"; b=15265244; s="8caf9a6c8b26b2547b6c13d2c65afd7828c25c50759dd39204aa748d5a7fc985" },
  @{ n="Vibe4K-Teil33.zip"; b=6591345; s="0baf0fc703aa783ff68bc0fa978acb190574e65f4d46db16908b16fdbc94d57e" }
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
Write-Host "Im Spiel: Optionen -> Ressourcenpakete -> ALLE 'Vibe Texturepack 4K - Teil x/33' aktivieren (linke Spalte, oben) -> Fertig -> F3+T"
