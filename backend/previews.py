"""First looks at documents, songs and 3D models for the thumbnails."""
import array
import csv
import io
import os
import re
import struct
import subprocess
import xml.etree.ElementTree as ET
import zipfile

LIMIT = 40_000_000      # bytes of one part of a document that are still read


def save(pb, out):
    pb.savev(out, "jpeg", ["quality"], ["90"])


def from_bytes(data, out, w, h):
    import gi
    gi.require_version("GdkPixbuf", "2.0")
    from gi.repository import GdkPixbuf
    ld = GdkPixbuf.PixbufLoader()
    ld.write(data)
    ld.close()
    pb = ld.get_pixbuf()
    if pb.get_height() > pb.get_width() * 1.2:          # a page: its top says more than its middle
        pb = pb.new_subpixbuf(0, 0, pb.get_width(), pb.get_width() * h // w)
    k = min(1.0, w / pb.get_width(), h / pb.get_height())
    pb = pb.scale_simple(max(1, round(pb.get_width() * k)), max(1, round(pb.get_height() * k)), GdkPixbuf.InterpType.BILINEAR)
    if pb.get_has_alpha():
        pb = pb.composite_color_simple(pb.get_width(), pb.get_height(), GdkPixbuf.InterpType.NEAREST, 255, 16, 0xFFFFFF, 0xFFFFFF)
    save(pb, out)
    return True


def page(w, h, paint, out):
    import cairo
    import gi
    gi.require_version("Gdk", "3.0")
    gi.require_version("GdkPixbuf", "2.0")
    from gi.repository import GdkPixbuf, GLib
    s = cairo.ImageSurface(cairo.FORMAT_RGB24, w, h)
    c = cairo.Context(s)
    c.set_source_rgb(1, 1, 1)
    c.paint()
    paint(c)
    s.flush()
    b = io.BytesIO()
    s.write_to_png(b)
    return from_bytes(b.getvalue(), out, w, h)


def say(c, text, x, y, width, size, bold=False, colour=(0.13, 0.13, 0.15), lines=0):
    """Draws and returns the height used."""
    import gi
    gi.require_version("Pango", "1.0")
    gi.require_version("PangoCairo", "1.0")
    from gi.repository import Pango, PangoCairo
    lay = PangoCairo.create_layout(c)
    d = Pango.FontDescription("LINE Seed JP, Noto Sans CJK JP, Sans")
    d.set_absolute_size(size * Pango.SCALE)
    if bold:
        d.set_weight(Pango.Weight.BOLD)
    lay.set_font_description(d)
    lay.set_width(int(width * Pango.SCALE))
    lay.set_wrap(Pango.WrapMode.WORD_CHAR)
    if lines:
        lay.set_height(-lines)
        lay.set_ellipsize(Pango.EllipsizeMode.END)
    lay.set_text(text, -1)
    c.set_source_rgb(*colour)
    c.move_to(x, y)
    PangoCairo.show_layout(c, lay)
    return lay.get_pixel_size()[1]


def text_page(paras, out, w, h):
    """[(size, bold, text)] from the top."""
    def paint(c):
        y = 26
        for size, bold, t in paras:
            if y > h:
                break
            y += say(c, t, 30, y, w - 60, size, bold) + size * 0.45
    return bool(paras) and page(w, h, paint, out)


def note(path, out, w, h):
    with open(path, encoding="utf-8", errors="replace") as f:
        lines = f.read(20000).splitlines()
    if lines and lines[0].strip() == "---":       # front matter
        end = next((i for i, x in enumerate(lines[1:], 1) if x.strip() == "---"), 0)
        lines = lines[end + 1:]
    res = []
    for x in lines:
        x = x.rstrip()
        if not x.strip() or x.startswith("```"):
            continue
        m = re.match(r"(#+)\s+(.*)", x)
        x = m.group(2) if m else re.sub(r"^(\s*)[-*+]\s+(\[.\]\s*)?", r"\1• ", x)
        x = re.sub(r"!?\[+([^\]]*)\]+(\([^)]*\))?|[*_`]{1,3}", lambda q: q.group(1) or "", x)
        res.append(({1: 38, 2: 31}.get(len(m.group(1)), 26) if m else 23, bool(m), x))
        if len(res) > 24:
            break
    return text_page(res, out, w, h)


def table(rows, out, w, h):
    rows = [r[:6] for r in rows[:14]]
    if not any(any(r) for r in rows):
        return False
    n = max(len(r) for r in rows)
    cw, ch = w / max(n, 3), 40

    def paint(c):
        c.set_source_rgb(0.90, 0.95, 0.91)
        c.rectangle(0, 0, w, ch)
        c.fill()
        c.set_source_rgb(0.82, 0.83, 0.85)
        c.set_line_width(1)
        for i in range(1, h // ch + 1):
            c.move_to(0, i * ch + 0.5)
            c.line_to(w, i * ch + 0.5)
        for i in range(1, max(n, 3)):
            c.move_to(round(i * cw) + 0.5, 0)
            c.line_to(round(i * cw) + 0.5, h)
        c.stroke()
        for y, r in enumerate(rows):
            for x, t in enumerate(r):
                if t:
                    say(c, t, x * cw + 7, y * ch + 6, cw - 12, 21, y == 0, lines=1)
    return page(w, h, paint, out)


def part(z, name):
    if z.getinfo(name).file_size > LIMIT:
        raise ValueError("too big")
    return z.read(name)


def tag(e):
    return e.tag.rsplit("}", 1)[-1]


def words(e):
    return "".join(x.text or "" for x in e.iter() if tag(x) == "t")


def office(kind, path, out, w, h):
    with zipfile.ZipFile(path) as z:
        names = z.namelist()
        for n in ("docProps/thumbnail.jpeg", "docProps/thumbnail.png", "Thumbnails/thumbnail.png", "Thumbnails/thumbnail.jpg"):
            if n in names:
                try:
                    return from_bytes(part(z, n), out, w, h)
                except Exception:
                    break
        if "word/document.xml" in names:
            res = []
            for p in ET.fromstring(part(z, "word/document.xml")).iter():
                if tag(p) == "p" and words(p).strip():
                    style = next((v for s in p.iter() if tag(s) == "pStyle" for v in s.attrib.values()), "")
                    big = "1" in style or "Title" in style
                    res.append((36 if big else 23, big or "Heading" in style, words(p)))
                    if len(res) > 20:
                        break
            return text_page(res, out, w, h)
        if "ppt/presentation.xml" in names:
            slide = min((n for n in names if re.fullmatch(r"ppt/slides/slide\d+\.xml", n)), key=lambda n: int(re.search(r"\d+", n).group()))
            res = [words(p) for p in ET.fromstring(part(z, slide)).iter() if tag(p) == "p" and words(p).strip()][:9]
            return text_page([(42 if i == 0 else 26, i == 0, t) for i, t in enumerate(res)], out, w, h)
        if "xl/workbook.xml" in names:
            shared = []
            if "xl/sharedStrings.xml" in names:
                shared = [words(s) for s in ET.fromstring(part(z, "xl/sharedStrings.xml")) if tag(s) == "si"]
            sheet = min((n for n in names if re.fullmatch(r"xl/worksheets/sheet\d+\.xml", n)), key=lambda n: int(re.search(r"\d+", n).group()))
            rows = []
            for r in ET.fromstring(part(z, sheet)).iter():
                if tag(r) != "row":
                    continue
                row = []
                for c in r:
                    m = re.match(r"([A-Z]+)", c.get("r", ""))
                    if m:
                        col = 0
                        for ch in m.group(1):
                            col = col * 26 + ord(ch) - 64
                        if col > 6:
                            break
                        row += [""] * (col - 1 - len(row))
                    v = next((x.text or "" for x in c if tag(x) == "v"), "")
                    row.append(shared[int(v)] if c.get("t") == "s" and v else (words(c) if c.get("t") == "inlineStr" else v))
                rows.append(row)
                if len(rows) > 14:
                    break
            return table(rows, out, w, h)
        if "content.xml" in names:            # OpenDocument without its own picture
            root = ET.fromstring(part(z, "content.xml"))
            if kind == "sheet":
                rows = [["".join(c.itertext()) for c in r if tag(c) == "table-cell"] for r in root.iter() if tag(r) == "table-row"]
                return table(rows, out, w, h)
            res = [(tag(p) == "h", "".join(p.itertext())) for p in root.iter() if tag(p) in ("p", "h")]
            return text_page([(34 if b else 23, b, t) for b, t in res if t.strip()][:20], out, w, h)
    return False


def blend(path, out, w, h):
    """Blender keeps a small picture of the scene at the start of its files."""
    with open(path, "rb") as f:
        head = f.read(4)
        f.seek(0)
        if head[:2] == b"\x1f\x8b":
            import gzip
            f = gzip.open(f)
        elif head == b"\x28\xb5\x2f\xfd":
            from compression import zstd
            f = zstd.open(f)
        h0 = f.read(12)
        if h0[:7] != b"BLENDER":
            return False
        new = h0[7:9].isdigit() and h0[7:9] == b"17"      # 5.0 and later: longer header, 64 bit sizes
        if new:
            f.read(5)
        wide = 8 if new or h0[7:8] == b"-" else 4
        for _ in range(8):
            code = f.read(4)
            if new:
                b = f.read(28)
                size = struct.unpack("<q", b[12:20])[0]
            else:
                b = f.read(12 + wide)
                size = struct.unpack("<i", b[:4])[0]
            if code == b"TEST":
                pw, ph = struct.unpack("<ii", f.read(8))
                raw = f.read(pw * ph * 4)
                rows = [raw[i * pw * 4:(i + 1) * pw * 4] for i in range(ph)][::-1]
                r = subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgba", "-s", f"{pw}x{ph}", "-i", "-",
                                    "-frames:v", "1", "-f", "mjpeg", out], input=b"".join(rows))
                return r.returncode == 0
            if code in (b"ENDB", b"") or size < 0:
                return False
            f.read(size)
    return False


def draw(kind, path, out, w, h):
    low = path.lower()
    if kind == "pdf":
        subprocess.run(["pdftoppm", "-jpeg", "-f", "1", "-singlefile", "-scale-to-x", str(w), "-scale-to-y", "-1",
                        "-x", "0", "-y", "0", "-W", str(w), "-H", str(h), path, out],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=20, check=True)
        os.replace(out + ".jpg", out)
        return True
    if kind == "note":
        return note(path, out, w, h)
    if low.endswith(".csv"):
        raw = open(path, "rb").read(60000)
        try:
            t = raw.decode("utf-8-sig", errors="strict" if len(raw) < 60000 else "ignore")
        except UnicodeDecodeError:
            t = raw.decode("cp932", errors="replace")
        return table(list(csv.reader(io.StringIO(t)))[:14], out, w, h)
    if kind in ("doc", "sheet", "slides"):
        return zipfile.is_zipfile(path) and office(kind, path, out, w, h)
    if kind == "audio":
        r = subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-y", "-i", path, "-an", "-map", "0:v:0", "-frames:v", "1",
                            "-vf", f"scale={w}:-2", "-f", "mjpeg", out], stderr=subprocess.DEVNULL, timeout=20)
        return r.returncode == 0 and os.path.getsize(out) > 0
    if low.endswith(".blend"):
        return blend(path, out, w, h)
    if low.endswith(".3mf"):
        with zipfile.ZipFile(path) as z:
            n = next((n for n in z.namelist() if n.lower().endswith(".png")), "")
            return bool(n) and from_bytes(part(z, n), out, w, h)
    return False


# --- 3D: Tile Home draws them. It reads glb, gltf and fbx itself; the others become plain triangles here.

def model(path, base):
    if os.path.getsize(path) > 300_000_000:
        return ""
    if path.lower().endswith((".glb", ".gltf", ".fbx")):
        return "3d:" + base + ".jpg:" + path
    try:
        tri = {"obj": obj, "stl": stl, "ply": ply}[path.lower().rsplit(".", 1)[1]](path)
        if not tri:
            return ""
        nor = array.array("f")
        for i in range(0, len(tri), 9):
            ax, ay, az, bx, by, bz, cx, cy, cz = tri[i:i + 9]
            ux, uy, uz, vx, vy, vz = bx - ax, by - ay, bz - az, cx - ax, cy - ay, cz - az
            x, y, z = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
            n = (x * x + y * y + z * z) ** 0.5 or 1.0
            nor.extend((x / n, y / n, z / n) * 3)
        with open(base + ".tri", "wb") as f:
            f.write(tri.tobytes() + nor.tobytes())
        return "3d:" + base + ".jpg:" + base + ".tri"
    except Exception:
        return ""


MOST = 600_000          # triangles


def fan(points, face, tri):
    for i in range(1, len(face) - 1):
        for k in (face[0], face[i], face[i + 1]):
            tri.extend(points[k])


def obj(path):
    points, tri = [], array.array("f")
    with open(path, errors="replace") as f:
        for line in f:
            if line.startswith("v "):
                points.append(tuple(float(x) for x in line.split()[1:4]))
            elif line.startswith("f "):
                ids = [int(x.split("/")[0]) for x in line.split()[1:]]
                fan(points, [i - 1 if i > 0 else len(points) + i for i in ids], tri)
                if len(tri) > MOST * 9:
                    break
    return tri


def turn(tri):
    """Printing formats have Z up."""
    for i in range(0, len(tri), 3):
        tri[i + 1], tri[i + 2] = tri[i + 2], -tri[i + 1]
    return tri


def stl(path):
    data = open(path, "rb").read()
    tri = array.array("f")
    n = struct.unpack("<I", data[80:84])[0] if len(data) > 84 else 0
    if len(data) == 84 + n * 50 and n:
        for i in range(min(n, MOST)):
            tri.frombytes(data[84 + i * 50 + 12:84 + i * 50 + 48])
    else:
        for m in re.finditer(rb"vertex\s+(\S+)\s+(\S+)\s+(\S+)", data):
            tri.extend(float(x) for x in m.groups())
    return turn(tri)


def ply(path):
    kinds = {"char": "b", "int8": "b", "uchar": "B", "uint8": "B", "short": "h", "int16": "h", "ushort": "H", "uint16": "H",
             "int": "i", "int32": "i", "uint": "I", "uint32": "I", "float": "f", "float32": "f", "double": "d", "float64": "d"}
    with open(path, "rb") as f:
        parts, form = [], ""
        while True:
            x = f.readline().decode("ascii", "replace").split()
            if not x or x[0] == "end_header":
                break
            if x[0] == "format":
                form = x[1]
            elif x[0] == "element":
                parts.append([x[1], int(x[2]), []])
            elif x[0] == "property":
                parts[-1][2].append(x[1:])
        points, tri = [], array.array("f")
        end = ">" if "big" in form else "<"
        for name, count, props in parts:
            names = [p[-1] for p in props]
            for _ in range(count):
                if form == "ascii":
                    v = f.readline().split()
                    row = v if props and props[0][0] != "list" else [v[1:1 + int(v[0])]]
                elif any(p[0] == "list" for p in props):
                    row = []
                    for p in props:
                        if p[0] == "list":
                            c = struct.unpack(end + kinds[p[1]], f.read(struct.calcsize(kinds[p[1]])))[0]
                            row.append(struct.unpack(f"{end}{c}{kinds[p[2]]}", f.read(c * struct.calcsize(kinds[p[2]]))))
                        else:
                            row.append(struct.unpack(end + kinds[p[0]], f.read(struct.calcsize(kinds[p[0]])))[0])
                else:
                    form_ = end + "".join(kinds[p[0]] for p in props)
                    row = struct.unpack(form_, f.read(struct.calcsize(form_)))
                if name == "vertex":
                    points.append(tuple(float(row[names.index(a)]) for a in "xyz"))
                elif name == "face":
                    fan(points, [int(x) for x in next(r for r in row if isinstance(r, (list, tuple)))], tri)
                    if len(tri) > MOST * 9:
                        return turn(tri)
    return turn(tri)
