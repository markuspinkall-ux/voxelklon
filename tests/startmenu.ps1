# Prueft die fertige Windows-Fassung: startet sie und legt sie den Eintrag im Startmenue an?
$ErrorActionPreference = 'Stop'
$ziel = Join-Path (Get-Location) ("M" + [char]0xFC + "ller's Spiele")   # Umlaut, Apostroph, Leerzeichen
Expand-Archive paket/hijacked-ship-windows.zip $ziel
$exe = Join-Path $ziel 'HijackedShip\HijackedShip.exe'
$lnk = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Hijacked Ship.lnk'
$alt = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Destroy All.lnk'
Set-Content $alt 'alt'   # Eintrag des Vorgaengers, muss verschwinden
function Starte($arg) {
  $p = Start-Process $exe -ArgumentList '--headless', '--', $arg -PassThru
  if (-not $p.WaitForExit(120000)) { $p.Kill(); throw "Spiel beendet sich nicht ($arg)" }
}
Starte '--startmenu'
if (Test-Path $alt) { throw 'Alter Eintrag Destroy All ist noch da' }
if (-not (Test-Path $lnk)) { throw 'Kein Eintrag im Startmenue' }
$s = (New-Object -ComObject WScript.Shell).CreateShortcut($lnk)
if ($s.TargetPath -ne $exe) { throw "Eintrag zeigt auf $($s.TargetPath) statt $exe" }
Write-Output "ok      Eintrag zeigt auf $($s.TargetPath)"
Add-Type -AssemblyName System.Drawing
if (-not [System.Drawing.Icon]::ExtractAssociatedIcon($exe)) { throw 'Kein Programmsymbol' }
Starte '--startmenu=aus'
if (Test-Path $lnk) { throw 'Eintrag wurde nicht entfernt' }
Write-Output 'ok      Abschalten entfernt den Eintrag'
