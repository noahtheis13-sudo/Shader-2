# Vibe Texturepack 4K - kopiert alle heruntergeladenen Vibe4K-*.zip in den/die
# NoRiskClient-Profil-Ordner (resourcepacks). Danach im Spiel alle Teile aktivieren.
$src = "$env:APPDATA\.minecraft\resourcepacks"
$base = "$env:APPDATA\norisk\NoRiskClientV3\data\profiles"

# Ziel: das von dir genannte Profil "Fabric 26.3"; falls es (noch) nicht existiert,
# werden alle vorhandenen Profile bedient.
$targets = @()
$specific = Join-Path $base "Fabric 26.3\resourcepacks"
if (Test-Path (Join-Path $base "Fabric 26.3")) { $targets += $specific }
$profiles = Get-ChildItem $base -Directory -ErrorAction SilentlyContinue
foreach ($p in $profiles) {
    $rp = Join-Path $p.FullName "resourcepacks"
    if ($targets -notcontains $rp) { $targets += $rp }
}
if ($targets.Count -eq 0) { $targets += $specific }

foreach ($dst in $targets) {
    New-Item -ItemType Directory -Force -Path $dst | Out-Null
    Copy-Item "$src\Vibe4K-*.zip" -Destination $dst -Force
    $n = (Get-ChildItem "$dst\Vibe4K-Teil*.zip" -ErrorAction SilentlyContinue).Count
    Write-Host "Kopiert nach: $dst  ($n Teile)"
}
Write-Host "FERTIG. Im Spiel (NoRiskClient): Optionen -> Ressourcenpakete -> ALLE 'Vibe Texturepack 4K - Teil x/42' aktivieren (linke Spalte, oben) -> Fertig -> F3+T"
Write-Host "Tipp: Button 'Pakete-Ordner oeffnen' zeigt dir den richtigen Profil-Ordner."
