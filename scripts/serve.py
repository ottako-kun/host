#!/usr/bin/env python3
"""Local dev server for hosting .m3u8 HLS files with correct MIME types.

Usage:
    python3 scripts/serve.py [port]        # default port 8080

Serves the repository root. Critical detail: .m3u8 playlists MUST be served
as application/vnd.apple.mpegurl and .ts segments as video/mp2t, otherwise
browsers / players (hls.js, Safari native, VLC) will refuse to play them.
"""

import os
import sys
from http.server import ThreadingHTTPServer, SimpleHTTPRequestHandler

# Serve from the repo root regardless of where the script is invoked from.
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

HLS_MIME = {
    ".m3u8": "application/vnd.apple.mpegurl",
    ".ts":   "video/mp2t",
    ".m4s":  "video/iso.segment",
    ".mp4":  "video/mp4",
    ".m4a":  "audio/mp4",
    ".aac":  "audio/aac",
    ".vtt":  "text/vtt",
    ".srt":  "application/x-subrip",
}


class HLSRequestHandler(SimpleHTTPRequestHandler):
    extensions_map = {
        **SimpleHTTPRequestHandler.extensions_map,
        **HLS_MIME,
    }

    def end_headers(self):
        # Allow local test pages / hls.js demos on other origins to fetch streams.
        self.send_header("Access-Control-Allow-Origin", "*")
        # Disable caching during development so playlist updates show up instantly.
        self.send_header("Cache-Control", "no-store")
        super().end_headers()


def main():
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8080
    handler = lambda *a, **kw: HLSRequestHandler(*a, directory=ROOT, **kw)
    with ThreadingHTTPServer(("0.0.0.0", port), handler) as httpd:
        print(f"Serving HLS from {ROOT}")
        print(f"Try: http://localhost:{port}/stream/master.m3u8")
        httpd.serve_forever()


if __name__ == "__main__":
    main()
