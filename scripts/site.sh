#!/bin/bash
# Shows the project page on this Mac: http://localhost:4322/lyridoodle/
# Files in private/site come first, so a draft can be looked at in place.
cd "$(dirname "$0")/.." && exec python3 - "${1:-4322}" <<'PY'
import http.server, os, sys
class Page(http.server.SimpleHTTPRequestHandler):
    def translate_path(self, path):
        path = path.split("?")[0].split("#")[0]
        path = path.removeprefix("/lyridoodle")
        clean = os.path.normpath("/" + path).lstrip("/")
        if path.endswith("/") or not clean: clean = os.path.join(clean, "index.html")
        for folder in ("private/site", "docs"):
            file = os.path.join(os.getcwd(), folder, clean)
            if os.path.isfile(file): return file
        return os.path.join(os.getcwd(), "docs", clean)
    def end_headers(self):
        self.send_header("Cache-Control", "no-cache")
        super().end_headers()
    def log_message(self, *_): pass
class Server(http.server.ThreadingHTTPServer): request_queue_size = 128
port = int(sys.argv[1])
print(f"http://localhost:{port}/lyridoodle/", flush=True)
Server(("127.0.0.1", port), Page).serve_forever()
PY
