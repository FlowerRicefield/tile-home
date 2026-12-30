mkdir -p $H/画像/旅行 $H/ドキュメント/設計 $H/音楽 $H/ビデオ $H/ダウンロード
ffm(){ ffmpeg -v error -y "$@"; }
for i in 1 2 3; do ffm -f lavfi -i "testsrc2=s=640x400:d=9" -ss $i -frames:v 1 $H/画像/旅行/海$i.jpg; done
ffm -f lavfi -i testsrc=d=2 $H/ビデオ/動画.mp4; ffm -f lavfi -i sine=d=1 $H/音楽/曲.mp3
ffm -f lavfi -i "color=orange:s=300x300" -frames:v 1 $T/cover.png; ffm -f lavfi -i sine=d=1 -i $T/cover.png -map 0 -map 1 -c:a libmp3lame -c:v mjpeg -disposition:v attached_pic $H/音楽/ジャケットつき.mp3
printf -- '---\ntag: x\n---\n# モンスター設計\n\n- [ ] **炎**の属性\n- 水の属性\n\n## 進化\n[[スライム]]は3段階で進化する。\n' > $H/ドキュメント/設計/設計メモ.md
printf '名前,HP,攻撃\nスライム,10,3\nドラゴン,300,80\n' > $H/ドキュメント/能力表.csv; echo no > $H/ドキュメント/除外.txt; echo no > $H/ドキュメント/除外.zip
printf 'v 0 0 0\nv 1 0 0\nv 1 1 0\nv 0 1 0\nv 0 0 1\nv 1 0 1\nv 1 1 1\nv 0 1 1\nf 1 4 3 2\nf 5 6 7 8\nf 1 2 6 5\nf 2 3 7 6\nf 3 4 8 7\nf 4 1 5 8\n' > $H/ダウンロード/箱.obj
/usr/bin/python3 - $H <<'E'
import sys, struct, json, math, zipfile, cairo
H = sys.argv[1]
s = cairo.PDFSurface(H + "/ドキュメント/企画書.pdf", 595, 842); c = cairo.Context(s); c.set_font_size(48); c.move_to(60, 120); c.show_text("Project Plan"); c.set_source_rgb(.2, .4, .9); c.rectangle(60, 180, 400, 200); c.fill(); s.finish()
# STL: a cone, and the same as GLB
n = 24; tris = []
for i in range(n):
    a, b = 2 * math.pi * i / n, 2 * math.pi * (i + 1) / n
    tris += [((math.cos(a), math.sin(a), 0), (math.cos(b), math.sin(b), 0), (0, 0, 2)), ((math.cos(b), math.sin(b), 0), (math.cos(a), math.sin(a), 0), (0, 0, 0))]
with open(H + "/ダウンロード/円すい.stl", "wb") as f:
    f.write(b"\0" * 80 + struct.pack("<I", len(tris)))
    for t in tris: f.write(struct.pack("<12fH", 0, 0, 0, *[x for p in t for x in p], 0))
pts = [(x, z, -y) for t in tris for x, y, z in t]; b = b"".join(struct.pack("<3f", *p) for p in pts)
j = json.dumps({"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0}], "materials": [{"pbrMetallicRoughness": {"baseColorFactor": [.9, .3, .2, 1], "metallicFactor": 0}}],
    "meshes": [{"primitives": [{"attributes": {"POSITION": 0}, "material": 0}]}], "accessors": [{"bufferView": 0, "componentType": 5126, "count": len(pts), "type": "VEC3", "min": [-1, 0, -1], "max": [1, 2, 1]}],
    "bufferViews": [{"buffer": 0, "byteLength": len(b)}], "buffers": [{"byteLength": len(b)}]}).encode(); j += b" " * (-len(j) % 4)
open(H + "/ダウンロード/赤い円すい.glb", "wb").write(struct.pack("<4sII", b"glTF", 2, 28 + len(j) + len(b)) + struct.pack("<I4s", len(j), b"JSON") + j + struct.pack("<I4s", len(b), b"BIN\0") + b)
W = "http://schemas.openxmlformats.org/"
with zipfile.ZipFile(H + "/ドキュメント/発表.pptx", "w") as z:
    z.writestr("ppt/presentation.xml", "<p/>"); z.writestr("ppt/slides/slide1.xml", f'<s xmlns:a="{W}a"><a:p><a:r><a:t>新作ゲームの発表</a:t></a:r></a:p><a:p><a:r><a:t>2027年 春</a:t></a:r></a:p></s>')
with zipfile.ZipFile(H + "/ドキュメント/予算.xlsx", "w") as z:
    z.writestr("xl/workbook.xml", "<w/>"); z.writestr("xl/sharedStrings.xml", "<sst><si><t>項目</t></si><si><t>金額</t></si><si><t>音楽</t></si></sst>")
    z.writestr("xl/worksheets/sheet1.xml", '<w><sheetData><row><c r="A1" t="s"><v>0</v></c><c r="C1" t="s"><v>1</v></c></row><row><c r="A2" t="s"><v>2</v></c><c r="C2"><v>50000</v></c></row></sheetData></w>')
with zipfile.ZipFile(H + "/ドキュメント/手紙.docx", "w") as z:
    z.writestr("word/document.xml", f'<d xmlns:w="{W}w"><w:p><w:pPr><w:pStyle w:val="Title"/></w:pPr><w:r><w:t>お知らせ</w:t></w:r></w:p><w:p><w:r><w:t>来月の予定についてお知らせします。</w:t></w:r></w:p></d>')
E
mkdir -p $H/プロジェクト; ffm -f lavfi -i "color=purple:s=300x200" -frames:v 1 $H/プロジェクト/離れた場所.png
TILE_HOME_FILES=$H /usr/bin/python3 - $H <<'E'
import sys; sys.path.insert(0, "backend"); import files as F; H = sys.argv[1]
F.label([H + "/ドキュメント/設計/設計メモ.md", H + "/ダウンロード/赤い円すい.glb", H + "/プロジェクト/離れた場所.png"], ["モンスター"], [], "P-001")
F.label([H + "/画像/旅行/海1.jpg"], ["旅行", "夏"], [], None)
print(sorted(e["name"] for e in F.gallery()["entries"]))
E
