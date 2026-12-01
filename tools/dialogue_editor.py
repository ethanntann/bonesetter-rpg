"""Serves the game's text editors on this computer only, so the pages can read and write the game's
files themselves (a web page opened straight from disk isn't allowed to):
  the patient dialogue editor (data/patient_lines.json): "Edit dialogue.bat"
  the tutorial editor (data/tutorial_text.json): "Edit tutorial.bat" (or --tutorial)
It opens the editor in your browser. Close the window, or press Ctrl+C, when you're done."""
import json
import os
import sys
import threading
import webbrowser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HERE = os.path.dirname(os.path.abspath(__file__))
PAGE = os.path.join(HERE, "dialogue_editor.html")
LINES = os.path.normpath(os.path.join(HERE, "..", "data", "patient_lines.json"))
TUTORIAL_PAGE = os.path.join(HERE, "tutorial_editor.html")
TUTORIAL = os.path.normpath(os.path.join(HERE, "..", "data", "tutorial_text.json"))


def _texts(v):
    return isinstance(v, str)


def same_layout(d):
    """the tutorial's words from a page that knows its steps as they are now: the same steps and parts as the
    file (a page left open from before they changed would bring back steps that are gone, and lose new ones)"""
    try:
        now = json.load(open(TUTORIAL, encoding="utf-8"))
    except (OSError, ValueError):
        return True
    return set(d["steps"]) == set(now["steps"]) and len(d["parts"]) == len(now["parts"]) and len(d["between"]) == len(now["between"])


def tutorial_ok(d):
    """the tutorial's words, shaped as the game reads them"""
    try:
        return (isinstance(d, dict) and _texts(d["master"]) and _texts(d["done_heading"]) and _texts(d["ready_heading"])
                and isinstance(d["parts"], list) and len(d["parts"]) >= 1 and all(map(_texts, d["parts"]))
                and isinstance(d["between"], list) and all(map(_texts, d["between"]))
                and isinstance(d["steps"], dict) and all(isinstance(v, dict) and all(_texts(v.get(k)) for k in ("bar", "title", "pause")) for v in d["steps"].values())
                and isinstance(d["hints"], dict) and all(map(_texts, d["hints"].values()))
                and isinstance(d["dead"], dict) and all(map(_texts, d["dead"].values())))
    except (KeyError, TypeError):
        return False
PORT = 8765
MOST = 1_000_000                         # the largest file it will accept (bytes)


class Editor(BaseHTTPRequestHandler):
    def _send(self, code, body, kind):
        self.send_response(code)
        self.send_header("Content-Type", kind + "; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        path = self.path.split("?")[0]
        if path in ("/", "/dialogue_editor.html"):
            self._send(200, open(PAGE, "rb").read(), "text/html")
        elif path == "/lines":
            self._send(200, open(LINES, "rb").read(), "application/json")
        elif path in ("/tutorial", "/tutorial_editor.html"):
            self._send(200, open(TUTORIAL_PAGE, "rb").read(), "text/html")
        elif path == "/tutorial-text":
            self._send(200, open(TUTORIAL, "rb").read(), "application/json")
        else:
            self._send(404, b"not found", "text/plain")

    def do_PUT(self):
        if self.path not in ("/lines", "/tutorial-text"):
            self._send(404, b"not found", "text/plain")
            return
        tutorial = self.path == "/tutorial-text"
        if self.headers.get("X-Dialogue-Editor") != "1":     # (only this page's own Save: a header another site can't send without asking)
            self._send(403, b"not from the editor", "text/plain")
            return
        size = int(self.headers.get("Content-Length", "0"))
        if size <= 0 or size > MOST:
            self._send(400, b"too large or empty", "text/plain")
            return
        try:
            data = json.loads(self.rfile.read(size).decode("utf-8"))
            ok = tutorial_ok(data) if tutorial else isinstance(data, dict) and data and all(
                isinstance(v, list) and v and all(isinstance(t, str) for t in v) for v in data.values())
        except (ValueError, UnicodeDecodeError):
            ok = False
        if not ok:
            self._send(400, b"not the tutorial's words" if tutorial else b"not a set of lines", "text/plain")
            return
        if tutorial and not same_layout(data):
            self._send(409, "this editor page is out of date (the tutorial's steps have changed): reload the page, and your changes come with it".encode("utf-8"), "text/plain")
            return
        target = TUTORIAL if tutorial else LINES
        with open(target + ".tmp", "w", encoding="utf-8", newline="\n") as f:
            f.write(json.dumps(data, ensure_ascii=False, indent="\t") + "\n")
        os.replace(target + ".tmp", target)                     # (written whole, then swapped in: never half a file)
        self._send(200, b"saved", "text/plain")

    def log_message(self, *args):
        pass


def main():
    page = "tutorial" if "--tutorial" in sys.argv else ""
    url = "http://127.0.0.1:%d/%s" % (PORT, page)
    try:
        server = ThreadingHTTPServer(("127.0.0.1", PORT), Editor)
    except OSError:
        print("The editor is already running: opening it.")
        webbrowser.open(url)
        return
    print("Patient dialogue: http://127.0.0.1:%d/   Tutorial: http://127.0.0.1:%d/tutorial" % (PORT, PORT))
    print("Leave this window open while you write. Close it when you're done.")
    if "--no-browser" not in sys.argv:
        threading.Timer(0.4, lambda: webbrowser.open(url)).start()
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
