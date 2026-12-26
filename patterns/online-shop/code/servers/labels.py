"""The old label program, as a small stand-in: POST /labels with {"order": "...", "address": "..."} writes a label into the shared folder."""

import json
import os
import re
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

FOLDER = Path(os.environ.get("LABELS_FOLDER", "/labels"))


class Labels(BaseHTTPRequestHandler):
    def do_POST(self):
        try:
            label = json.loads(self.rfile.read(int(self.headers.get("content-length", 0))))
            order = label["order"]
            address = label["address"]
        except (ValueError, KeyError, TypeError):
            return self.answer(400)
        # The name of the file comes from outside, so only harmless letters may be in it.
        if not re.fullmatch(r"[A-Za-z0-9-]{1,64}", str(order)):
            return self.answer(400)
        (FOLDER / f"{order}.txt").write_text(f"{order}\n{address}\n")
        self.answer(201)

    def do_GET(self):
        self.answer(200 if self.path == "/health" else 404)

    def answer(self, status):
        self.send_response(status)
        self.end_headers()


if __name__ == "__main__":
    ThreadingHTTPServer(("", int(os.environ.get("PORT", "9100"))), Labels).serve_forever()
