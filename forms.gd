class_name Forms
# The panels of the files page that need more than a list of buttons.

static func panel(m, title: String, box: Vector2) -> Panel:
	m.show_overlay("Dialog")
	var p := Panel.new()
	var s := StyleBoxFlat.new()
	s.bg_color = m.col.bg
	s.set_corner_radius_all(32)
	p.add_theme_stylebox_override("panel", s)
	p.size = box
	m.overlay.add_child(p)
	var o: Control = m.overlay
	var place := func(): p.position = ((o.size - p.size) / 2).round()
	o.resized.connect(place)
	p.position = ((m.size - box) / 2).round()
	var l := words(m, title, Rect2(60, 36, box.x - 120, 50), 32, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	return p

static func words(m, t: String, r: Rect2, fs: int, strong := false) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", Item.BOLD if strong else Item.REG)
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", m.col.text if strong else m.col.sub)
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.position = r.position
	l.size = r.size
	return l

static func style(m, e: LineEdit) -> void:
	e.add_theme_font_size_override("font_size", 28)
	e.add_theme_color_override("font_color", m.col.text)
	e.add_theme_color_override("font_placeholder_color", m.col.sub)
	e.add_theme_color_override("caret_color", m.col.accent)
	for on in [false, true]:
		var s := StyleBoxFlat.new()
		s.bg_color = m.col.card
		s.border_color = m.col.accent if on else m.col.line
		s.set_border_width_all(4)
		s.set_corner_radius_all(18)
		s.content_margin_left = 24
		s.content_margin_right = 24
		s.draw_center = not on
		e.add_theme_stylebox_override("focus" if on else "normal", s)

static func field(m, p: Panel, r: Rect2, value: String, hint: String) -> LineEdit:
	var e := LineEdit.new()
	style(m, e)
	e.text = value
	e.placeholder_text = hint
	e.position = r.position
	e.size = r.size
	p.add_child(e)
	return e

static func button(m, p: Panel, r: Rect2, t: String, done: Callable, kind := "button") -> Item:
	var i := Item.new(m, kind, t)
	i.position = r.position
	i.size = r.size
	i.pressed.connect(done)
	p.add_child(i)
	return i

# --- many names at once

static func numbered(list: Array, stem: String, first: String) -> Array:
	var from := first.to_int() if first.is_valid_int() else 1
	var digits := maxi(first.length() if first.begins_with("0") else 1, str(from + list.size() - 1).length())
	var res := []
	for i in list.size():
		res.append("%s%s%s" % [stem, str(from + i).pad_zeros(digits), ending(list[i])])
	return res

static func ending(e: Dictionary) -> String:
	var dot: int = e.name.rfind(".")
	return e.name.substr(dot) if dot > 0 and e.kind != "folder" else ""

static func stem(e: Dictionary) -> String:
	return e.name.trim_suffix(ending(e))

static func new_names(mode: int, list: Array, a: String, b: String) -> Array:
	match mode:
		0: return numbered(list, a, b)
		1: return list.map(func(e): return (stem(e).replace(a, b) if a != "" else stem(e)) + ending(e))
	return list.map(func(e): return a + stem(e) + b + ending(e))

static func rename(m, list: Array, done: Callable) -> void:
	var MODES := [L.t("番号をつける"), L.t("文字を置きかえる"), L.t("文字を足す")]
	var NAMES := [[L.t("名前"), L.t("最初の番号")], [L.t("さがす文字"), L.t("置きかえる文字")], [L.t("前に足す"), L.t("後ろに足す")]]
	var p := panel(m, L.t("%d個の名前を変える") % list.size(), Vector2(1160, 780))
	var st := {mode = 0}
	var tabs: Array[Item] = []
	var heads := []
	var boxes: Array[LineEdit] = []
	for i in 2:
		var x := 60.0 + i * 530
		heads.append(words(m, "", Rect2(x, 196, 510, 34), 22))
		p.add_child(heads[i])
		boxes.append(field(m, p, Rect2(x, 234, 510, 76), "", ""))
	var lines := []
	for i in 5:
		lines.append(words(m, "", Rect2(80, 342 + i * 48, 1000, 44), 24))
		p.add_child(lines[i])
	var go := button(m, p, Rect2(600, 640, 500, 84), L.t("名前を変える"), func(): pass)
	button(m, p, Rect2(60, 640, 500, 84), L.t("やめる"), func(): m.close_overlay())
	var show := func():
		var n := new_names(st.mode, list, boxes[0].text, boxes[1].text)
		for i in 5:
			lines[i].text = ("%s   →   %s" % [list[i].name, n[i]]) if i < list.size() else ""
		if list.size() > 5:
			lines[4].text = L.t("ほか %d個") % (list.size() - 4)
	var pick := func(i: int):
		st.mode = i
		for k in 3:
			tabs[k].selected = k == i
			tabs[k].queue_redraw()
		for k in 2:
			heads[k].text = NAMES[i][k]
		var base := stem(list[0]).rstrip("0123456789")
		boxes[0].text = "" if i else (base + " " if base == stem(list[0]) else base)
		boxes[1].text = "1" if i == 0 else ""
		show.call()
	for i in 3:
		tabs.append(button(m, p, Rect2(60 + i * 350, 112, 340, 60), MODES[i], pick.bind(i), "tab"))
	var ok := func():
		var n := new_names(st.mode, list, boxes[0].text, boxes[1].text)
		var pairs := []
		for i in list.size():
			if n[i] != list[i].name:
				pairs.append([list[i].id, n[i]])
		m.close_overlay()
		if pairs.size():
			done.call(pairs)
	go.pressed.connect(ok)
	for b in boxes:
		b.text_changed.connect(func(_t): show.call())
		b.text_submitted.connect(func(_t): ok.call())
	pick.call(0)
	boxes[0].grab_focus()
	boxes[0].select_all()

# --- tags and project

static func split_tags(t: String) -> Array:
	var res := []
	for x in t.replace("、", ",").replace("，", ",").split(","):
		x = x.strip_edges().trim_prefix("#")
		if x != "" and not x in res:
			res.append(x)
	return res

static func split_more(t: String) -> Array:
	# "key: value"; one that is not comes back as it was typed, without ": ".
	return split_tags(t).map(func(x):
		var p: PackedStringArray = x.replace("：", ":").split(":", true, 1)
		return p[0].strip_edges() + ": " + p[1].strip_edges() if p.size() == 2 and p[0].strip_edges() != "" and p[1].strip_edges() != "" else x.replace(": ", ":"))

static func more_wrong(m, list: Array) -> bool:
	for x in list:
		if not ": " in x:
			m.toast(L.t("「%s」は「取引先: A社」のような形で書いてください") % x, "note")
			return true
	return false

static func more_button(m, p: Panel, y: float, done: Callable) -> void:
	# Whoever does not need it only ever sees this button.
	var w := L.wide(L.t("＋ ほかの属性"), 160, 48)
	button(m, p, Rect2(1100 - w, y, w, 46), L.t("＋ ほかの属性"), done, "tab")

static func label(m, list: Array, known: Dictionary, done: Callable, typed := {}) -> void:
	var common := func(k): return list[0].get(k, []).filter(func(t): return list.all(func(e): return t in e.get(k, [])))
	var had: Array = common.call("tags")
	var had_more: Array = common.call("more")
	var open: bool = typed.size() > 0 or known.get("more", []).size() > 0 or list.any(func(e): return e.has("more"))
	var w := 510.0 if open else 1040.0
	var project: String = L.t("、").join(list[0].get("projects", []))
	var mixed: bool = list.any(func(e): return e.get("projects", []) != list[0].get("projects", []))
	if mixed:
		project = ""
	var folders: bool = list.any(func(e): return e.kind == "folder")
	var h := 836.0 if folders else 760.0
	var p := panel(m, L.t("タグとプロジェクト（%s）") % (list[0].name if list.size() == 1 else L.t("%d個") % list.size()), Vector2(1160, h))
	p.add_child(words(m, L.t("タグ（「、」か「,」で区切る）"), Rect2(60, 108, w, 34), 22))
	var tags := field(m, p, Rect2(60, 146, w, 76), typed.get("tags", L.t("、").join(had)), L.t("例: 旅行、仕事"))
	var at := Vector2(590, 108) if open else Vector2(60, 354)
	p.add_child(words(m, L.t("プロジェクトID"), Rect2(at.x, at.y, w, 34), 22))
	var proj := field(m, p, Rect2(at.x, at.y + 38, w, 76), typed.get("project", project), L.t("ばらばらです（入力すると全部そろえます）") if mixed else L.t("例: P-001"))
	var rows := [[known.get("tags", []), 238.0, tags], [known.get("projects", []), at.y + 130, proj]]
	var more: LineEdit
	if open:
		p.add_child(words(m, L.t("ほかの属性（「項目: 値」の形で書く）"), Rect2(60, 354, 1040, 34), 22))
		more = field(m, p, Rect2(60, 392, 1040, 76), L.t("、").join(had_more), L.t("例: 取引先: A社、状態: 確認待ち"))
		rows.append([known.get("more", []), 484.0, more])
	else:
		more_button(m, p, 94, func():
			m.close_overlay()
			label(m, list, known, done, {tags = tags.text, project = proj.text}))
	var sync := used(m, p, rows)
	var deep := {on = folders}
	if folders:
		deep.item = button(m, p, Rect2(60, 568, 1040, 64), "", func():
			deep.on = not deep.on
			i_show(deep.item, deep.on), "tab")
		i_show(deep.item, deep.on)
	var ok := func():
		var now_more := split_more(more.text) if open else []
		if more_wrong(m, now_more):
			return
		var now := split_tags(tags.text)
		var to = proj.text.strip_edges()
		# Into the folders goes all that is written here, also what the folder itself has already.
		if to == project and not (deep.on and to != ""):
			to = null
		m.close_overlay()
		done.call({deep = deep.on, add = now if deep.on else now.filter(func(t): return not t in had), remove = had.filter(func(t): return not t in now), project = to,
			more = now_more if deep.on else now_more.filter(func(t): return not t in had_more), less = had_more.filter(func(t): return not t in now_more)})
	for e in [tags, proj] + ([more] if open else []):
		e.text_changed.connect(func(_t): for s in sync: s.call())
		e.text_submitted.connect(func(_t): ok.call())
	button(m, p, Rect2(60, h - 140, 500, 84), L.t("やめる"), func(): m.close_overlay())
	button(m, p, Rect2(600, h - 140, 500, 84), L.t("決定"), ok)
	var first := more if typed.size() else tags
	first.grab_focus()
	first.caret_column = first.text.length()

static func used(m, p: Panel, rows: Array) -> Array:
	# Those used before, to press instead of typing: [[words, y, box]]. Returns what to call when a box changes.
	var sync := []
	for row in rows:
		var box: LineEdit = row[2]
		var x := box.position.x
		for t in row[0]:
			var w := minf(Item.BOLD.get_string_size(t, 0, -1, 24).x + 48, 300)
			if x + w > box.position.x + box.size.x:
				break
			var i := button(m, p, Rect2(x, row[1], w, 56), t, func():
				var now := split_more(box.text) if ": " in t else split_tags(box.text)
				if t in now: now.erase(t)
				else: now.append(t)
				box.text = L.t("、").join(now)
				for s in sync: s.call(), "tab")
			sync.append(func():
				i.selected = t in (split_more(box.text) if ": " in t else split_tags(box.text))
				i.queue_redraw())
			x += w + 10
	for s in sync: s.call()
	return sync

# --- a pocket: its name and what belongs in it

static func pocket(m, e: Dictionary, known: Dictionary, done: Callable, typed := {}) -> void:
	var open: bool = typed.size() > 0 or known.get("more", []).size() > 0 or e.has("more")
	var w := 510.0 if open else 1040.0
	var at := Vector2(590, 100) if open else Vector2(60, 304)
	var p := panel(m, L.t("ポケットの設定") if e.size() else L.t("新しいポケット"), Vector2(1160, 960))
	p.add_child(words(m, L.t("プロジェクト"), Rect2(60, 100, w, 34), 22))
	var proj := field(m, p, Rect2(60, 138, w, 76), typed.get("projects", L.t("、").join(e.get("projects", []))), L.t("例: 夏の旅行"))
	p.add_child(words(m, L.t("タグ（「、」か「,」で区切る）"), Rect2(at.x, at.y, w, 34), 22))
	var tags := field(m, p, Rect2(at.x, at.y + 38, w, 76), typed.get("tags", L.t("、").join(e.get("tags", []))), L.t("例: 旅行、仕事"))
	var rows := [[known.get("projects", []), 230.0, proj], [known.get("tags", []), at.y + 130, tags]]
	var more: LineEdit
	if open:
		p.add_child(words(m, L.t("ほかの属性（「項目: 値」の形で書く）"), Rect2(60, 304, 1040, 34), 22))
		more = field(m, p, Rect2(60, 342, 1040, 76), L.t("、").join(e.get("more", [])), L.t("例: 取引先: A社、状態: 確認待ち"))
		rows.append([known.get("more", []), 434.0, more])
	var sync := used(m, p, rows)
	p.add_child(words(m, L.t("2つ以上あるとき"), Rect2(60, 508, 1000, 34), 22))
	var how := {all = typed.get("all", e.get("all", false))}
	var both := []
	for k in [[false, L.t("どれかに合うものを集める"), 60], [true, L.t("全部に合うものだけ集める"), 590]]:
		var i := button(m, p, Rect2(k[2], 546, 510, 64), k[1], func():
			how.all = k[0]
			for n in 2:
				both[n].selected = how.all == (n == 1)
				both[n].queue_redraw(), "tab")
		i.selected = how.all == k[0]
		both.append(i)
	p.add_child(words(m, L.t("ポケットの名前"), Rect2(60, 636, 1000, 34), 22))
	var title := field(m, p, Rect2(60, 674, 1040, 76), typed.get("name", e.get("name", "")), L.t("空のままなら、プロジェクトやタグと同じ名前になります"))
	if not open:
		more_button(m, p, 86, func():
			m.close_overlay()
			pocket(m, e, known, done, {projects = proj.text, tags = tags.text, all = how.all, name = title.text}))
	var ok := func():
		var now_more := split_more(more.text) if open else []
		if more_wrong(m, now_more):
			return
		if split_tags(proj.text).is_empty() and split_tags(tags.text).is_empty() and now_more.is_empty():
			m.toast(L.t("プロジェクトかタグを1つ以上入れてください"), "note")
			return
		m.close_overlay()
		done.call({id = e.get("id", ""), name = title.text, projects = proj.text, tags = tags.text, more = ",".join(now_more), all = how.all})
	for b in [proj, tags, title] + ([more] if open else []):
		b.text_changed.connect(func(_t): for s in sync: s.call())
		b.text_submitted.connect(func(_t): ok.call())
	button(m, p, Rect2(60, 820, 500, 84), L.t("やめる"), func(): m.close_overlay())
	button(m, p, Rect2(600, 820, 500, 84), L.t("決定"), ok)
	var first := more if typed.size() else proj
	first.grab_focus()
	first.caret_column = first.text.length()

static func i_show(i: Item, on: bool) -> void:
	i.title = ("✓  " if on else "") + L.t("フォルダーの中身すべてにも付ける")
	i.selected = on
	i.queue_redraw()

# --- finding things in the gallery

static func filter(m, all: Array, want: Dictionary, done: Callable) -> void:
	# The most used come first.
	var rows := []
	for k in [["project", L.t("プロジェクト")], ["tag", L.t("タグ")], ["more", L.t("ほかの属性")], ["album", L.t("フォルダー")]]:
		var n := {}
		for e in all:
			for v in (e.get({tag = "tags", project = "projects", more = "more"}[k[0]], []) if k[0] != "album" else [e.album]):
				if v != "":
					n[v] = n.get(v, 0) + 1
		var names := n.keys()
		names.sort_custom(func(a, b): return n[a] > n[b])
		if names.size():
			rows.append([k[0], k[1], names])
	var h := 380.0 + rows.size() * 118
	var p := panel(m, L.t("さがす"), Vector2(1160, h))
	var now := want.duplicate()
	var box := field(m, p, Rect2(60, 112, 1040, 76), want.get("text", ""), L.t("名前、タグ、プロジェクトID、フォルダー"))
	var ok := func():
		now.erase("text")
		if box.text.strip_edges() != "":
			now.text = box.text.strip_edges()
		m.close_overlay()
		done.call(now)
	var y := 210.0
	for r in rows:
		p.add_child(words(m, r[1], Rect2(60, y, 600, 34), 22))
		var x := 60.0
		var chips := []
		for v in r[2]:
			var w := minf(Item.BOLD.get_string_size(v, 0, -1, 24).x + 48, 320)
			if x + w > 1100:
				break
			var i := button(m, p, Rect2(x, y + 40, w, 56), v, func():
				if now.get(r[0], "") == v: now.erase(r[0])
				else: now[r[0]] = v
				for c in chips:
					c.selected = now.get(r[0], "") == c.title
					c.queue_redraw(), "tab")
			i.selected = now.get(r[0], "") == v
			chips.append(i)
			x += w + 10
		y += 118
	box.text_submitted.connect(func(_t): ok.call())
	button(m, p, Rect2(60, h - 124, 500, 84), L.t("すべて表示に戻す") if want.size() else L.t("やめる"), func():
		m.close_overlay()
		if want.size():
			done.call({}))
	button(m, p, Rect2(600, h - 124, 500, 84), L.t("さがす"), ok)
	box.grab_focus()
	box.caret_column = box.text.length()

# --- properties

static func bytes(n: float) -> String:
	var u := ["B", "KB", "MB", "GB", "TB"]
	var i := 0
	var x := n
	while x >= 1000 and i < 4:
		x /= 1000
		i += 1
	return ("%d %s" if i == 0 or x >= 100 else "%.1f %s") % [x, u[i]]

static func date(t: int) -> String:
	var d := Time.get_datetime_dict_from_unix_time(t + Time.get_time_zone_from_system().bias * 60)
	return L.date(d, true) + "  %d:%02d" % [d.hour, d.minute]

static func details(m, list: Array, d: Dictionary, change: Callable) -> void:
	var rows := []
	if list.size() == 1:
		rows.append([L.t("場所"), list[0].id.get_base_dir()])
	rows.append([L.t("大きさ"), bytes(d.size)])
	if list.size() > 1 or list[0].kind == "folder":
		var inner: int = d.folders - (1 if list.size() == 1 else 0)
		rows.append([L.t("ファイル数"), L.t("%d個") % d.files + (L.t("（フォルダー %d個）") % inner if inner else "")])
	rows.append([L.t("最終更新日"), date(d.mtime)])
	if d.has("pixels"):
		rows.append([L.t("画像の大きさ"), d.pixels])
	if d.has("seconds"):
		rows.append([L.t("長さ"), "%d:%02d" % [int(d.seconds) / 60, int(d.seconds) % 60]])
	if list.size() == 1:
		rows.append([L.t("タグ"), L.t("、").join(d.get("tags", [])) if d.has("tags") else L.t("なし")])
		rows.append([L.t("プロジェクトID"), L.t("、").join(d.projects) if d.has("projects") else L.t("なし")])
		# Its own row for each; more than fit are in the form.
		for t in d.get("more", []).slice(0, 5):
			rows.append([t.get_slice(": ", 0), t.substr(t.find(": ") + 2)])
	var h := 250.0 + rows.size() * 62
	var p := panel(m, list[0].name if list.size() == 1 else L.t("%d個のプロパティ") % list.size(), Vector2(960, h))
	for i in rows.size():
		p.add_child(words(m, rows[i][0], Rect2(70, 112 + i * 62, 260, 56), 24))
		p.add_child(words(m, rows[i][1], Rect2(330, 112 + i * 62, 570, 56), 26, true))
	m.quiet = true
	button(m, p, Rect2(60, h - 116, 410, 84), L.t("タグなどを変える"), func():
		m.close_overlay()
		change.call())
	button(m, p, Rect2(490, h - 116, 410, 84), L.t("閉じる"), func(): m.close_overlay()).grab_focus()

# --- a template for the clipboard

static func template(m, e: Dictionary, text: String, done: Callable) -> void:
	var words_too: bool = e.is_empty() or e.what == "text"
	var h := 860.0 if words_too else 480.0
	var p := panel(m, L.t("テンプレート"), Vector2(1160, h))
	p.add_child(words(m, L.t("名前"), Rect2(60, 104, 500, 34), 22))
	var title := field(m, p, Rect2(60, 142, 510, 76), e.get("title", ""), L.t("例: いつもの挨拶"))
	p.add_child(words(m, L.t("よみ（入力中にこの文字で見つかります）"), Rect2(590, 104, 510, 34), 22))
	var reading := field(m, p, Rect2(590, 142, 510, 76), e.get("reading", ""), L.t("例: あいさつ"))
	var body := TextEdit.new()
	if words_too:
		p.add_child(words(m, L.t("貼り付ける文章"), Rect2(60, 236, 500, 34), 22))
		body.text = text
		body.position = Vector2(60, 274)
		body.size = Vector2(1040, 440)
		body.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		body.add_theme_font_override("font", Item.REG)
		body.add_theme_font_size_override("font_size", 26)
		body.add_theme_color_override("font_color", m.col.text)
		body.add_theme_color_override("caret_color", m.col.accent)
		for on in [false, true]:
			var s := StyleBoxFlat.new()
			s.bg_color = m.col.card
			s.border_color = m.col.accent if on else m.col.line
			s.set_border_width_all(4)
			s.set_corner_radius_all(18)
			s.set_content_margin_all(20)
			s.draw_center = not on
			body.add_theme_stylebox_override("focus" if on else "normal", s)
		p.add_child(body)
	else:
		body.free()
	var ok := func():
		var a := {title = title.text.strip_edges(), reading = reading.text.strip_edges(), text = body.text if words_too else ""}
		if words_too and a.text.strip_edges() == "":
			m.toast(L.t("貼り付ける文章を入れてください"), "note")
			return
		if a.title == "":
			a.title = a.text.strip_edges().get_slice("\n", 0).left(30) if words_too else e.name
		m.close_overlay()
		done.call(a)
	title.text_submitted.connect(func(_t): reading.grab_focus())
	reading.text_submitted.connect(func(_t): body.grab_focus() if words_too else ok.call())
	button(m, p, Rect2(60, h - 116, 500, 84), L.t("やめる"), func(): m.close_overlay())
	button(m, p, Rect2(600, h - 116, 500, 84), L.t("保存する"), ok)
	title.grab_focus()
