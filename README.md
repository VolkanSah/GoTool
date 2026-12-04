# GoTool - An all-in-one tool for the Oculus Go
> sorry first in german this  tool, i craft always in german first for my self. Will add english version soon. Readme written by my agent after reading sourcecode. This Project is nearly 50 % Vibecode ups not this projekt: this Project: was 50 % vibecode: [Not a Porn App](https://github.com/VolkanSah/GoTube/)

GoTool is a Windows toolset for the Oculus Go. It uses your own `platform-tools` folder with `adb.exe`. No installer and no extra dependencies.

The repo contains three PowerShell scripts and two batch helpers:

- `GoTool.ps1` - main menu for deploy, build, logs, proxy test, and device management
- `GoTool-Start.ps1` - start sideloaded apps directly without the Oculus Home login
- `GoTool-Rettung.ps1` - diagnose and repair when the headset only shows loading
- `GoTool-Inventur.bat` - read only inventory, writes `inventur.txt`
- `GoTool-Spuren.bat` - backup and trace search, writes `sicherung` and `spuren.txt`

## Table of contents

- Requirements
- Quick start
- GoTool - main menu
- GoTool-Start - start without login
- GoTool-Rettung - diagnose and repair
- Inventur and Spuren - read only helpers
- Useful adb commands
- Project structure
- Troubleshooting
- Status
- License

## Requirements

- Windows 10 or 11 with PowerShell 5
- `platform-tools` folder with `adb.exe`
- Oculus Go with USB debugging allowed
- For build menu `B`: JDK 11 to 17 and Android SDK, usually from Android Studio

## Quick start

1. Extract the GoTool folder anywhere.
2. Put your `platform-tools` folder inside the GoTool folder. GoTool will find `adb.exe` by itself.
3. If it cannot find adb, it asks for the path on first launch and saves it in `GoTool.config.json`.
4. Double-click `GoTool.bat` to open the main menu.
5. Drag an APK onto `GoTool.bat` to install it with `-r` and launch the app.

On the headset, confirm "Allow USB debugging" when prompted. Check "Always allow" if offered.

## GoTool - main menu

Start with `GoTool.bat`. The header shows the connected headset with model, Android version, battery level, and serial number. Default target package is `de.gobrowser.lite`.

| Key | Action |
|-----|--------|
| `D` | Deploy: install the newest APK from `apks` or from the project build, overwrite the old version, and start the target app |
| `B` | Build and deploy: build the project with Gradle, then deploy |
| `S` | Start target app |
| `X` | Stop target app |
| `L` | Live log or save log |
| `P` | Proxy self test from the PC |
| `A` | Manage apps on the headset |
| `F` | Screenshot to `shots` folder |
| `I` | Device info |
| `W` | Set up WLAN ADB |
| `N` | Disconnect WLAN ADB |
| `R` | Reboot headset |
| `O` | Power off headset |
| `M` | Run a custom adb command |
| `Z` | Restart ADB server |
| `T` | Settings |
| `Q` | Quit |

### Deploy `D`

`GoTool.ps1` searches for APKs in the `apks` folder, in the project build output, and in the GoTool folder. It shows up to eight APKs sorted by date, newest first, with size and path. You pick by number or enter a path.

Install uses `adb install -r -d`. If the installed app has a different signature, GoTool asks whether to uninstall it first. App data will be lost. It also reports low storage, wrong SDK version, and missing CPU ABI. The Go needs `arm64-v8a` or `armeabi-v7a`.

After install, GoTool checks whether a new app appeared and asks whether to remember it as the target app. It then clears the log and starts the target app.

### Build and deploy `B`

Finds the project folder `go-browser-apk` next to GoTool or from settings. Finds the SDK from `ANDROID_SDK_ROOT`, `ANDROID_HOME`, or `%LOCALAPPDATA%\Android\Sdk`. Finds Java from `JAVA_HOME` or Android Studio `jbr` and `jre`. Checks for JDK 11 to 17 for Gradle 7.5.1. Writes `local.properties` with `sdk.dir` and runs `gradlew.bat assembleDebug`. Then deploys the resulting `app-debug.apk`.

### Log `L`

| Option | What it shows |
|--------|---------------|
| `1` | Only the target app, filtered by PID. Default. |
| `2` | Proxy messages, Chromium, and crashes. |
| `3` | Errors only. |
| `4` | Everything. |
| `5` | Save the current log to `logs` with date and time, then open it in Notepad. |

The log opens in a separate `cmd.exe` window. Close the window to stop it.

### Proxy test `P`

Requires the target app to be installed. Starts the app if it is not running. Forwards port 8080 from the headset to `127.0.0.1:18080` on the PC.

| Option | Action |
|--------|--------|
| `1` | Self test: check `/ping`, check TLS 1.3 on `/tls`, load two sample pages, show the proxy log |
| `2` | Open a custom URL through the proxy in the PC browser |
| `3` | Open the proxy home page in the PC browser |
| `4` | Open the proxy log in the PC browser |

This lets you test the proxy without wearing the headset.

### Apps `A`

Lists all third party apps without system apps. The target app is marked. Pick a number, then pick an action:

| Key | Action |
|-----|--------|
| `S` | Start app |
| `X` | Stop app |
| `C` | Clear app data with `pm clear`, asks first |
| `U` | Uninstall app, asks first |
| `P` | Pull the APK to `backups\<package>` on the PC |
| `T` | Remember as target app |

### Screenshot `F`, Info `I`, WLAN ADB `W` and `N`

- `F` runs `screencap`, pulls the PNG to `shots`, and opens it.
- `I` shows model, build ID, storage on `/data`, battery, and browser and WebView versions. The WebView version explains why some pages do not load.
- `W` reads the WLAN IP from `wlan0`, runs `adb tcpip 5555`, then `adb connect <ip>:5555`. After that the USB cable can be removed.
- `N` runs `adb disconnect`.

### Custom command `M`, ADB restart `Z`, Settings `T`

- `M` lets you type any adb command, for example `shell ls /sdcard` or `push C:\file.txt /sdcard/`. To work as root, first run `M`, then `root`, then go back to `M` and run `shell` commands.
- `Z` runs `adb kill-server` and `adb start-server`.
- `T` edits six settings and saves them to `GoTool.config.json`: adb path, target package, APK folder, project folder, SDK path, Java home.

## GoTool-Start - start without login

Start with `GoTool-Start.bat`.

Without a Meta account, the Oculus shell `vrshell` can get stuck in the first time setup and login loop. The normal `monkey` start does not work for sideloaded apps on an unlocked Go. This script uses `adb root` and `am stack start 0` with the exact activity name. It finds the activity with `pm dump` and `resolve-activity`.

The menu lists all third party apps. Type a number to start that app directly on the headset display.

| Key | Action |
|-----|--------|
| Number | Start that app directly |
| `N` | Skip first time setup with `SKIP_NUX`. Needs root, the script does it by itself. After that the headset is free, even if the Meta Horizon phone app blocks it. |
| `W` | Open Android settings for WLAN and Bluetooth setup |
| `F` | Show who currently has the screen with `mCurrentFocus` |
| `Q` | Quit |

Tip from the script: open scrcpy only after the start, and only with `scrcpy --no-audio --mouse=disabled`.

## GoTool-Rettung - diagnose and repair

Start with `GoTool-Rettung.bat`. Use it when the headset only shows loading.

### Diagnosis, changes nothing

Writes `rettung-DATUM.txt` with 14 checks:

1. Build info and verified boot state
2. Installed third party apps
3. Disabled apps
4. GoTube installed and version
5. Global system proxy
6. WLAN proxy per network
7. Network validation
8. Current focus, who has the screen
9. Running activities
10. Browser and shell processes
11. WLAN ADB state
12. Login and shell entries in the log
13. Crashes and hangs in the log
14. Proxy and network errors in the log

The script then prints a short summary. It warns if a system proxy or WLAN proxy is set, because Oculus services cannot reach the network if nothing listens there. The report contains no passwords. Send the file if you need help.

### Repair, asks before each step

1. Stop and uninstall GoTube as a clear test. You can install it again later.
2. Delete the global system proxy. Harmless even if none is set.
3. If a WLAN proxy is set, show how to remove it in settings and offer to open the settings on the headset.
4. Reset the keep awake setting from menu K so the proximity sensor works normally again.
5. Reboot the headset. After a reboot, do nothing with adb for two minutes. No `adb root`, no scrcpy, no WLAN ADB.

## Inventur and Spuren - read only helpers

Both batch files only read from the headset. They change nothing.

### GoTool-Inventur.bat

Collects 15 sections to `inventur.txt`:

Device and time, GoTube installed, third party apps, disabled packages, running proxy and app processes, open ports with `netstat`, `reverse` and `forward` tunnels, proxy from Android settings, accessibility services, iptables NAT rules, files in `/data/local/tmp`, `settings global`, `settings secure`, `settings system`, and `getprop`.

### GoTool-Spuren.bat

Needs root. Copies data from eight Oculus packages plus `/data/system/users/0` to the `sicherung` folder on the PC. Then writes `spuren.txt` with user ID check, versions and update times of five Oculus parts, files changed in the last 60 days sorted by date, and NUX and setup entries in the settings files.

Keep the `sicherung` folder. Do not delete it.

## Useful adb commands

From `comands.txt`. Use menu `M` in GoTool for these.

```bash
adb shell getprop ro.boot.flash.locked
adb shell getprop ro.boot.verifiedbootstate
adb shell getprop ro.build.branch
adb shell getprop ro.build.display.id
adb shell getprop ro.build.fingerprint
```

To work as root: open `M`, run `root`, go back to the menu, open `M` again, then run `shell` commands.

## Project structure

```
.
|-- GoTool.bat              starter for GoTool.ps1, also accepts APK by drag and drop
|-- GoTool.ps1              main menu, 746 lines
|-- GoTool-Start.bat        starter for GoTool-Start.ps1
|-- GoTool-Start.ps1        direct start without login
|-- GoTool-Rettung.bat      starter for GoTool-Rettung.ps1
|-- GoTool-Rettung.ps1      diagnose and repair
|-- GoTool-Inventur.bat     read only inventory to inventur.txt
|-- GoTool-Spuren.bat       backup and trace search to sicherung and spuren.txt
|-- LIESMICH.txt            German quick guide
|-- comands.txt             useful adb commands
|-- apks/                   put your APKs here for deploy
|-- logs/                   saved logs by date and time
|-- GoTool.config.json      created on first run, stores adb path and settings
`-- LICENSE                 AGPLv3
```

## Troubleshooting

- `adb.exe not found`: put `platform-tools` inside the GoTool folder or set the path in menu `T`.
- `unauthorized`: wear the headset and confirm "Allow USB debugging". Check "Always allow".
- `offline`: unplug and replug the cable, or use menu `Z` to restart the ADB server.
- `No headset found`: check USB cable, power on the headset, enable developer mode in the Oculus phone app, or connect by WLAN with menu `W`.
- `UPDATE_INCOMPATIBLE`: the installed app has a different signature. Uninstall it first. App data will be lost.
- `INSUFFICIENT_STORAGE`: delete apps with menu `A` and try again.
- `OLDER_SDK`: the APK needs a newer Android than the Go with Android 7.1 and API 25.
- `NO_MATCHING_ABIS`: the APK has no `arm64-v8a` or `armeabi-v7a` build.
- Proxy does not answer on `/ping`: check the log with menu `L` option `2`. Port 8080 on the headset may be in use.
- Headset stuck in setup: use `GoTool-Start.bat` and press `N`, then start the app by number.
- Headset only shows loading: use `GoTool-Rettung.bat`, send the report file, then follow the repair steps.

## Status

- GoTool is currently in German only. An English update is coming.
- A Linux and Unix version is coming soon. At the moment it needs Windows 10 or 11 with PowerShell 5.
- `GoTool.ps1` was written without a real headset at hand and only checked for syntax in parts. If you get an error, copy the error text and send it.
- For unlocked Oculus Go firmware, see the archive link in the repo history.

## License

AGPLv3. See the `LICENSE` file.



### for unlocked Oculus GO
>  ROM: https://archive.org/details/Oculus-Go-unlocked-build

