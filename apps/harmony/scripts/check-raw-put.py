import hashlib
from http.server import BaseHTTPRequestHandler, HTTPServer

expected = hashlib.sha256(bytes(range(256)) * 256 + b"\0").digest()


class Probe(BaseHTTPRequestHandler):
    def do_PUT(self):
        length = int(self.headers.get("Content-Length", "0"))
        valid = (self.path == "/upload" and length == 65537
                 and self.headers.get("Content-Type") == "image/png"
                 and self.headers.get("x-oss-object-acl") == "private"
                 and hashlib.sha256(self.rfile.read(length)).digest() == expected)
        self.send_response(200 if valid else 400)
        self.send_header("Content-Length", "0")
        self.end_headers()


if __name__ == "__main__":
    HTTPServer(("127.0.0.1", 18326), Probe).serve_forever()
