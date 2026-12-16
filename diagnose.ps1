# Vibe Texturepack 4K - Host-Diagnose: testet alle 5 Mirror mit Teil1
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$hosts = @(
  "https://raw.githubusercontent.com/noahtheis13-sudo/Shader-2/main/",
  "https://github.com/noahtheis13-sudo/Shader-2/raw/main/",
  "https://raw.githack.com/noahtheis13-sudo/Shader-2/main/",
  "https://cdn.jsdelivr.net/gh/noahtheis13-sudo/Shader-2@main/",
  "https://cdn.statically.io/gh/noahtheis13-sudo/Shader-2/main/",
)
$test = "Vibe4K-Teil1.zip"; $expect = 15124636; $sha = "c38f93cf0480748523b7873dc6d6146ed94d543a60842b197e3c2bf59cbcbfd9"
foreach ($h in $hosts) {
  $dest = Join-Path $env:TEMP "diag.zip"
  try {
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    Invoke-WebRequest -Uri ($h+$test) -OutFile $dest -UseBasicParsing -TimeoutSec 90
    $sw.Stop()
    $len = (Get-Item $dest).Length
    $x = (Get-FileHash $dest -Algorithm SHA256).Hash.ToLower()
    Write-Host ("{0,-70} bytes={1} (soll {2})  sha_ok={3}  {4} ms" -f $h, $len, $expect, ($x -eq $sha), $sw.ElapsedMilliseconds)
  } catch {
    Write-Host ("{0,-70} FEHLER: {1}" -f $h, $_.Exception.Message)
  }
}
Write-Host "-> Hosts mit sha_ok=True funktionieren bei dir. Diese Output-Zeilen bitte melden!"
