@echo off
setlocal
cd /d "%~dp0"
echo ============================================
echo  Vibe Texturepack 4K - Installer (Windows)
echo ============================================
echo.
echo Laedt download.ps1 (githack, Fallback github.com/raw) und startet den Downloader...
if exist download.ps1 del download.ps1
powershell -ExecutionPolicy Bypass -Command "try { Invoke-WebRequest -Uri 'https://raw.githack.com/noahtheis13-sudo/Shader-2/main/download.ps1' -OutFile 'download.ps1' -UseBasicParsing } catch { Invoke-WebRequest -Uri 'https://github.com/noahtheis13-sudo/Shader-2/raw/main/download.ps1' -OutFile 'download.ps1' -UseBasicParsing }"
if not exist download.ps1 (
  echo.
  echo FEHLER: download.ps1 konnte nicht geladen werden.
  echo Manuell oeffnen und als download.ps1 speichern:
  echo   https://raw.githack.com/noahtheis13-sudo/Shader-2/main/download.ps1
  echo Dann diese bat-Datei nochmal starten.
  pause
  exit /b 1
)
echo.
echo Starte Downloader (laedt 42 Teile, prueft Hash+Zip, Ziel: %%appdata%%\.minecraft\resourcepacks) ...
echo.
powershell -ExecutionPolicy Bypass -File "%~dp0download.ps1"
echo.
echo ============================================
echo Fertig? Dann im Spiel: Optionen -^> Ressourcenpakete -^> ALLE
 echo "Vibe Texturepack 4K - Teil x/42" aktivieren -^> Fertig -^> F3+T
echo ============================================
pause
