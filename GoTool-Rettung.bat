@echo off
rem GoTool-Rettung - Starter. Doppelklick = Diagnose + Reparatur der Oculus Go.
rem Muss im selben Ordner liegen wie GoTool-Rettung.ps1 (und am besten wie GoTool / adb.exe).
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0GoTool-Rettung.ps1"
if errorlevel 1 pause