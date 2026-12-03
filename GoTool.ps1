<#
  GoTool - Alles-in-einem fuer die Oculus Go
  Nutzt deine vorhandenen platform-tools (adb.exe). Kein Installer, keine Abhaengigkeiten.

  Start:  GoTool.bat            (Menue)
          APK auf GoTool.bat ziehen   (installieren + starten)
#>
param([string]$Apk = '')

$ErrorActionPreference = 'Continue'
$script:Root = $PSScriptRoot
if (-not $script:Root) { $script:Root = (Get-Location).Path }
$script:ConfigFile = Join-Path $script:Root 'GoTool.config.json'
$script:AdbPath = $null
$script:Serial = $null
$script:DevList = @()

# ------------------------------------------------------------------ Hilfsfunktionen (Ausgabe)
function Say([string]$t, [string]$color = 'Gray') { Write-Host $t -ForegroundColor $color }
function Ok([string]$t)   { Write-Host ('  OK  ' + $t) -ForegroundColor Green }
function Warn([string]$t) { Write-Host ('  !   ' + $t) -ForegroundColor Yellow }
function Bad([string]$t)  { Write-Host ('  X   ' + $t) -ForegroundColor Red }
function Wait-Key { [void](Read-Host "`nWeiter mit Enter") }
function Clean-Path([string]$p) {
    if ($null -eq $p) { return '' }
    return $p.Trim().Trim('"').Trim("'")
}

function Confirm-YN([string]$q, [bool]$defaultYes = $true) {
    $suffix = ' [j/N]'
    if ($defaultYes) { $suffix = ' [J/n]' }
    $a = (Read-Host ($q + $suffix)).Trim().ToLower()
    if ($a -eq '') { return $defaultYes }
    return ($a -eq 'j' -or $a -eq 'y' -or $a -eq 'ja' -or $a -eq 'yes')
}

# ------------------------------------------------------------------ Konfiguration
function Load-Config {
    $c = @{
        adb      = ''
        package  = 'de.gobrowser.lite'
        apkDir   = (Join-Path $script:Root 'apks')
        project  = ''
        sdk      = ''
        javaHome = ''
    }
    if (Test-Path $script:ConfigFile) {
        try {
            $j = Get-Content $script:ConfigFile -Raw | ConvertFrom-Json
            foreach ($k in @($c.Keys)) {
                if (($j.PSObject.Properties.Name -contains $k) -and $j.$k) { $c[$k] = [string]$j.$k }
            }
        } catch { }
    }
    return $c
}
function Save-Config {
    try { ($script:Cfg | ConvertTo-Json) | Set-Content -Path $script:ConfigFile -Encoding UTF8 } catch { Warn 'Konfiguration konnte nicht gespeichert werden.' }
}
$script:Cfg = Load-Config

# ------------------------------------------------------------------ Programme starten (stdout/stderr einsammeln)
function Quote-Arg([string]$a) {
    if ($a -ne '' -and $a -notmatch '[\s"]') { return $a }
    $a = $a -replace '"', '\"'
    return '"' + $a + '"'
}

function Invoke-Native([string]$exe, [string[]]$arguments, [int]$timeoutSec = 60) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $exe
    $quoted = @()
    foreach ($a in $arguments) { $quoted += (Quote-Arg $a) }
    $psi.Arguments = ($quoted -join ' ')
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.StandardOutputEncoding = [System.Text.Encoding]::UTF8
    $psi.StandardErrorEncoding = [System.Text.Encoding]::UTF8
    $p = New-Object System.Diagnostics.Process
    $p.StartInfo = $psi
    try { [void]$p.Start() } catch { return @{ code = -1; out = ''; err = $_.Exception.Message } }
    $outTask = $p.StandardOutput.ReadToEndAsync()
    $errTask = $p.StandardError.ReadToEndAsync()
    if (-not $p.WaitForExit($timeoutSec * 1000)) {
        try { $p.Kill() } catch { }
        return @{ code = -1; out = ''; err = 'Zeitueberschreitung' }
    }
    $p.WaitForExit()
    return @{ code = $p.ExitCode; out = $outTask.Result; err = $errTask.Result }
}

function Adb([string[]]$a, [int]$timeout = 60) {
    $full = @()
    if ($script:Serial) { $full += @('-s', $script:Serial) }
    $full += $a
    return (Invoke-Native $script:AdbPath $full $timeout)
}
function Sh([string]$cmd) {
    $r = Adb @('shell', $cmd)
    return (($r.out + $r.err).Trim())
}
function SerialArg {
    if ($script:Serial) { return ('-s ' + $script:Serial + ' ') }
    return ''
}

# ------------------------------------------------------------------ adb finden
function Find-Adb {
    $cands = @()
    if ($script:Cfg.adb) { $cands += $script:Cfg.adb }
    $cands += (Join-Path $script:Root 'adb.exe')
    $cands += (Join-Path $script:Root 'platform-tools\adb.exe')
    $cands += (Join-Path (Split-Path $script:Root -Parent) 'platform-tools\adb.exe')
    $cands += (Join-Path $script:Root 'engine\adb.exe')
    foreach ($c in $cands) {
        if ($c -and (Test-Path $c)) { return (Resolve-Path $c).Path }
    }
    $cmd = Get-Command adb.exe -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    return $null
}

function Ensure-Adb {
    $script:AdbPath = Find-Adb
    while (-not $script:AdbPath) {
        Clear-Host
        Bad 'adb.exe nicht gefunden.'
        Say 'Ziehe deinen platform-tools-Ordner (oder adb.exe) in dieses Fenster und druecke Enter.'
        Say '(Leer lassen + Enter = beenden)'
        $p = Clean-Path (Read-Host 'Pfad')
        if ($p -eq '') { exit 1 }
        if (Test-Path $p -PathType Container) { $p = Join-Path $p 'adb.exe' }
        if (Test-Path $p) {
            $script:Cfg.adb = (Resolve-Path $p).Path
            Save-Config
            $script:AdbPath = $script:Cfg.adb
        } else {
            Bad ('Nicht gefunden: ' + $p)
            Start-Sleep -Seconds 1
        }
    }
}

# ------------------------------------------------------------------ Geraete
function Get-Devices {
    $r = Invoke-Native $script:AdbPath @('devices', '-l') 30
    $list = @()
    foreach ($line in ($r.out -split "`r?`n")) {
        if ($line -match '^(\S+)\s+(device|unauthorized|offline|recovery|sideload|no permissions\S*)\s*(.*)$') {
            $list += [pscustomobject]@{ Serial = $Matches[1]; State = $Matches[2]; Info = $Matches[3] }
        }
    }
    return $list
}

function Update-Device {
    $devs = @(Get-Devices)
    $script:DevList = $devs
    $ready = @($devs | Where-Object { $_.State -eq 'device' })
    if ($script:Serial) {
        foreach ($d in $ready) { if ($d.Serial -eq $script:Serial) { return } }
    }
    $script:Serial = $null
    if ($ready.Count -eq 1) { $script:Serial = $ready[0].Serial }
}

function Need-Device {
    Update-Device
    if ($script:Serial) { return $true }
    $ready = @($script:DevList | Where-Object { $_.State -eq 'device' })
    if ($ready.Count -gt 1) {
        Say 'Mehrere Geraete verbunden:' 'Yellow'
        for ($i = 0; $i -lt $ready.Count; $i++) { Say ('  ' + ($i + 1) + ') ' + $ready[$i].Serial + '  ' + $ready[$i].Info) }
        $n = 0
        if ([int]::TryParse((Read-Host 'Nummer'), [ref]$n) -and $n -ge 1 -and $n -le $ready.Count) {
            $script:Serial = $ready[$n - 1].Serial
            return $true
        }
        return $false
    }
    if ($script:DevList.Count -eq 0) {
        Bad 'Keine Brille gefunden.'
        Say '  - USB-Kabel stecken, Brille aufsetzen/anschalten'
        Say '  - Entwicklermodus in der Oculus-App am Handy aktivieren'
        Say '  - oder per WLAN verbinden (Menuepunkt W)'
    } else {
        foreach ($d in $script:DevList) {
            if ($d.State -eq 'unauthorized') {
                Bad ($d.Serial + ': nicht autorisiert')
                Say '  -> Brille aufsetzen und "USB-Debugging zulassen" bestaetigen (Haken: immer zulassen).'
            } elseif ($d.State -eq 'offline') {
                Bad ($d.Serial + ': offline')
                Say '  -> Kabel neu stecken oder Menuepunkt Z (ADB neu starten).'
            } else {
                Bad ($d.Serial + ': Status ' + $d.State)
            }
        }
    }
    return $false
}

function Get-DeviceSummary {
    if (-not $script:Serial) { return $null }
    $o = Sh 'getprop ro.product.model; getprop ro.build.version.release; dumpsys battery | grep level'
    $lines = @($o -split "`r?`n" | Where-Object { $_.Trim() -ne '' })
    if ($lines.Count -lt 2) { return $script:Serial }
    $bat = '?'
    if ($o -match 'level:\s*(\d+)') { $bat = $Matches[1] }
    return ($lines[0].Trim() + '  |  Android ' + $lines[1].Trim() + '  |  Akku ' + $bat + '%  |  ' + $script:Serial)
}

# ------------------------------------------------------------------ Apps
function Get-ThirdParty {
    $o = Sh 'pm list packages -3'
    $res = @()
    foreach ($l in ($o -split "`r?`n")) {
        if ($l -match '^package:(\S+)') { $res += $Matches[1] }
    }
    return ($res | Sort-Object)
}
function Pkg-Installed([string]$pkg) {
    if (-not $pkg) { return $false }
    return ((Sh ('pm path ' + $pkg)) -match 'package:')
}
function Start-App([string]$pkg) {
    $o = Sh ('monkey -p ' + $pkg + ' -c android.intent.category.LAUNCHER 1')
    if ($o -match 'No activities found|monkey aborted|Error') { Bad ('Konnte ' + $pkg + ' nicht starten.'); Say $o 'DarkGray'; return $false }
    Ok ($pkg + ' gestartet')
    return $true
}
function Stop-App([string]$pkg) { [void](Sh ('am force-stop ' + $pkg)); Ok ($pkg + ' beendet') }

# ------------------------------------------------------------------ APK finden / installieren
function Get-ProjectDir {
    $c = @($script:Cfg.project, (Join-Path $script:Root 'go-browser-apk'), (Join-Path (Split-Path $script:Root -Parent) 'go-browser-apk'))
    foreach ($d in $c) {
        if ($d -and (Test-Path (Join-Path $d 'settings.gradle'))) { return (Resolve-Path $d).Path }
    }
    return $null
}

function Find-Apks {
    $dirs = @($script:Cfg.apkDir)
    $proj = Get-ProjectDir
    if ($proj) { $dirs += (Join-Path $proj 'app\build\outputs\apk\debug') }
    $dirs += $script:Root
    $seen = @{}
    $all = @()
    foreach ($d in $dirs) {
        if ($d -and (Test-Path $d)) {
            foreach ($f in (Get-ChildItem -Path $d -Filter '*.apk' -File -ErrorAction SilentlyContinue)) {
                if (-not $seen.ContainsKey($f.FullName)) { $seen[$f.FullName] = $true; $all += $f }
            }
        }
    }
    return @($all | Sort-Object LastWriteTime -Descending | Select-Object -First 8)
}

function Pick-Apk {
    $apks = @(Find-Apks)
    if ($apks.Count -eq 0) {
        Warn ('Keine APK gefunden (gesucht in: ' + $script:Cfg.apkDir + ').')
        $p = Clean-Path (Read-Host 'APK-Datei hier reinziehen oder Pfad eingeben')
        if ($p -ne '' -and (Test-Path $p)) { return $p }
        return $null
    }
    Say 'Gefundene APKs (neueste zuerst):' 'Cyan'
    for ($i = 0; $i -lt $apks.Count; $i++) {
        Say ('  ' + ($i + 1) + ') ' + $apks[$i].Name + '   ' + $apks[$i].LastWriteTime.ToString('dd.MM. HH:mm') + '   ' + [math]::Round($apks[$i].Length / 1MB, 1) + ' MB   ' + $apks[$i].DirectoryName) 'Gray'
    }
    $s = (Read-Host 'Nummer [1] oder Pfad einer anderen APK').Trim()
    if ($s -eq '') { return $apks[0].FullName }
    $n = 0
    if ([int]::TryParse($s, [ref]$n) -and $n -ge 1 -and $n -le $apks.Count) { return $apks[$n - 1].FullName }
    $p = Clean-Path $s
    if (Test-Path $p) { return $p }
    Bad 'Ungueltige Auswahl.'
    return $null
}

function Install-Apk([string]$path) {
    Say ('Installiere ' + (Split-Path $path -Leaf) + ' ...') 'Cyan'
    $r = Adb @('install', '-r', '-d', $path) 600
    $txt = (($r.out + "`n" + $r.err).Trim())
    if ($txt -match 'Success') { Ok 'Installiert'; return $true }
    Say $txt 'DarkGray'
    if ($txt -match 'UPDATE_INCOMPATIBLE|signatures do not match') {
        $pkgName = $script:Cfg.package
        if ($txt -match 'Package\s+([A-Za-z0-9_.]+)\s+signatures') { $pkgName = $Matches[1] }
        Warn 'Die installierte Version wurde mit einem anderen Schluessel signiert.'
        if (Confirm-YN ('"' + $pkgName + '" deinstallieren (App-Daten gehen verloren) und neu installieren?') $false) {
            [void](Adb @('uninstall', $pkgName))
            $r = Adb @('install', '-d', $path) 600
            $txt = (($r.out + "`n" + $r.err).Trim())
            if ($txt -match 'Success') { Ok 'Neu installiert'; return $true }
            Say $txt 'DarkGray'
        }
    } elseif ($txt -match 'INSUFFICIENT_STORAGE') {
        Bad 'Zu wenig Speicher auf der Brille. Apps loeschen (Menue A) und nochmal versuchen.'
    } elseif ($txt -match 'OLDER_SDK') {
        Bad 'Die APK verlangt ein neueres Android als auf der Go (7.1 / API 25).'
    } elseif ($txt -match 'NO_MATCHING_ABIS') {
        Bad 'Die APK enthaelt keine passende CPU-Variante (Go braucht arm64-v8a oder armeabi-v7a).'
    }
    Bad 'Installation fehlgeschlagen.'
    return $false
}

function Do-Deploy([string]$apkPath) {
    if (-not (Need-Device)) { return }
    if (-not $apkPath) { $apkPath = Pick-Apk }
    if (-not $apkPath) { return }
    if (-not (Test-Path $apkPath)) { Bad ('Datei nicht gefunden: ' + $apkPath); return }
    $before = @(Get-ThirdParty)
    if (-not (Install-Apk $apkPath)) { return }
    $after = @(Get-ThirdParty)
    $new = @($after | Where-Object { $before -notcontains $_ })
    if ($new.Count -eq 1 -and $new[0] -ne $script:Cfg.package) {
        if (Confirm-YN ('Neue App erkannt: ' + $new[0] + ' - als Ziel-App merken?')) {
            $script:Cfg.package = $new[0]
            Save-Config
        }
    }
    $pkg = $script:Cfg.package
    if (-not (Pkg-Installed $pkg)) {
        Warn ('Ziel-App "' + $pkg + '" ist nicht installiert - Ziel-App in Menue T oder A setzen.')
        return
    }
    [void](Adb @('logcat', '-c'))
    [void](Start-App $pkg)
    Say 'Live-Log: Menuepunkt L.' 'DarkGray'
}

# ------------------------------------------------------------------ Logcat
function Open-LogWindow([string]$pkg, [string]$mode) {
    $adbq = '"' + $script:AdbPath + '" ' + (SerialArg)
    $cmd = ''
    if ($mode -eq 'app') {
        $appPid = (Sh ('pidof ' + $pkg)).Trim()
        if ($appPid -match '^(\d+)') {
            $appPid = $Matches[1]
            $cmd = $adbq + 'logcat -v time | findstr /r /c:"([ ]*' + $appPid + '):"'
        } else {
            Warn 'App laeuft gerade nicht - zeige stattdessen Fehler + Proxy-Tags.'
            $mode = 'tags'
        }
    }
    if ($mode -eq 'tags') { $cmd = $adbq + 'logcat -v time System.out:I System.err:W chromium:I AndroidRuntime:E *:S' }
    if ($mode -eq 'errors') { $cmd = $adbq + 'logcat -v time *:E' }
    if ($mode -eq 'all') { $cmd = $adbq + 'logcat -v time' }
    if ($cmd -eq '') { return }
    Start-Process -FilePath 'cmd.exe' -ArgumentList ('/s /k "' + $cmd + '"')
    Ok 'Log-Fenster geoeffnet (zum Beenden einfach schliessen).'
}

function Menu-Log {
    if (-not (Need-Device)) { return }
    Say '  1) Nur die Ziel-App (Standard)'
    Say '  2) Proxy-Meldungen + Chromium + Abstuerze'
    Say '  3) Nur Fehler (alles)'
    Say '  4) Alles'
    Say '  5) Log jetzt in Datei speichern (logs\)'
    $s = (Read-Host 'Auswahl [1]').Trim()
    switch ($s) {
        '2' { Open-LogWindow $script:Cfg.package 'tags' }
        '3' { Open-LogWindow $script:Cfg.package 'errors' }
        '4' { Open-LogWindow $script:Cfg.package 'all' }
        '5' {
            $dir = Join-Path $script:Root 'logs'
            if (-not (Test-Path $dir)) { [void](New-Item -ItemType Directory -Path $dir) }
            $file = Join-Path $dir ('logcat-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.txt')
            $r = Adb @('logcat', '-d', '-v', 'time') 120
            [System.IO.File]::WriteAllText($file, $r.out)
            Ok ('Gespeichert: ' + $file)
            Start-Process notepad.exe -ArgumentList ('"' + $file + '"')
        }
        default { Open-LogWindow $script:Cfg.package 'app' }
    }
}

# ------------------------------------------------------------------ Bauen (Gradle)
function Get-JavaHome {
    $cands = @($script:Cfg.javaHome, $env:JAVA_HOME,
               'C:\Program Files\Android\Android Studio\jbr',
               'C:\Program Files\Android\Android Studio\jre')
    foreach ($c in $cands) {
        if ($c -and (Test-Path (Join-Path $c 'bin\java.exe'))) { return $c }
    }
    return $null
}

function Get-JavaMajor([string]$javaHome) {
    $exe = 'java'
    if ($javaHome) { $exe = Join-Path $javaHome 'bin\java.exe' }
    $r = Invoke-Native $exe @('-version') 20
    $t = $r.out + $r.err
    if ($t -match 'version "1\.(\d+)') { return [int]$Matches[1] }
    if ($t -match 'version "(\d+)') { return [int]$Matches[1] }
    return 0
}

function Do-Build {
    $proj = Get-ProjectDir
    if (-not $proj) {
        Bad 'Projektordner "go-browser-apk" nicht gefunden.'
        Say 'Entpacke das Projekt neben GoTool oder trage den Pfad in Menue T ein.'
        return $false
    }
    $sdk = $script:Cfg.sdk
    if (-not $sdk) {
        foreach ($c in @($env:ANDROID_SDK_ROOT, $env:ANDROID_HOME, (Join-Path $env:LOCALAPPDATA 'Android\Sdk'))) {
            if ($c -and (Test-Path (Join-Path $c 'platforms'))) { $sdk = $c; break }
        }
    }
    if (-not $sdk) {
        Warn 'Android-SDK nicht gefunden (kommt mit Android Studio, meist unter %LOCALAPPDATA%\Android\Sdk).'
        $sdk = Clean-Path (Read-Host 'SDK-Ordner (leer = abbrechen)')
        if ($sdk -eq '' -or -not (Test-Path $sdk)) { return $false }
        $script:Cfg.sdk = $sdk
        Save-Config
    }
    $jh = Get-JavaHome
    $major = Get-JavaMajor $jh
    if ($major -eq 0) {
        Bad 'Kein Java gefunden. Installiere JDK 17 (oder Android Studio) oder trage JAVA_HOME in Menue T ein.'
        return $false
    }
    if ($major -lt 11 -or $major -gt 18) {
        Warn ('Java ' + $major + ' gefunden. Gradle 7.5.1 (dieses Projekt) braucht JDK 11 bis 17.')
        Say 'Trage in Menue T ein JDK 17 als Java-Home ein, wenn der Build gleich scheitert.' 'DarkGray'
    }
    if ($jh) { $env:JAVA_HOME = $jh }
    [System.IO.File]::WriteAllText((Join-Path $proj 'local.properties'), ('sdk.dir=' + ($sdk -replace '\\', '\\') + "`n"))
    $gw = Join-Path $proj 'gradlew.bat'
    if (-not (Test-Path $gw)) { Bad 'gradlew.bat fehlt im Projekt.'; return $false }
    Say 'Baue Debug-APK (beim ersten Mal laedt Gradle einiges herunter, das dauert) ...' 'Cyan'
    Push-Location $proj
    try { & $gw assembleDebug } finally { Pop-Location }
    $apk = Join-Path $proj 'app\build\outputs\apk\debug\app-debug.apk'
    if (Test-Path $apk) { Ok ('Fertig: ' + $apk); return $true }
    Bad 'Build fehlgeschlagen (Meldungen oben).'
    return $false
}

function Do-BuildDeploy {
    if (Do-Build) {
        $proj = Get-ProjectDir
        Do-Deploy (Join-Path $proj 'app\build\outputs\apk\debug\app-debug.apk')
    }
}

# ------------------------------------------------------------------ App-Verwaltung
function Menu-Apps {
    if (-not (Need-Device)) { return }
    $list = @(Get-ThirdParty)
    if ($list.Count -eq 0) { Warn 'Keine nachinstallierten Apps.'; return }
    Say 'Installierte Apps (ohne System):' 'Cyan'
    for ($i = 0; $i -lt $list.Count; $i++) {
        $mark = ''
        if ($list[$i] -eq $script:Cfg.package) { $mark = '   <- Ziel-App' }
        Say ('  ' + ($i + 1) + ') ' + $list[$i] + $mark)
    }
    $n = 0
    if (-not [int]::TryParse((Read-Host 'Nummer (Enter = zurueck)'), [ref]$n)) { return }
    if ($n -lt 1 -or $n -gt $list.Count) { return }
    $pkg = $list[$n - 1]
    Say ('Aktion fuer ' + $pkg + ':') 'Cyan'
    Say '  S) starten   X) beenden   C) Daten loeschen   U) deinstallieren'
    Say '  P) APK auf den PC sichern   T) als Ziel-App merken'
    $a = (Read-Host 'Aktion').Trim().ToUpper()
    switch ($a) {
        'S' { [void](Start-App $pkg) }
        'X' { Stop-App $pkg }
        'C' { if (Confirm-YN ('App-Daten von ' + $pkg + ' wirklich loeschen?') $false) { Say (Sh ('pm clear ' + $pkg)) } }
        'U' {
            if (Confirm-YN ($pkg + ' wirklich deinstallieren?') $false) {
                $r = Adb @('uninstall', $pkg)
                Say ($r.out + $r.err).Trim()
            }
        }
        'P' {
            $dir = Join-Path $script:Root ('backups\' + $pkg)
            if (-not (Test-Path $dir)) { [void](New-Item -ItemType Directory -Path $dir -Force) }
            $paths = @((Sh ('pm path ' + $pkg)) -split "`r?`n" | Where-Object { $_ -match '^package:' } | ForEach-Object { $_ -replace '^package:', '' })
            foreach ($p in $paths) {
                $r = Adb @('pull', $p.Trim(), $dir) 600
                Say ($r.out + $r.err).Trim() 'DarkGray'
            }
            Ok ('Gesichert in ' + $dir)
        }
        'T' { $script:Cfg.package = $pkg; Save-Config; Ok ('Ziel-App: ' + $pkg) }
    }
}

# ------------------------------------------------------------------ Proxy vom PC aus testen
function Strip-Tags([string]$html) {
    $t = $html -replace '(?s)<style.*?</style>', ''
    $t = $t -replace '<[^>]+>', ' '
    $t = [System.Net.WebUtility]::HtmlDecode($t)
    return (($t -replace '[ \t]+', ' ' -replace '(\r?\n\s*)+', "`n").Trim())
}

function Get-Http([string]$url, [int]$timeout = 40) {
    try {
        $r = Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec $timeout
        return @{ ok = $true; code = [int]$r.StatusCode; body = [string]$r.Content }
    } catch {
        $code = 0
        try { $code = [int]$_.Exception.Response.StatusCode } catch { }
        return @{ ok = $false; code = $code; body = $_.Exception.Message }
    }
}

function Ensure-AppRunning([string]$pkg) {
    if ((Sh ('pidof ' + $pkg)).Trim() -match '^\d+') { return $true }
    Say ('Starte ' + $pkg + ' (der Proxy laeuft in der App) ...') 'Cyan'
    if (-not (Start-App $pkg)) { return $false }
    Start-Sleep -Seconds 4
    return $true
}

function Menu-Proxy {
    if (-not (Need-Device)) { return }
    $pkg = $script:Cfg.package
    if (-not (Pkg-Installed $pkg)) { Bad ($pkg + ' ist nicht installiert (zuerst Deploy, Menue D).'); return }
    if (-not (Ensure-AppRunning $pkg)) { return }
    $port = 18080
    $r = Adb @('forward', ('tcp:' + $port), 'tcp:8080')
    if ($r.code -ne 0) { Bad ('Port-Forward fehlgeschlagen: ' + $r.err); return }
    $base = 'http://127.0.0.1:' + $port
    Ok ('Port-Forward aktiv: PC ' + $base + '  ->  Brille 127.0.0.1:8080')
    Say '  1) Selbsttest (ping, TLS 1.3, Beispielseite, Log)'
    Say '  2) Eine Seite durch den Proxy laden und im PC-Browser oeffnen'
    Say '  3) Proxy-Startseite im PC-Browser oeffnen'
    Say '  4) Proxy-Log im PC-Browser oeffnen'
    $s = (Read-Host 'Auswahl [1]').Trim()
    if ($s -eq '2') {
        $u = (Read-Host 'Adresse (z.B. https://www.heise.de/)').Trim()
        if ($u -ne '') { Start-Process ($base + '/go?q=' + [uri]::EscapeDataString($u)) }
        return
    }
    if ($s -eq '3') { Start-Process ($base + '/'); return }
    if ($s -eq '4') { Start-Process ($base + '/log'); return }

    Say '--- Selbsttest ---' 'Cyan'
    $ok = $false
    for ($i = 0; $i -lt 6; $i++) {
        $h = Get-Http ($base + '/ping') 5
        if ($h.ok -and $h.body.Trim() -eq 'ok') { $ok = $true; break }
        Start-Sleep -Seconds 1
    }
    if (-not $ok) { Bad 'Proxy antwortet nicht auf /ping.'; Say 'Pruefe das Log (Menue L, Option 2) - eventuell ist Port 8080 auf der Brille belegt.' 'DarkGray'; return }
    Ok 'Proxy antwortet (/ping)'

    $h = Get-Http ($base + '/tls') 40
    if ($h.ok) {
        $txt = Strip-Tags $h.body
        if ($txt -match 'TLS ?1\.3') { Ok 'TLS-Test: TLS 1.3 verfuegbar' } else { Warn 'TLS-Test: nur aeltere TLS-Version?' }
        Say ($txt -split "`n" | Select-Object -First 4 | Out-String).Trim() 'DarkGray'
    } else { Bad ('TLS-Test fehlgeschlagen: ' + $h.body) }

    foreach ($u in @('https://de.m.wikipedia.org/', 'https://news.ycombinator.com/')) {
        $h = Get-Http ($base + '/p?url=' + [uri]::EscapeDataString($u)) 60
        if ($h.ok) {
            $scripts = ([regex]::Matches($h.body, '<script', 'IgnoreCase')).Count
            $rewritten = ([regex]::Matches($h.body, '/r\?url=|/p\?url=')).Count
            Ok ($u + '  ->  HTTP ' + $h.code + ', ' + [math]::Round($h.body.Length / 1KB) + ' KB, ' + $scripts + ' Scripts, ' + $rewritten + ' umgeschriebene Links/Bilder')
        } else { Bad ($u + '  ->  ' + $h.body) }
    }

    $h = Get-Http ($base + '/log') 10
    if ($h.ok) {
        Say '--- Proxy-Log (neueste zuerst) ---' 'Cyan'
        $pre = [regex]::Match($h.body, '(?s)<pre>(.*?)</pre>')
        if ($pre.Success) {
            $lines = [System.Net.WebUtility]::HtmlDecode($pre.Groups[1].Value) -split "`n" | Select-Object -First 15
            Say ($lines -join "`n") 'DarkGray'
        }
    }
}

# ------------------------------------------------------------------ Sonstiges
function Do-Screenshot {
    if (-not (Need-Device)) { return }
    $dir = Join-Path $script:Root 'shots'
    if (-not (Test-Path $dir)) { [void](New-Item -ItemType Directory -Path $dir) }
    $file = Join-Path $dir ('shot-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.png')
    [void](Sh 'screencap -p /sdcard/gotool_shot.png')
    $r = Adb @('pull', '/sdcard/gotool_shot.png', $file) 60
    [void](Sh 'rm /sdcard/gotool_shot.png')
    if (Test-Path $file) { Ok ('Gespeichert: ' + $file); Start-Process $file } else { Bad ('Screenshot fehlgeschlagen: ' + $r.err) }
}

function Do-WifiAdb {
    Update-Device
    if (-not (Need-Device)) { return }
    $route = Sh 'ip route'
    $ip = $null
    foreach ($l in ($route -split "`r?`n")) {
        if ($l -match 'wlan0' -and $l -match 'src (\d{1,3}(\.\d{1,3}){3})') { $ip = $Matches[1] }
    }
    if (-not $ip) { Bad 'Keine WLAN-IP der Brille gefunden - ist die Brille im WLAN?'; return }
    Say ('IP der Brille: ' + $ip) 'Cyan'
    $r = Adb @('tcpip', '5555')
    Say ($r.out + $r.err).Trim() 'DarkGray'
    Start-Sleep -Seconds 3
    $c = Invoke-Native $script:AdbPath @('connect', ($ip + ':5555')) 30
    Say ($c.out + $c.err).Trim()
    if ($c.out -match 'connected') {
        Ok 'Per WLAN verbunden. Das USB-Kabel kann jetzt ab.'
        $script:Serial = $ip + ':5555'
    } else {
        Bad 'Verbindung fehlgeschlagen (PC und Brille im selben WLAN?).'
    }
}

function Do-Info {
    if (-not (Need-Device)) { return }
    Say 'Geraet:' 'Cyan'
    Say (Sh 'getprop ro.product.model; getprop ro.build.version.release; getprop ro.build.display.id; getprop ro.product.cpu.abi')
    Say 'Speicher /data:' 'Cyan'
    Say (Sh 'df -h /data | tail -1')
    Say 'Akku:' 'Cyan'
    Say (Sh 'dumpsys battery | grep -E "level|status|powered"')
    Say 'Browser/WebView-Versionen (erklaert, warum Seiten nicht laufen):' 'Cyan'
    $cmd = 'for p in $(pm list packages | grep -iE "webview|browser|chrome" | cut -d: -f2); do echo $p; dumpsys package $p | grep versionName | head -1; done'
    Say (Sh $cmd)
}

function Do-Custom {
    if (-not (Need-Device)) { return }
    Say 'Beispiele:  shell ls /sdcard   |   push C:\datei.txt /sdcard/   |   shell getprop' 'DarkGray'
    $line = (Read-Host 'adb').Trim()
    if ($line -eq '') { return }
    $full = '"' + $script:AdbPath + '" ' + (SerialArg) + $line
    Start-Process -FilePath 'cmd.exe' -ArgumentList ('/s /c "' + $full + '"') -NoNewWindow -Wait
}

function Do-Power([string]$what) {
    if (-not (Need-Device)) { return }
    switch ($what) {
        'reboot' { if (Confirm-YN 'Brille neu starten?' $true) { [void](Adb @('reboot')); Ok 'Neustart ausgeloest' } }
        'off'    { if (Confirm-YN 'Brille ausschalten?' $true) { [void](Sh 'reboot -p'); Ok 'Ausschalten ausgeloest' } }
        'home'   { [void](Sh 'input keyevent KEYCODE_HOME'); Ok 'Home gedrueckt' }
        'awake'  {
            [void](Sh 'am broadcast -a com.oculus.vrpowermanager.prox_close')
            [void](Sh 'input keyevent KEYCODE_WAKEUP')
            Ok 'Naeherungssensor wird als "aufgesetzt" simuliert (Brille bleibt an, bis Neustart oder Menue K nochmal mit 2).'
            if ((Read-Host 'Zurueck auf Normalbetrieb? 2 = ja, Enter = nein').Trim() -eq '2') {
                [void](Sh 'am broadcast -a com.oculus.vrpowermanager.automation_disable')
                Ok 'Normalbetrieb'
            }
        }
    }
}

function Menu-Settings {
    while ($true) {
        Clear-Host
        Say '--- Einstellungen ---' 'Cyan'
        Say ('  1) adb.exe          : ' + $script:AdbPath)
        Say ('  2) Ziel-App (Paket) : ' + $script:Cfg.package)
        Say ('  3) APK-Ordner       : ' + $script:Cfg.apkDir)
        Say ('  4) Projektordner    : ' + $script:Cfg.project + '   (leer = automatisch neben GoTool suchen)')
        Say ('  5) Android-SDK      : ' + $script:Cfg.sdk + '   (leer = automatisch)')
        Say ('  6) Java-Home (JDK)  : ' + $script:Cfg.javaHome + '   (leer = automatisch)')
        Say '  Enter) zurueck'
        $s = (Read-Host 'Was aendern?').Trim()
        if ($s -eq '') { return }
        $v = Clean-Path (Read-Host 'Neuer Wert (leer = Standard)')
        switch ($s) {
            '1' { if ($v -ne '') { if (Test-Path $v -PathType Container) { $v = Join-Path $v 'adb.exe' }; if (Test-Path $v) { $script:Cfg.adb = $v; $script:AdbPath = (Resolve-Path $v).Path } else { Bad 'Nicht gefunden.'; Start-Sleep 1 } } }
            '2' { if ($v -ne '') { $script:Cfg.package = $v } }
            '3' { if ($v -eq '') { $v = Join-Path $script:Root 'apks' }; $script:Cfg.apkDir = $v }
            '4' { $script:Cfg.project = $v }
            '5' { $script:Cfg.sdk = $v }
            '6' { $script:Cfg.javaHome = $v }
        }
        Save-Config
    }
}

# ------------------------------------------------------------------ Hauptmenue
function Show-Menu {
    Clear-Host
    Say '=====================================================' 'Cyan'
    Say '   GO TOOL  -  Oculus Go Alleskoenner' 'Cyan'
    Say '=====================================================' 'Cyan'
    Update-Device
    $sum = Get-DeviceSummary
    if ($sum) { Say ('Brille : ' + $sum) 'Green' } else { Say 'Brille : nicht verbunden' 'Red' }
    Say ('Ziel   : ' + $script:Cfg.package) 'Gray'
    Say '-----------------------------------------------------'
    Say '  D  Deploy: APK installieren/aktualisieren + starten'
    Say '  B  Projekt bauen (Gradle) + Deploy'
    Say '  S  Ziel-App starten        X  Ziel-App beenden'
    Say '  L  Live-Log / Log speichern'
    Say '  P  Proxy vom PC aus testen (Selbsttest)'
    Say '  A  Apps auf der Brille (starten, loeschen, sichern ...)'
    Say '  F  Screenshot              I  Geraete-Info'
    Say '  W  WLAN-ADB einrichten     N  WLAN-ADB trennen'
    Say '  H  Home-Taste              K  Brille wachhalten (ohne Aufsetzen)'
    Say '  R  Neustart                O  Ausschalten'
    Say '  M  Eigener adb-Befehl      Z  ADB-Server neu starten'
    Say '  T  Einstellungen           Q  Beenden'
    Say '-----------------------------------------------------'
}

function Run-Safe([scriptblock]$sb) {
    try { & $sb } catch { Bad ('Fehler: ' + $_.Exception.Message) }
}

Ensure-Adb
Update-Device

if ($Apk -ne '') {
    $a = Clean-Path $Apk
    Clear-Host
    Run-Safe { Do-Deploy $a }
    Wait-Key
}

while ($true) {
    Show-Menu
    $k = (Read-Host 'Auswahl').Trim().ToUpper()
    if ($k -eq 'Q') { break }
    Clear-Host
    switch ($k) {
        'D' { Run-Safe { Do-Deploy '' }; Wait-Key }
        'B' { Run-Safe { Do-BuildDeploy }; Wait-Key }
        'S' { Run-Safe { if (Need-Device) { [void](Start-App $script:Cfg.package) } }; Wait-Key }
        'X' { Run-Safe { if (Need-Device) { Stop-App $script:Cfg.package } }; Wait-Key }
        'L' { Run-Safe { Menu-Log }; Wait-Key }
        'P' { Run-Safe { Menu-Proxy }; Wait-Key }
        'A' { Run-Safe { Menu-Apps }; Wait-Key }
        'F' { Run-Safe { Do-Screenshot }; Wait-Key }
        'I' { Run-Safe { Do-Info }; Wait-Key }
        'W' { Run-Safe { Do-WifiAdb }; Wait-Key }
        'N' { Run-Safe { $r = Invoke-Native $script:AdbPath @('disconnect') 20; Say ($r.out + $r.err).Trim(); $script:Serial = $null }; Wait-Key }
        'H' { Run-Safe { Do-Power 'home' }; Wait-Key }
        'K' { Run-Safe { Do-Power 'awake' }; Wait-Key }
        'R' { Run-Safe { Do-Power 'reboot' }; Wait-Key }
        'O' { Run-Safe { Do-Power 'off' }; Wait-Key }
        'M' { Run-Safe { Do-Custom }; Wait-Key }
        'Z' {
            Run-Safe {
                [void](Invoke-Native $script:AdbPath @('kill-server') 20)
                $r = Invoke-Native $script:AdbPath @('start-server') 30
                Say ($r.out + $r.err).Trim()
                $script:Serial = $null
                Ok 'ADB-Server neu gestartet'
            }
            Wait-Key
        }
        'T' { Run-Safe { Menu-Settings } }
    }
}
