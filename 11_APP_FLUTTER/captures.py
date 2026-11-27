"""Projet 05 - Captures d'écran de l'application mobile, à partir de sa version web.

Usage (depuis 11_APP_FLUTTER, après `flutter build web`) :  python captures.py
Sert build/web sur un port local, ouvre chaque écran dans Chrome ou Edge sans fenêtre (format téléphone)
et enregistre screenshots/*.png. Les paramètres ?role=...&tab=...&still=1 ouvrent directement un écran, animations figées.
"""
import functools
import http.server
import shutil
import subprocess
import sys
import threading
from pathlib import Path

HERE = Path(__file__).resolve().parent
WEB = HERE / "build" / "web"
OUT = HERE / "screenshots"
PORT = 8765
SCREENS = [("app_0_connexion", "", 930), ("app_1_tableau", "role=data&tab=0", 2900), ("app_2_qualite", "role=analyste&tab=1", 2300),
           ("app_3_regles", "role=data&tab=2", 930), ("app_4_tracabilite", "role=data&tab=3", 1250), ("app_5_tableau_sombre", "role=direction&tab=0&theme=dark", 930)]


def browser():
    for p in (r"C:\Program Files\Google\Chrome\Application\chrome.exe", r"C:\Program Files (x86)\Google\Chrome\Application\chrome.exe",
              r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe", r"C:\Program Files\Microsoft\Edge\Application\msedge.exe"):
        if Path(p).exists():
            return p
    return shutil.which("chrome") or shutil.which("google-chrome") or shutil.which("msedge") or shutil.which("chromium")


def main():
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    exe = browser()
    if not WEB.exists() or not exe:
        sys.exit("Il faut d'abord `flutter build web`, et Chrome ou Edge installé.")
    class Quiet(http.server.SimpleHTTPRequestHandler):
        def log_message(self, *args):      # pas de journal des requêtes dans la console
            pass

    handler = functools.partial(Quiet, directory=str(WEB))
    server = http.server.ThreadingHTTPServer(("127.0.0.1", PORT), handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    OUT.mkdir(exist_ok=True)
    for name, query, height in SCREENS:
        png = OUT / f"{name}.png"
        url = f"http://127.0.0.1:{PORT}/?still=1" + ("&" + query if query else "")
        subprocess.run([exe, "--headless=new", "--hide-scrollbars", f"--window-size=500,{height}", "--force-device-scale-factor=2",
                        "--virtual-time-budget=15000", f"--screenshot={png}", url], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=180)
        print("screenshots/" + png.name)
    server.shutdown()


if __name__ == "__main__":
    main()
