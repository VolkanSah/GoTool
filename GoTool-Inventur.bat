@echo off
rem GoTool-Inventur - NUR LESEN. Aendert nichts an der Brille. Schreibt alles nach inventur.txt
cd /d "%~dp0"
set ADB=adb
if exist "%~dp0adb.exe" set ADB="%~dp0adb.exe"
if exist "%~dp0platform-tools\adb.exe" set ADB="%~dp0platform-tools\adb.exe"
echo Sammle Daten ... bitte warten
(
echo ===== Zeit / Geraet
%ADB% shell date
%ADB% shell getprop ro.build.fingerprint
echo ===== Go Tube noch installiert? - leer = nein
%ADB% shell pm list packages gobrowser
echo ===== Fremd-Apps
%ADB% shell pm list packages -3
echo ===== Deaktivierte Pakete - gesperrte Oculus-Teile?
%ADB% shell pm list packages -d
echo ===== Laufende Proxy-/Fremdprozesse
%ADB% shell ps | findstr /i "proxy gobrowser tube deovr frida"
echo ===== Offene Ports auf der Brille - jeder LISTEN = ein Dienst/Proxy
%ADB% shell netstat -ln
echo ===== adb reverse / forward - vom PC eingerichtete Tunnel
%ADB% reverse --list
%ADB% forward --list
echo ===== Proxy laut Android
%ADB% shell dumpsys connectivity | findstr /i "proxy"
%ADB% shell dumpsys wifi | findstr /i "proxy"
echo ===== Bedienungshilfen / UI-Steuerung
%ADB% shell settings get secure enabled_accessibility_services
%ADB% shell settings get secure accessibility_enabled
%ADB% shell pm list packages | findstr /i "control uiautomator automation"
echo ===== iptables Umleitungen - nur mit adb root lesbar
%ADB% shell iptables -t nat -S
echo ===== Dateien in /data/local/tmp - Reste von Tools
%ADB% shell ls -la /data/local/tmp
echo ===== settings global
%ADB% shell settings list global
echo ===== settings secure
%ADB% shell settings list secure
echo ===== settings system
%ADB% shell settings list system
echo ===== getprop
%ADB% shell getprop
) > inventur.txt 2>&1
echo.
echo Fertig: %~dp0inventur.txt
echo Bitte den Inhalt dieser Datei schicken.
pause
