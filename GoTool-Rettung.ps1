<#
  GoTool-Rettung.ps1  -  Diagnose + Reparatur, wenn die Oculus Go nur noch laedt (drei Punkte)

  Start (PowerShell im Ordner von GoTool):
      powershell -ExecutionPolicy Bypass -File .\GoTool-Rettung.ps1

  1. Sammelt alles Wichtige in eine Textdatei (rettung-DATUM.txt). Dabei wird NICHTS veraendert.
  2. Fragt dann einzeln vor jeder Reparatur (J/N).
  Nur ASCII im Skript, damit Windows PowerShell 5 es ohne Kodierungsprobleme liest.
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
if (-not $adb) { Write-Host 'adb.exe nicht gefunden. Skript neben GoTool / platform-tools legen.' -ForegroundColor Red; exit 1 }

# Hinweis: in den Shell-Befehlen nur einfache Anfuehrungszeichen (PowerShell 5 reicht " an adb.exe kaputt weiter)
function A([string]$shellCmd) { return ((& $adb shell $shellCmd 2>&1) | Out-String).Trim() }
function YN([string]$q) { $a = (Read-Host ($q + ' [j/N]')).Trim().ToLower(); return ($a -eq 'j' -or $a -eq 'ja' -or $a -eq 'y') }

$dev = ((& $adb devices) | Out-String)
if ($dev -notmatch "`tdevice") { Write-Host 'Keine Brille im Zustand "device". Kabel/Autorisierung pruefen.' -ForegroundColor Red; Write-Host $dev; exit 1 }

# ------------------------------------------------ 1. Diagnose (veraendert nichts)
$file = Join-Path $Root ('rettung-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.txt')
$checks = [ordered]@{
    'Build'                       = 'getprop ro.build.display.id; getprop ro.build.type; getprop ro.boot.verifiedbootstate'
    'Nachinstallierte Apps'       = 'pm list packages -3'
    'DEAKTIVIERTE Apps'           = 'pm list packages -d'
    'Go Tube installiert?'        = 'pm path de.gobrowser.lite; dumpsys package de.gobrowser.lite | grep -E ''versionName|firstInstallTime|lastUpdateTime'''
    'Systemproxy (global)'        = 'echo http_proxy=$(settings get global http_proxy); echo host=$(settings get global global_http_proxy_host); echo port=$(settings get global global_http_proxy_port); echo pac=$(settings get global global_proxy_pac_url)'
    'WLAN-Proxy pro Netz'         = 'dumpsys wifi | grep -iE ''SSID|Proxy settings|PROXY|ProxyProperties'' | head -40'
    'Netz-Validierung'            = 'dumpsys connectivity | grep -iE ''validat|captive|NetworkAgentInfo'' | head -20'
    'Fokus (wer hat den Schirm)'  = 'dumpsys window windows | grep -E ''mCurrentFocus|mFocusedApp'''
    'Laufende Activities'         = 'dumpsys activity activities | grep -E ''Run #|mFocusedActivity|mResumedActivity'' | head -20'
    'Prozesse (Browser/Shell)'    = 'ps | grep -iE ''chromium|browser|vrshell|horizon|gobrowser|webview|vrdriver|systemux'''
    'adb ueber WLAN aktiv?'       = 'echo persist=$(getprop persist.adb.tcp.port) service=$(getprop service.adb.tcp.port)'
    'Login / Shell im Log'        = 'logcat -d | grep -iE ''OCPlatform|not logged|Credentials|_oc_userid|Gatekeeper|PlatformPlugin|NUX'' | tail -60'
    'Abstuerze / Haenger im Log'  = 'logcat -d | grep -E ''FATAL|ANR in|has died|Force finishing|am_crash'' | tail -40'
    'Proxy / Netz im Log'         = 'logcat -d | grep -iE ''proxy|8080|ECONNREFUSED|UnknownHost|SSLHandshake'' | tail -40'
}
Write-Host '--- Diagnose laeuft (veraendert nichts) ---' -ForegroundColor Cyan
$report = "GoTool-Rettung  $(Get-Date)`r`n"
foreach ($k in $checks.Keys) {
    Write-Host ('  ' + $k)
    $report += "`r`n===== $k =====`r`n" + (A $checks[$k]) + "`r`n"
}
[System.IO.File]::WriteAllText($file, $report)
Write-Host ('Bericht gespeichert: ' + $file) -ForegroundColor Green
Write-Host 'Diese Datei bitte schicken (enthaelt keine Passwoerter).' -ForegroundColor Green

# kurze Auswertung
$proxyGlobal = A 'settings get global http_proxy'
$wifiProxy   = A 'dumpsys wifi | grep -iE ''Proxy settings: (STATIC|PAC)|127.0.0.1'''
$hasGoTube   = (A 'pm path de.gobrowser.lite') -match 'package:'
Write-Host ''
if ($proxyGlobal -and $proxyGlobal -ne 'null' -and $proxyGlobal -ne ':0') { Write-Host ('  !  Systemproxy gesetzt: ' + $proxyGlobal + '  -> Oculus-Dienste kommen nicht ins Netz, wenn dort nichts laeuft') -ForegroundColor Yellow }
if ($wifiProxy) { Write-Host ('  !  Im WLAN ist ein Proxy eingetragen: ' + $wifiProxy) -ForegroundColor Yellow }
if ($hasGoTube) { Write-Host '  i  Go Tube ist installiert' }

# ------------------------------------------------ 2. Reparatur (jede Stufe einzeln bestaetigen)
Write-Host "`n--- Reparatur ---" -ForegroundColor Cyan
if ($hasGoTube -and (YN 'Go Tube stoppen und deinstallieren? (eindeutiger Test, spaeter wieder installierbar)')) {
    A 'am force-stop de.gobrowser.lite' | Out-Null
    Write-Host ((& $adb uninstall de.gobrowser.lite 2>&1) | Out-String).Trim()
}
if (YN 'Globalen Systemproxy loeschen? (harmlos, auch wenn keiner gesetzt ist)') {
    A 'settings delete global http_proxy; settings delete global global_http_proxy_host; settings delete global global_http_proxy_port; settings delete global global_http_proxy_exclusion_list; settings delete global global_proxy_pac_url' | Out-Null
    Write-Host '  OK' -ForegroundColor Green
}
if ($wifiProxy) {
    Write-Host '  Der WLAN-Proxy steckt in der WLAN-Einstellung selbst. Entfernen:' -ForegroundColor Yellow
    Write-Host '    Android-Einstellungen oeffnen (Befehl unten), WLAN -> Netz lange druecken -> Netzwerk aendern ->'
    Write-Host '    Erweitert -> Proxy: Keine.  Oder: Netz entfernen und neu verbinden.'
    if (YN 'Android-Einstellungen jetzt auf der Brille oeffnen? (Bedienung per scrcpy-Maus/Gamepad)') {
        A 'monkey -p com.android.settings -c android.intent.category.LAUNCHER 1' | Out-Null
    }
}
if (YN 'Wachhalten aus Menue K zuruecksetzen (Naeherungssensor wieder normal)?') {
    A 'am broadcast -a com.oculus.vrpowermanager.automation_disable' | Out-Null
    Write-Host '  OK' -ForegroundColor Green
}
if (YN 'Brille jetzt neu starten? Danach 2 Minuten NICHTS per adb machen (kein adb root, kein scrcpy, kein WLAN-ADB)') {
    & $adb reboot
    Write-Host '  Neustart ausgeloest.' -ForegroundColor Green
}
Write-Host "`nFertig. Bericht: $file"
Read-Host 'Enter zum Schliessen'
