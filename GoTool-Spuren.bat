@echo off
rem GoTool-Spuren - Sicherung + Spurensuche. AENDERT NICHTS an der Brille (nur lesen/kopieren).
rem 1) Kopiert die Daten der Oculus-Oberflaeche auf den PC (Ordner sicherung)
rem 2) Listet alle Dateien dieser Apps, die sich in den letzten 60 Tagen geaendert haben, nach Datum sortiert
cd /d "%~dp0"
set ADB=adb
if exist "%~dp0adb.exe" set ADB="%~dp0adb.exe"
if exist "%~dp0platform-tools\adb.exe" set ADB="%~dp0platform-tools\adb.exe"
echo adb root ...
%ADB% root
%ADB% wait-for-device
timeout /t 4 /nobreak >nul
if not exist sicherung mkdir sicherung
for %%P in (com.oculus.vrshell com.oculus.vrshell.home com.oculus.horizon com.oculus.systemux com.oculus.companion.server com.oculus.browser com.oculus.systemactivities com.oculus.ocms) do (
  echo Sichere %%P ...
  %ADB% pull /data/data/%%P sicherung\%%P >nul 2>&1
)
echo Sichere Android-Nutzerdaten /data/system/users/0 ...
%ADB% pull /data/system/users/0 sicherung\system_users_0 >nul 2>&1
echo Suche Spuren ...
(
echo ===== Wer bin ich - muss uid=0 sein
%ADB% shell id
%ADB% shell date
echo ===== Versionen und Update-Zeiten der Oculus-Teile
for %%P in (com.oculus.vrshell com.oculus.vrshell.home com.oculus.horizon com.oculus.systemux com.oculus.browser) do (
  echo --- %%P
  %ADB% shell "dumpsys package %%P | grep -E 'versionName|firstInstallTime|lastUpdateTime|enabled='"
)
echo ===== Geaenderte Dateien der letzten 60 Tage, aelteste zuerst
%ADB% shell "find /data/data/com.oculus.vrshell /data/data/com.oculus.vrshell.home /data/data/com.oculus.horizon /data/data/com.oculus.systemux /data/data/com.oculus.companion.server /data/data/com.oculus.browser /data/system/users/0 -type f -mtime -60 -exec ls -l {} \; 2>/dev/null | sort -k6,7"
echo ===== NUX/Setup-Eintraege in den Einstellungsdateien der Oculus-Apps
%ADB% shell "grep -ilE 'nux|setup|first_?run|onboard' /data/data/com.oculus.*/shared_prefs/*.xml 2>/dev/null"
%ADB% shell "grep -ihE 'nux|setup_|first_?run|onboard' /data/data/com.oculus.vrshell/shared_prefs/*.xml /data/data/com.oculus.vrshell.home/shared_prefs/*.xml /data/data/com.oculus.systemux/shared_prefs/*.xml /data/data/com.oculus.companion.server/shared_prefs/*.xml 2>/dev/null"
) > spuren.txt 2>&1
echo.
echo Fertig. Sicherung: %~dp0sicherung   Bericht: %~dp0spuren.txt
echo Bitte spuren.txt schicken. Den Ordner sicherung gut aufheben, NICHT loeschen.
pause
