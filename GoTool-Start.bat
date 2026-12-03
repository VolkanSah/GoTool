@echo off
rem GoTool-Start - Apps auf der freigeschalteten Go direkt starten (adb root + am stack start 0).
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0GoTool-Start.ps1"
if errorlevel 1 pause
