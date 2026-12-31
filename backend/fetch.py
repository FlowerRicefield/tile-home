"""Pictures and files dragged out of a browser: it only hands over their address, so they are saved to the downloads folder."""
import email.message
import http.client
import mimetypes
import os
import re
import shutil
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request

import files
import lang

LIMIT = 300 * 1000 * 1000        # bytes
SPARE = 300 * 1000 * 1000        # left free on the drive
LONGEST = 90                     # seconds for one file
SAFE = "/%:@!$&'()*+,;=~"


class Refused(Exception):
    pass


def opener():
    # Only the web: with urllib's usual handlers a redirect could lead elsewhere.
    o = urllib.request.OpenerDirector()
    for h in (urllib.request.ProxyHandler, urllib.request.HTTPHandler, urllib.request.HTTPSHandler, urllib.request.HTTPDefaultErrorHandler,
              urllib.request.HTTPRedirectHandler, urllib.request.HTTPErrorProcessor):
        o.add_handler(h())
    o.addheaders = [("User-Agent", "Mozilla/5.0 (X11; Linux x86_64) TileHome"), ("Accept", "image/*,*/*;q=0.8")]
    return o


def name_for(url, disposition, mime):
    """A safe name: what the server calls it, or the end of the address, with an ending that fits."""
    m = email.message.Message()
    m["Content-Disposition"] = disposition or "inline"
    name = m.get_filename() or urllib.parse.unquote(urllib.parse.urlsplit(url).path.rsplit("/", 1)[-1])
    name = re.sub(r"[\x00-\x1f\x7f]", "", name.replace("\\", "/").rsplit("/", 1)[-1]).strip().lstrip(".")
    stem, ext = os.path.splitext(name)
    want = {"image/jpeg": ".jpg", "image/webp": ".webp", "image/avif": ".avif"}.get(mime) or mimetypes.guess_extension(mime) or ""
    if not ext or (mime.startswith("image/") and files.kind_of(name) != "image"):
        stem, ext = name, want
    while len(stem.encode()) > 150:
        stem = stem[:-1]
    return (stem or lang.t("画像")) + ext[:20]


def save(url, folder):
    parts = urllib.parse.urlsplit(url)
    if parts.scheme not in ("http", "https"):
        raise Refused(lang.t("これは保存できません。ブラウザーで保存してから入れてください"))
    # Letters outside ASCII are fine in a browser, but not on the line.
    host = parts.netloc if parts.netloc.isascii() else parts.netloc.encode("idna").decode()
    url = urllib.parse.urlunsplit((parts.scheme, host, urllib.parse.quote(parts.path, safe=SAFE), urllib.parse.quote(parts.query, safe=SAFE + "?"), ""))
    end = time.monotonic() + LONGEST
    with opener().open(url, timeout=15) as r:
        mime = r.headers.get_content_type()
        if mime in ("text/html", "application/xhtml+xml"):
            raise Refused(lang.t("画像ではなく、ページへのリンクでした。画像を開いてから落としてください"))
        size = int(r.headers.get("Content-Length") or 0)
        if size > LIMIT:
            raise Refused(lang.t("大きすぎます。ブラウザーで保存してから入れてください"))
        if shutil.disk_usage(folder).free < size + SPARE:
            raise Refused(lang.t("空き容量が足りません"))
        fd, tmp = tempfile.mkstemp(prefix=".tile-home-", suffix=".part", dir=folder)
        try:
            got = 0
            with os.fdopen(fd, "wb") as f:
                while part := r.read(1 << 16):
                    got += len(part)
                    if got > LIMIT:
                        raise Refused(lang.t("大きすぎます。ブラウザーで保存してから入れてください"))
                    if time.monotonic() > end:
                        raise TimeoutError
                    f.write(part)
            if not got or (size and got != size):
                raise http.client.IncompleteRead(b"")
            os.chmod(tmp, 0o644)
            dst = files.free_name(folder, name_for(r.url, r.headers.get("Content-Disposition"), mime))
            os.rename(tmp, dst)
            return dst
        finally:
            if os.path.exists(tmp):
                os.remove(tmp)


def why(e):
    if isinstance(e, Refused):
        return str(e)
    if isinstance(e, urllib.error.HTTPError):
        if e.code in (401, 403):
            return lang.t("サイトに断られました。ブラウザーで保存してから入れてください")
        return lang.t("画像が見つかりませんでした。ブラウザーで保存してから入れてください")
    if isinstance(e, (urllib.error.URLError, TimeoutError, http.client.HTTPException, ConnectionError)):
        return lang.t("保存できませんでした。ネットワークを確かめてください")
    return files.why(e) if isinstance(e, OSError) else lang.t("これは保存できません。ブラウザーで保存してから入れてください")


def fetch(urls):
    folder = files.user_dir("DOWNLOAD", lang.t("ダウンロード"))
    paths, error = [], ""
    for u in urls[:50]:
        try:
            os.makedirs(folder, exist_ok=True)
            paths.append(save(u, folder))
        except (Refused, OSError, http.client.HTTPException, ValueError) as e:
            print("fetch:", repr(e), file=sys.stderr)
            error = error or why(e)
    return {"ok": bool(paths), "paths": paths, "failed": len(urls) - len(paths), "error": error}
