"""Stand-in for the program of the back office: the shop sends each order here to be packed."""

import json
import os
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


class Office(BaseHTTPRequestHandler):
    def do_POST(self):
        try:
            order = json.loads(self.rfile.read(int(self.headers.get("content-length", 0))))["order"]
        except (ValueError, KeyError, TypeError):
            return self.answer(400)
        print(json.dumps({"to_pack": str(order)}), flush=True)
        self.answer(202)

    def do_GET(self):
        self.answer(200 if self.path == "/health" else 404)

    def answer(self, status):
        self.send_response(status)
        self.end_headers()


ThreadingHTTPServer(("", int(os.environ["PORT"])), Office).serve_forever()
