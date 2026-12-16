# Vibe Texturepack 4K — alle Vibe4K-Teil*.zip zu EINEM Ordner-Paket entpacken.
# Das entstehende Verzeichnis (pack.mcmeta + assets/) IST ein einziges Resourcepack.
param(
  [string]$Src = "$env:APPDATA\.minecraft\resourcepacks",
  [string]$Dst = "$env:USERPROFILE\Downloads\texturpaket",
  [string]$CopyTo = ""   # z. B. "$env:APPDATA\norisk\NoRiskClientV3\data\profiles\Fabric 26.3\resourcepacks"
)
New-Item -ItemType Directory -Force -Path $Dst | Out-Null
$zips = Get-ChildItem "$Src\Vibe4K-Teil*.zip" -ErrorAction SilentlyContinue
if (-not $zips -or $zips.Count -eq 0) {
    # Fallback: Zips liegen schon im NoRisk-Profil?
    $alt = Get-ChildItem "$env:APPDATA\norisk\NoRiskClientV3\data\profiles\*\resourcepacks\Vibe4K-Teil*.zip" -ErrorAction SilentlyContinue
    if ($alt) { $zips = $alt } else { Write-Host "FEHLER: keine Vibe4K-Teil*.zip gefunden (weder in $Src noch im NoRisk-Profil). Erst download.ps1 laufen lassen!"; exit 1 }
}
Write-Host ("Entpacke {0} Teil-Zips nach {1} ..." -f $zips.Count, $Dst)
foreach ($z in $zips) {
    Expand-Archive -Path $z.FullName -DestinationPath $Dst -Force
}
$n = (Get-ChildItem "$Dst\assets" -Recurse -File -ErrorAction SilentlyContinue).Count
Write-Host "FERTIG: $Dst enthaelt $n Asset-Dateien + pack.mcmeta = EIN einziges Pack!"
if ($CopyTo -ne "") {
    New-Item -ItemType Directory -Force -Path $CopyTo | Out-Null
    $target = Join-Path $CopyTo "texturpaket"
    if (Test-Path $target) { Remove-Item $target -Recurse -Force }
    Copy-Item $Dst $target -Recurse -Force
    Write-Host "Kopiert als EIN Ordner-Paket nach: $target"
    Write-Host "Im Spiel: Optionen -> Ressourcenpakete -> 'Vibe Texturepack 4K' (EIN Eintrag, ganz oben) -> Fertig -> F3+T"
} else {
    Write-Host "Den Ordner '$Dst' jetzt nach resourcepacks/ verschieben (oder -CopyTo mitgeben) und im Spiel als EIN Pack aktivieren -> F3+T"
}
