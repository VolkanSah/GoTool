# GoTool - An all-in-one tool for the Oculus Go

GoTool is a set of Windows scripts for the Oculus Go. It uses your own `platform-tools` folder with `adb.exe`. No installer, no extra dependencies. Sorry later in english, i craft always first in german for myself

It has three main parts:

- `GoTool.ps1` - the main menu for deploy, build, logs, proxy test, and device info
- `GoTool-Start.ps1` - start sideloaded apps directly without the Oculus Home login
- `GoTool-Rettung.ps1` - diagnose and repair when the headset only shows loading

## Prerequisites

- Windows 10 or 11 with PowerShell
- Your `platform-tools` folder with `adb.exe`
- Oculus Go with USB debugging allowed

## Getting started

1. Extract the GoTool folder anywhere.
2. Put your `platform-tools` folder inside the GoTool folder. GoTool will find `adb.exe` by itself.
3. If it cannot find adb, it will ask for the path on first launch and save it in `GoTool.config.json`.
4. Double-click `GoTool.bat` to open the menu.
5. You can also drag an APK file onto `GoTool.bat`. It will install the APK with `-r` and launch the app.

On the headset, confirm "Allow USB debugging" when prompted.

## GoTool - main menu

Start with `GoTool.bat`. The menu shows the connected headset with model, Android version, and battery level.

- `D` Deploy: installs the newest APK from the `apks` folder or from your built project, overwrites the old version, and launches the target app.
- `B` Build and deploy: builds the project with Gradle and then deploys. Needs JDK 11 to 17 and the Android SDK.
- `S` Start target app, `X` Stop target app.
- `L` Live log: opens a log window filtered for the target app, for proxy and Chromium messages, for errors only, or for everything. Can also save the log to the `logs` folder.
- `P` Proxy self test: forwards port 8080 from the headset to the PC with `adb forward`. Tests `/ping`, TLS 1.3 on `/tls`, and sample pages. You can also open the proxy in the PC browser without wearing the headset.
- `A` Apps: list third party apps on the headset, start, delete, or back them up.
- `F` Screenshot: takes a screenshot on the headset and saves it to the `shots` folder.
- `I` Device info: model, build, storage, battery, and browser and WebView versions.
- `W` Set up WLAN ADB, `N` Disconnect WLAN ADB: switches ADB to TCP port 5555 and connects by WLAN IP. After that the USB cable can be removed.
- `R` Reboot, `O` Power off.
- `M` Custom adb command: type any adb command yourself.
- `Z` Restart ADB server: runs `kill-server` and `start-server`.
- `T` Settings: change adb path, target package, APK folder, project folder, SDK path, and JDK path.
- `Q` Quit.

Default target package is `de.gobrowser.lite`.

If an APK is signed with a different key than the installed version, GoTool asks whether to uninstall the old app first. App data will be lost in that case.

## GoTool-Start - start apps without login

Start with `GoTool-Start.bat`.

Without a Meta account, the Oculus shell can get stuck in the first time setup and login loop. The normal `monkey` start does not work for sideloaded apps on an unlocked Go. This script uses `adb root` and `am stack start 0` with the exact activity name.

The menu lists all third party apps. Type a number to start that app directly on the headset display.

- `N` Skip first time setup: sends the `SKIP_NUX` command to the setup service. Needs root, the script does it by itself. After that the headset is free to use, even if the Meta Horizon phone app blocks it.
- `W` Open Android settings for WLAN and Bluetooth setup.
- `F` Show who currently has the screen.
- `Q` Quit.

Tip from the script: open scrcpy only after the start, and only with `scrcpy --no-audio --mouse=disabled`.

## GoTool-Rettung - diagnose and repair

Start with `GoTool-Rettung.bat`. Use it when the headset only shows loading.

First it runs a diagnosis and changes nothing. It writes a report to `rettung-DATUM.txt` with build info, installed and disabled apps, GoTube status, system proxy and WLAN proxy settings, network validation, current focus, running activities, browser and shell processes, WLAN ADB state, login and shell log entries, crashes, and proxy and network errors. The report contains no passwords. Send the file if you need help.

Then it asks before each repair step:

- Stop and uninstall GoTube as a clear test.
- Delete the global system proxy.
- If a WLAN proxy is set, show how to remove it in settings and open the settings on the headset if you want.
- Reset the keep awake setting from menu K so the proximity sensor works normally again.
- Reboot the headset. After a reboot, do nothing with adb for two minutes.

## Other helpers

- `GoTool-Inventur.bat` - read only inventory. Collects device info, installed apps, disabled packages, running processes, open ports, adb tunnels, proxy settings, accessibility services, iptables, temp files, and all settings. Writes everything to `inventur.txt`. Changes nothing on the headset.
- `GoTool-Spuren.bat` - backup and trace search. Copies Oculus shell data to the `sicherung` folder and lists files changed in the last 60 days to `spuren.txt`. Read only, changes nothing on the headset. Keep the `sicherung` folder.

## Status

- GoTool is currently in German only. An English update is coming.
- A Linux and Unix version is coming soon. At the moment it needs Windows with PowerShell 5.
- `GoTool.ps1` was written without a real headset at hand and only checked for syntax in parts. If you get an error, copy the error text and send it.

## License

AGPLv3. See the `LICENSE` file.


### for unlocked Oculus GO
>  ROM: https://archive.org/details/Oculus-Go-unlocked-build

