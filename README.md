GoTool - An all-in-one tool for the Oculus Go
========================================
Prerequisites: Windows 10/11 (includes PowerShell) and your `platform-tools` folder.

Getting Started
  1. Extract the GoTool folder anywhere (simply place your `platform-tools` folder inside the `GoTool` folder, and it will automatically locate `adb.exe`).
     Otherwise, GoTool will prompt you for the path upon its first launch and save it (in `GoTool.config.json`).
  2. Double-click `GoTool.bat` to access the menu.
  3. Alternatively, drag and drop an APK file onto `GoTool.bat` to install it (using the `-r` flag to overwrite any existing version) and launch the app.

A faster workflow (no more manual "sideloading" steps)
  D = Deploy. Takes the latest APK from the `apks\` folder (or from your built project), installs it (overwriting the previous version), and launches the app.
  B = Build project + Deploy in one step (requires JDK 11–17 and the Android SDK; see menu option T).
  L = Live log in a separate window, filtered for the target app only.
  P = Proxy self-test: forwards port 8080 from the headset to your PC (`adb forward`) and verifies TLS 1.3 support and sample pages.
      This also allows you to test the proxy via your PC's web browser without needing to wear the headset.

Important Notes
  - When prompted inside the headset, be sure to select "Allow USB debugging."
  - If an APK is signed differently than the version already installed, GoTool will ask whether to uninstall the existing app (note that this will result in the loss of app data).
  - `GoTool.ps1` was written without access to an actual headset and has only been checked for syntax. If you encounter any errors, please copy the error text and send it to me.

I will explain the other tools later, though they are largely self-explanatory.


for unlocked Oculus GO
> ROM: https://archive.org/details/Oculus-Go-unlocked-build
