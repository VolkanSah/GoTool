"""
adb_helper.py for plattform-tools
Zentrale, plattformunabhängige ADB-Kommunikation für das Oculus-Tuning-Tool.

Warum ein eigenes Modul:
- Windows braucht adb.exe, Linux/Mac adb ohne Endung -> shutil.which() löst das sauber
- Alle subprocess-Aufrufe an einer Stelle, damit Fehlerbehandlung konsistent ist
- Rückgabewerte werden hier schon "geputzt" (kein rohes stdout-Gefrickel in der GUI)
"""

import shutil
import subprocess
import re
import time
from datetime import datetime


class AdbError(Exception):
    """Wird geworfen, wenn ein adb-Aufruf grundsätzlich fehlschlägt (z.B. adb nicht gefunden)."""
    pass


class AdbHelper:
    def __init__(self, adb_path: str | None = None, log_callback=None):
        """
        adb_path: optionaler expliziter Pfad zu adb.exe / adb.
        Wenn None, wird versucht adb automatisch im PATH zu finden.
        log_callback: optionale Funktion(text: str), die für JEDEN adb-Aufruf
                      und jede Antwort/Fehler aufgerufen wird -> Basis für Debug-Log-Tab.
        """
        self.log_callback = log_callback or (lambda msg: None)
        self.adb_path = adb_path or shutil.which("adb")
        if not self.adb_path:
            raise AdbError(
                "adb wurde nicht gefunden. Bitte platform-tools zum PATH hinzufügen "
                "oder den Pfad manuell angeben."
            )
        self._log(f"AdbHelper initialisiert mit: {self.adb_path}")

    def _log(self, msg: str):
        timestamp = datetime.now().strftime("%H:%M:%S")
        self.log_callback(f"[{timestamp}] {msg}")

    # ------------------------------------------------------------------
    # Low-Level: rohe Befehle ausführen
    # ------------------------------------------------------------------
    def _run(self, args: list[str], timeout: float = 10.0) -> str:
        """Führt einen adb-Befehl aus und gibt stdout (getrimmt) zurück."""
        cmd_str = "adb " + " ".join(args)
        self._log(f"→ {cmd_str}")
        start = time.monotonic()

        try:
            result = subprocess.run(
                [self.adb_path] + args,
                capture_output=True,
                text=True,
                timeout=timeout,
            )
        except subprocess.TimeoutExpired:
            elapsed = time.monotonic() - start
            self._log(f"✗ TIMEOUT nach {elapsed:.1f}s: {cmd_str}")
            raise AdbError(f"Zeitüberschreitung bei: {cmd_str}")
        except FileNotFoundError:
            self._log(f"✗ adb-Programm nicht ausführbar: {self.adb_path}")
            raise AdbError("adb-Programm konnte nicht ausgeführt werden.")

        elapsed = time.monotonic() - start

        if result.returncode != 0 and not result.stdout.strip():
            err = result.stderr.strip() or f"adb {' '.join(args)} fehlgeschlagen."
            self._log(f"✗ Fehler ({elapsed:.1f}s, code={result.returncode}): {err}")
            raise AdbError(err)

        out = result.stdout.strip()
        self._log(f"← OK ({elapsed:.1f}s): {out[:200]}{'...' if len(out) > 200 else ''}")
        return out

    def shell(self, command: str, timeout: float = 10.0) -> str:
        """Führt 'adb shell <command>' aus."""
        return self._run(["shell", command], timeout=timeout)

    # ------------------------------------------------------------------
    # Geräteverbindung
    # ------------------------------------------------------------------
    def list_devices(self) -> list[dict]:
        """
        Gibt eine Liste verbundener Geräte zurück, z.B.:
        [{"serial": "1KWPH812RQ8171", "status": "device"}]
        """
        output = self._run(["devices"])
        devices = []
        for line in output.splitlines()[1:]:  # erste Zeile ist "List of devices attached"
            line = line.strip()
            if not line:
                continue
            parts = line.split()
            if len(parts) >= 2:
                devices.append({"serial": parts[0], "status": parts[1]})
        return devices

    def is_device_ready(self) -> bool:
        devices = self.list_devices()
        return any(d["status"] == "device" for d in devices)

    # ------------------------------------------------------------------
    # Geräteinfo
    # ------------------------------------------------------------------
    def get_prop(self, prop_name: str) -> str:
        """Liest eine einzelne getprop-Property aus."""
        return self.shell(f"getprop {prop_name}")

    def get_battery_status(self) -> dict:
        """Schlanke Variante von get_device_info(): EIN adb-Call (dumpsys battery),
        nur Level+Temp. Für häufiges Polling gedacht, damit nicht bei jedem Tick
        alle 6 Geräteinfo-Befehle im Debug-Log landen."""
        status = {"battery_level": "unbekannt", "battery_temp_celsius": None}
        try:
            battery_raw = self.shell("dumpsys battery")
            level_match = re.search(r"level:\s*(\d+)", battery_raw)
            temp_match = re.search(r"temperature:\s*(\d+)", battery_raw)
            status["battery_level"] = f"{level_match.group(1)}%" if level_match else "unbekannt"
            if temp_match:
                status["battery_temp_celsius"] = int(temp_match.group(1)) / 10.0
        except AdbError:
            pass
        return status

    def get_device_info(self) -> dict:
        """Sammelt die wichtigsten Geräteinfos in einem Dict.

        Wichtig: jeder Block ist einzeln abgesichert. Ein einzelner fehlschlagender
        adb-Befehl (z.B. weil ein Interface auf diesem Gerät nicht existiert) darf
        NIE die komplette Abfrage abreißen lassen -> sonst zeigt die GUI gar nichts
        mehr an, obwohl die meisten Werte eigentlich verfügbar wären.
        """
        info = {
            "model": "unbekannt",
            "android_version": "unbekannt",
            "device_codename": "unbekannt",
            "battery_level": "unbekannt",
            "battery_temp_celsius": None,
            "storage_free": "unbekannt",
            "ip_address": "nicht ermittelbar",
            "is_root": False,
        }

        try:
            info["model"] = self.get_prop("ro.product.model") or "unbekannt"
            info["android_version"] = self.get_prop("ro.build.version.release") or "unbekannt"
            info["device_codename"] = self.get_prop("ro.product.device") or "unbekannt"
        except AdbError:
            pass  # Grundinfos nicht verfügbar -> Standardwerte bleiben stehen

        # Akku (nutzt dieselbe Logik wie get_battery_status, um Duplikation zu vermeiden)
        info.update(self.get_battery_status())

        # Speicher
        try:
            df_raw = self.shell("df -h /data/media")
            df_lines = df_raw.splitlines()
            if len(df_lines) >= 2:
                cols = df_lines[1].split()
                if len(cols) >= 4:
                    info["storage_free"] = cols[3]
        except AdbError:
            pass

        # IP-Adresse (für WLAN-ADB später nützlich)
        # 'ip route' liefert auf manchen Android-Builds (u.a. Oculus Go) leere Ausgabe,
        # und 'wlan0' existiert nicht auf jedem Gerät/Treiber-Setup (z.B. wenn WLAN aus ist
        # oder anders benannt ist) -> beides darf NICHT die gesamte Geräteinfo-Abfrage
        # zum Absturz bringen, daher hier lokal abgefangen statt durchgereicht.
        try:
            route_raw = self.shell("ip route")
            ip_match = re.search(r"src\s+(\d+\.\d+\.\d+\.\d+)", route_raw)
            if ip_match:
                info["ip_address"] = ip_match.group(1)
            else:
                addr_raw = self.shell("ip addr show wlan0")
                ip_match = re.search(r"inet\s+(\d+\.\d+\.\d+\.\d+)", addr_raw)
                if ip_match:
                    info["ip_address"] = ip_match.group(1)
        except AdbError:
            pass  # WLAN aus oder Interface anders benannt -> einfach "nicht ermittelbar" stehen lassen

        # Root-Status (über id-Befehl, kein su nötig wenn adb schon root ist)
        try:
            id_raw = self.shell("id")
            info["is_root"] = "uid=0(root)" in id_raw
        except AdbError:
            pass

        return info

    # ------------------------------------------------------------------
    # Root
    # ------------------------------------------------------------------
    def restart_as_root(self) -> str:
        """Startet den adb-Daemon mit Root-Rechten neu (funktioniert nur bei
        Engineering/Custom-Builds wie dem Community-OS für Oculus Go)."""
        return self._run(["root"])

    # ------------------------------------------------------------------
    # Sideload
    # ------------------------------------------------------------------
    def install_apk(self, apk_path: str, reinstall: bool = True) -> str:
        args = ["install"]
        if reinstall:
            args.append("-r")
        args.append(apk_path)
        return self._run(args, timeout=120.0)  # Installation kann dauern

    # ------------------------------------------------------------------
    # Performance-Tuning (debug.oculus.* setprop-Werte)
    # WICHTIG: Diese Properties sind NICHT persistent - nach jedem Reboot
    # des Headsets sind sie zurückgesetzt. Das ist normales Android-Verhalten
    # für Debug-Properties, kein Bug hier im Tool.
    # ------------------------------------------------------------------

    def set_prop(self, prop_name: str, value) -> str:
        """Setzt eine setprop-Property und gibt die rohe adb-Ausgabe zurück."""
        return self.shell(f"setprop {prop_name} {value}")

    def get_texture_resolution(self) -> tuple[int | None, int | None]:
        w = self.get_prop("debug.oculus.textureWidth")
        h = self.get_prop("debug.oculus.textureHeight")
        w_val = int(w) if w.isdigit() else None
        h_val = int(h) if h.isdigit() else None
        return w_val, h_val

    def set_texture_resolution(self, width: int, height: int):
        self.set_prop("debug.oculus.textureWidth", width)
        self.set_prop("debug.oculus.textureHeight", height)

    def get_refresh_rate(self) -> int | None:
        val = self.get_prop("debug.oculus.refreshRate")
        return int(val) if val.isdigit() else None

    def set_refresh_rate(self, hz: int):
        self.set_prop("debug.oculus.refreshRate", hz)

    def get_cpu_level(self) -> int | None:
        val = self.get_prop("debug.oculus.cpulevel")
        return int(val) if val.isdigit() else None

    def set_cpu_level(self, level: int):
        self.set_prop("debug.oculus.cpulevel", level)

    def get_gpu_level(self) -> int | None:
        val = self.get_prop("debug.oculus.gpulevel")
        return int(val) if val.isdigit() else None

    def set_gpu_level(self, level: int):
        self.set_prop("debug.oculus.gpulevel", level)

    def get_foveation_level(self) -> int | None:
        val = self.get_prop("debug.oculus.foveation.level")
        return int(val) if val.isdigit() else None

    def set_foveation_level(self, level: int):
        self.set_prop("debug.oculus.foveation.level", level)

    def get_foveation_dynamic(self) -> bool | None:
        val = self.get_prop("debug.oculus.foveation.dynamic")
        if val == "1":
            return True
        if val == "0":
            return False
        return None

    def set_foveation_dynamic(self, enabled: bool):
        self.set_prop("debug.oculus.foveation.dynamic", 1 if enabled else 0)

    def get_tuning_state(self) -> dict:
        """Liest den aktuellen Stand ALLER Tuning-Properties auf einmal.
        Jedes Feld einzeln abgesichert, gleiches Prinzip wie get_device_info()."""
        state = {
            "texture_width": None,
            "texture_height": None,
            "refresh_rate": None,
            "cpu_level": None,
            "gpu_level": None,
            "foveation_level": None,
            "foveation_dynamic": None,
        }
        try:
            state["texture_width"], state["texture_height"] = self.get_texture_resolution()
        except AdbError:
            pass
        try:
            state["refresh_rate"] = self.get_refresh_rate()
        except AdbError:
            pass
        try:
            state["cpu_level"] = self.get_cpu_level()
        except AdbError:
            pass
        try:
            state["gpu_level"] = self.get_gpu_level()
        except AdbError:
            pass
        try:
            state["foveation_level"] = self.get_foveation_level()
        except AdbError:
            pass
        try:
            state["foveation_dynamic"] = self.get_foveation_dynamic()
        except AdbError:
            pass
        return state
