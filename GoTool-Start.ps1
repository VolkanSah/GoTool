<#
  GoTool-Start.ps1  -  Apps auf der freigeschalteten Oculus Go direkt starten (ohne Oculus-Home)

  Start:  GoTool-Start.bat   (oder: powershell -ExecutionPolicy Bypass -File .\GoTool-Start.ps1)

  Warum: Ohne Anmeldung haengt die Oculus-Oberflaeche (vrshell) in Einrichtung + Login-Schleife.
  "monkey" (Menue S in GoTool) startet nachinstallierte Apps auf der freigeschalteten Go NICHT.
  Es braucht adb root + "am stack start 0" mit dem genauen Activity-Namen. Das macht dieses Skript.
  Es aendert nichts am System. Nur ASCII, damit Windows PowerShell 5 es sauber liest.
#>
$ErrorActionPreference = 'Continue'
$Root = $PSScriptRoot
if (-not $Root) { $Root = (Get-Location).Path }

# ------------------------------------------------ adb finden (wie GoTool)
$adb = $null
$cfg = Join-Path $Root 'GoTool.config.json'
if (Test-Path $cfg) { try { $j = Get-Content $cfg -Raw | ConvertFrom-Json; if ($j.adb -and (Test-Path $j.adb)) { $adb = $j.adb } } catch { } }
foreach ($c in @((Join-Path $Root 'adb.exe'), (Join-Path $Root 'platform-tools\adb.exe'), (Join-Path (Split-Path $Root -Parent) 'platform-tools\adb.exe'))) {
    if (-not $adb -and (Test-Path $c)) { $adb = $c }
}
if (-not $adb) { $g = Get-Command adb.exe -ErrorAction SilentlyContinue; if ($g) { $adb = $g.Source } }
if (-not $adb) { Write-Host 'adb.exe nicht gefunden.' -ForegroundColor Red; Read-Host 'Enter'; exit 1 }

# Hinweis: in Shell-Befehlen nur einfache Anfuehrungszeichen (PowerShell 5 gibt doppelte kaputt an adb.exe weiter)
# 2>&1 + ToString: Fehlertexte von adb als normalen Text zeigen (sonst roter PowerShell-Fehlerblock)
function A([string]$shellCmd) { return ((& $adb shell $shellCmd 2>&1) | ForEach-Object { $_.ToString() } | Out-String).Trim() }

function Ensure-Root {
    $id = A 'id'
    if ($id -match 'uid=0') { return $true }
    Write-Host 'adb root ...' -ForegroundColor Cyan
    $r = ((& $adb root 2>&1) | ForEach-Object { $_.ToString() } | Out-String).Trim()
    Write-Host ('  ' + $r) -ForegroundColor DarkGray
    if ($r -match 'cannot run as root|not allowed') { Write-Host '  X  Kein Root moeglich (Firmware nicht freigeschaltet?)' -ForegroundColor Red; return $false }
    & $adb wait-for-device | Out-Null
    Start-Sleep -Seconds 3
    return ((A 'id') -match 'uid=0')
}

function Find-Activity([string]$pkg) {
    # Activity mit action MAIN aus der Resolver-Tabelle lesen (klappt auch bei VR-Apps ohne LAUNCHER-Kategorie)
    $o = A ('pm dump ' + $pkg + ' | grep -A2 ''android.intent.action.MAIN:''')
    $m = [regex]::Match($o, ([regex]::Escape($pkg) + '/[\w.$]+'))
    if ($m.Success) { return $m.Value }
    $o = A ('cmd package resolve-activity -a android.intent.action.MAIN ' + $pkg)
    $n = [regex]::Match($o, 'name=([\w.$]+)')
    if ($n.Success) { return ($pkg + '/' + $n.Groups[1].Value) }
    return $null
}

function Start-Direct([string]$pkg) {
    if (-not (Ensure-Root)) { return }
    $act = Find-Activity $pkg
    if (-not $act) { Write-Host ('  X  Keine Start-Activity fuer ' + $pkg + ' gefunden.') -ForegroundColor Red; return }
    Write-Host ('Starte ' + $act + ' auf dem Brillen-Bildschirm (Display 0) ...') -ForegroundColor Cyan
    $o = A ('am stack start 0 -n ' + $act)
    if ($o -match 'Error|Exception|not found') {
        Write-Host ('  stack start: ' + $o) -ForegroundColor DarkGray
        $o = A ('am start -n ' + $act)
    }
    Write-Host ('  ' + $o) -ForegroundColor DarkGray
    Start-Sleep -Seconds 3
    Write-Host ('  Fokus jetzt: ' + (A 'dumpsys window windows | grep mCurrentFocus')) -ForegroundColor Green
}

# ------------------------------------------------ Menue
while ($true) {
    Clear-Host
    Write-Host '==============================================' -ForegroundColor Cyan
    Write-Host '  GoTool-Start  -  Apps direkt starten (Root)' -ForegroundColor Cyan
    Write-Host '==============================================' -ForegroundColor Cyan
    $dev = ((& $adb devices) | Out-String)
    if ($dev -notmatch "`tdevice") { Write-Host 'Keine Brille verbunden.' -ForegroundColor Red; Read-Host 'Enter = nochmal'; continue }
    $apps = @(((A 'pm list packages -3') -split "`r?`n") | Where-Object { $_ -match '^package:' } | ForEach-Object { ($_ -replace '^package:', '').Trim() } | Sort-Object)
    for ($i = 0; $i -lt $apps.Count; $i++) { Write-Host ('  ' + ($i + 1) + ') ' + $apps[$i]) }
    Write-Host ''
    Write-Host '  N) Ersteinrichtung (NUX) ueberspringen   (braucht Root - macht das Skript automatisch)'
    Write-Host '  W) WLAN / Bluetooth einrichten           (oeffnet Android-Einstellungen in der Brille)'
    Write-Host '  F) Wer hat gerade den Bildschirm?'
    Write-Host '  Q) Beenden'
    Write-Host ''
    Write-Host 'Tipp: scrcpy erst NACH dem Start oeffnen, und nur mit: scrcpy --no-audio --mouse=disabled' -ForegroundColor DarkGray
    $s = (Read-Host 'Auswahl').Trim().ToUpper()
    if ($s -eq 'Q') { break }
    if ($s -eq 'N') {
        # Der Einrichtungs-Dienst nimmt den Befehl nur von root an (Rechte SEND_INTENTS)
        if (-not (Ensure-Root)) { Read-Host 'Enter'; continue }
        Write-Host (A 'am startservice -a firsttimenux.ota.SKIP_NUX -n com.oculus.companion.server/com.oculus.firsttimenux.ota.OtaIntentService')
        Read-Host 'Enter'; continue
    }
    if ($s -eq 'W') {
        Write-Host (A 'monkey -p com.android.settings -c android.intent.category.LAUNCHER 1')
        Read-Host 'Enter'; continue
    }
    if ($s -eq 'F') { Write-Host (A 'dumpsys window windows | grep -E ''mCurrentFocus|mFocusedApp'''); Read-Host 'Enter'; continue }
    $n = 0
    if ([int]::TryParse($s, [ref]$n) -and $n -ge 1 -and $n -le $apps.Count) { Start-Direct $apps[$n - 1]; Read-Host 'Enter' }
}
