@echo off
rem GoTool - Starter. APK auf diese Datei ziehen = installieren + starten.
cd /d "%~dp0"
if "%~1"=="" (
  powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0GoTool.ps1"
) else (
  powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0GoTool.ps1" -Apk "%~1"
)
if errorlevel 1 pause
