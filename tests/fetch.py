"""Checks backend/fetch.py against a server of its own: python3 tests/fetch.py"""
import http.server, os, shutil, sys, tempfile, threading
T = tempfile.mkdtemp(dir=os.path.expanduser("~/.cache"))
os.environ["TILE_HOME_FILES"] = T; os.environ["LC_ALL"] = "ja_JP.UTF-8"
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "backend"))
import fetch as W, files as F
PNG = b"\x89PNG\r\n\x1a\n" + b"0" * 5000


class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass

    def do_GET(self):
        p = self.path.split("?")[0]
        if p in ("/no", "/gone"):
            return self.send_error(403 if p == "/no" else 404)
        if p in ("/away", "/hop"):
            self.send_response(302); self.send_header("Location", "file:///etc/passwd" if p == "/away" else "/cat.png"); return self.end_headers()
        self.send_response(200)
        self.send_header("Content-Type", "text/html" if p == "/page" else "image/png")
        size = {"/short.png": 9000, "/huge.png": 10 ** 12}.get(p, len(PNG))
        self.send_header("Content-Length", str(size))
        if p == "/sly":
            self.send_header("Content-Disposition", 'attachment; filename="../../.config/evil.desktop"')
        self.end_headers(); self.wfile.write(PNG)


S = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H); threading.Thread(target=S.serve_forever, daemon=True).start()
U = f"http://127.0.0.1:{S.server_port}"
D = F.user_dir("DOWNLOAD", W.lang.t("ダウンロード")); bad = 0
def ok(n, c):
    global bad; bad += not c; print("ok  " if c else "FAIL", n)
def get(p): return F.many("fetch", {"urls": [p if ":" in p else U + p]})
def name(p): r = get(p); return os.path.relpath(r["paths"][0], D) if r["ok"] else r["error"]
ok("saved whole", name("/cat.png") == "cat.png" and open(D + "/cat.png", "rb").read() == PNG)
ok("a taken name is left alone", name("/cat.png") == "cat (2).png")
ok("Japanese name", name("/%E7%8C%AB.png?x=1") == "猫.png" and name("/犬.png") == "犬.png")
ok("ending from the type", name("/image.php") == "image.php.png" and name("/") == "画像.png")
ok("no way out of the folder", name("/sly") == "evil.desktop.png")
ok("follows on the web only", name("/hop") == "cat (3).png" and not get("/away")["ok"])
n = len(os.listdir(D))
for what, p in (("a page", "/page"), ("refused", "/no"), ("not there", "/gone"), ("cut short", "/short.png"), ("too large", "/huge.png"),
                ("a local file", "file:///etc/passwd"), ("nobody there", "http://127.0.0.1:1/x.png"), ("nonsense", "http://[x")):
    r = get(p); ok(f"{what}: {r['error']}", not r["ok"] and r["error"])
ok("and nothing left lying about", len(os.listdir(D)) == n)
r = F.many("fetch", {"urls": [U + "/no", U + "/cat.png"]}); ok("one of two", r["ok"] and len(r["paths"]) == 1 and r["failed"] == 1)
shutil.rmtree(T)
print("all good" if not bad else f"{bad} bad"); sys.exit(bool(bad))
