# -*- coding: utf-8 -*-
import xbmc
import xbmcaddon
import socketserver
import http.server

# ID des Add-ons dynamisch abrufen
ADDON = xbmcaddon.Addon()
ADDON_ID = ADDON.getAddonInfo('id')

class DemoProxyHandler(http.server.SimpleHTTPRequestHandler):
    """
    Ein minimaler HTTP-Handler. Er dient hier als Platzhalter für 
    Hintergrund-Netzwerkaktivitäten (wie z. B. einen lokalen Proxy oder Webserver).
    """
    def do_GET(self):
        self.send_response(200)
        self.send_header("Content-type", "text/html; charset=utf-8")
        self.end_headers()
        html = "<html><body><h1>Kodi LibreELEC Browser-Service Demo</h1><p>Der Hintergrunddienst läuft erfolgreich!</p></body></html>"
        self.wfile.write(html.encode('utf-8'))

    def log_message(self, format, *args):
        # Leitet Webserver-Logs direkt an das Kodi-Systemlog weiter
        xbmc.log(f"[{ADDON_ID} WebServer] " + (format % args), level=xbmc.LOGINFO)

class KodiServiceMonitor(xbmc.Monitor):
    """
    Der Monitor überwacht den Lebenszyklus von Kodi (z.B. Beenden oder Deaktivierung).
    """
    def __init__(self):
        super().__init__()
        self.shutdown_requested = False

    def onAbortRequested(self):
        # Wird aufgerufen, sobald Kodi signalisiert, dass das Add-on stoppen muss
        xbmc.log(f"[{ADDON_ID}] Beenden angefordert.", level=xbmc.LOGINFO)
        self.shutdown_requested = True

def run_service():
    xbmc.log(f"[{ADDON_ID}] Dienst gestartet.", level=xbmc.LOGINFO)
    
    monitor = KodiServiceMonitor()
    PORT = 8080
    
    # Ermöglicht schnellen Neustart des Add-ons ohne "Address already in use"-Fehler
    socketserver.TCPServer.allow_reuse_address = True
    
    try:
        with socketserver.TCPServer(("", PORT), DemoProxyHandler) as httpd:
            xbmc.log(f"[{ADDON_ID}] Demo-Webdienst läuft auf Port {PORT}", level=xbmc.LOGINFO)
            
            # Da serve_forever blockiert, nutzen wir ein kurzes Timeout.
            # So springt die Schleife jede Sekunde kurz heraus, um den Kodi-Status zu prüfen.
            httpd.timeout = 1.0
            
            while not monitor.shutdown_requested:
                httpd.handle_request()  # Verarbeitet eine Anfrage oder läuft ins Timeout
                
    except Exception as e:
        xbmc.log(f"[{ADDON_ID}] Fehler im Hintergrunddienst: {str(e)}", level=xbmc.LOGERROR)

    xbmc.log(f"[{ADDON_ID}] Dienst sauber beendet.", level=xbmc.LOGINFO)

if __name__ == '__main__':
    run_service()
