class_name Library extends Node
# The files page and the photos page: tabs on top, big thumbnails below.
const CHUNK := 60

var m                         # Main
var photos := false
var root: Control
var tab_box: HBoxContainer
var scroll: ScrollContainer
var grid: GridContainer
var empty: Label
var tabs := []                # [{name, path}] or [{name, album}]
var tab := 0
var tab_items: Array[Item] = []
var icons := {}
var path := ""
var entries := []             # everything on this page, in display order
var all := []                 # photos of every album
var newest := false
var clip := {}                # {op, path, name} waiting to be pasted
var ticket := 0               # stale listings are dropped
var keep := ""                # entry to focus after the next listing
var viewer: Item
var view_at := 0
var view_pics: Array[TextureRect] = []

func _init(main, is_photos: bool, page: Control) -> void:
	m = main
	photos = is_photos
	root = page
	tab_box = HBoxContainer.new()
	tab_box.position = Vector2(m.MARGIN, 150)
	tab_box.add_theme_constant_override("separation", 8)
	root.add_child(tab_box)
	var send := Item.new(m, "tab", "共有")
	send.icon = "share"
	send.focus_mode = Control.FOCUS_NONE
	send.size = Vector2(150, 56)
	send.pressed.connect(share_current)
	root.add_child(send)
	var place := func(): send.position = Vector2(root.size.x - m.MARGIN - 150, 150)
	root.resized.connect(place)
	place.call()
	scroll = m.make_scroll(root, m.MARGIN - 24, 222, m.MARGIN - 40, 78)
	grid = GridContainer.new()
	grid.columns = 5 if photos else 6
	for k in ["h_separation", "v_separation"]:
		grid.add_theme_constant_override(k, 24)
	m.pad_box(scroll, grid)
	empty = Label.new()
	empty.add_theme_font_size_override("font_size", 32)
	empty.add_theme_color_override("font_color", m.col.sub)
	empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	empty.set_anchors_preset(Control.PRESET_FULL_RECT)
	empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(empty)
	scroll.get_v_scroll_bar().value_changed.connect(func(_v): more())

func enter() -> void:
	# Coming back keeps the place; the listing is refreshed behind it.
	var f = m.last_focus.get(m.page)
	if keep == "" and is_instance_valid(f) and f is Item:
		keep = f.data.get("id", "")
	if photos:
		load_photos()
		if m.lib.files.icons.is_empty():
			m.api(["places"], func(d): if m.lib.files.icons.is_empty(): m.lib.files.icons = d.get("icons", {}))
	elif tabs.is_empty():
		m.api(["places"], func(d):
			icons = d.get("icons", {})
			set_tabs(d.get("places", []))
			if tabs.size():
				show_dir(tabs[0].path))
	else:
		show_dir(path)

func set_tabs(list: Array) -> void:
	tabs = list
	m.clear(tab_box)
	tab_items.clear()
	var width := 0.0
	for i in tabs.size():
		var t := Item.new(m, "tab", tabs[i].name)
		t.focus_mode = Control.FOCUS_NONE
		t.custom_minimum_size = Vector2(minf(320, Item.BOLD.get_string_size(tabs[i].name, 0, -1, 24).x + 56), 56)
		width += t.custom_minimum_size.x + 8
		if width > root.size.x - 2 * m.MARGIN - 170:
			t.free()
			tabs = tabs.slice(0, i)
			break
		t.pressed.connect(func(): pick_tab(i))
		tab_box.add_child(t)
		tab_items.append(t)
	mark_tab()

func mark_tab() -> void:
	for i in tab_items.size():
		tab_items[i].selected = i == tab
		tab_items[i].queue_redraw()

func switch_tab(d: int) -> void:
	if tabs.size():
		m.sound("move")
		pick_tab(posmod(tab + d, tabs.size()))

func pick_tab(i: int) -> void:
	tab = i
	mark_tab()
	keep = ""
	if photos:
		show_album()
	else:
		newest = tabs[i].path.get_file() in ["ダウンロード", "Downloads"]
		show_dir(tabs[i].path)

# --- listings

func show_dir(p: String) -> void:
	ticket += 1
	var n := ticket
	m.api(["ls", p], func(d):
		if n != ticket:
			return
		if path != p:
			scroll.scroll_vertical = 0
		path = p
		entries = d.get("entries", [])
		order()
		fill("このフォルダーは開けません" if d.has("error") else "このフォルダーは空です"))

func order() -> void:
	if newest:
		entries.sort_custom(func(a, b): return a.mtime > b.mtime)

func load_photos() -> void:
	ticket += 1
	var n := ticket
	m.api(["photos"], func(d):
		if n != ticket:
			return
		all = d.get("entries", [])
		var count := {}
		for e in all:
			if e.album != "":
				count[e.album] = count.get(e.album, 0) + 1
		var names := count.keys()
		names.sort_custom(func(a, b): return count[a] > count[b])
		var t := [{name = "すべて", album = ""}]
		if all.any(func(e): return e.kind == "video"):
			t.append({name = "動画", album = "*"})
		for x in names:
			t.append({name = x, album = x})
		var was: String = tabs[tab].album if tab < tabs.size() else ""
		tab = 0
		for i in t.size():
			if t[i].album == was:
				tab = i
		set_tabs(t)
		show_album())

func show_album() -> void:
	var a: String = tabs[tab].album if tab < tabs.size() else ""
	entries = all.filter(func(e): return a == "" or e.album == a or (a == "*" and e.kind == "video"))
	fill("写真はまだありません")

func fill(none: String) -> void:
	if m.overlay:
		m.close_overlay()
	m.clear(grid)
	empty.text = none
	empty.visible = entries.is_empty()
	m.top.queue_redraw()
	var at := 0
	for i in entries.size():
		if entries[i].id == keep:
			at = i
	keep = ""
	while grid.get_child_count() < entries.size() and grid.get_child_count() <= at + CHUNK / 2:
		add_chunk()
	if at == 0:
		scroll.scroll_vertical = 0
	if m.lib.get(m.page) == self:
		m.quiet = true
		if grid.get_child_count():
			grid.get_child(at).grab_focus()
		else:
			root.get_viewport().gui_release_focus()
	m.hints.queue_redraw()

func more() -> void:
	var b := scroll.get_v_scroll_bar()
	if b.value + b.page > b.max_value - 500 and grid.get_child_count() < entries.size():
		add_chunk()

func add_chunk() -> void:
	var from := grid.get_child_count()
	var w := floorf((root.size.x - 2 * m.MARGIN - (grid.columns - 1) * 24) / grid.columns)
	for i in range(from, mini(from + CHUNK, entries.size())):
		var e: Dictionary = entries[i]
		var it := Item.new(m, "file", "" if photos else e.name)
		it.custom_minimum_size = Vector2(w, 220 if photos else 236)
		it.data = e
		it.mouse_filter = Control.MOUSE_FILTER_PASS
		it.pressed.connect(func(): press(i))
		it.options.connect(menu.bind(e))
		grid.add_child(it)
		if e.kind in ["image", "video"]:
			m.want_thumb(it, e.id)
		if not photos:
			it.tex = m.load_tex(icons.get(e.kind, ""))

func focused(it: Item) -> void:
	m.ensure(scroll, it)
	if it.get_index() > grid.get_child_count() - 2 * grid.columns:
		more_if_needed()

func more_if_needed() -> void:
	if grid.get_child_count() < entries.size():
		add_chunk()

# --- actions

func press(i: int) -> void:
	var e: Dictionary = entries[i]
	if e.kind == "folder":
		keep = ""
		show_dir(e.id)
	elif e.kind == "image":
		open_viewer(i)
	else:
		m.open_file(e)

func up() -> bool:
	# Back goes to the folder above until the top of this place.
	if photos or tab >= tabs.size() or path == tabs[tab].path or path == "/" or path == "":
		return false
	keep = path
	show_dir(path.get_base_dir())
	return true

func title() -> String:
	if photos:
		return "写真"
	if tab < tabs.size() and path != tabs[tab].path:
		return "ファイル  ›  " + "  ›  ".join(Array(path.trim_prefix(tabs[tab].path).trim_prefix("/").split("/")).slice(-2))
	return "ファイル"

func toggle_order() -> void:
	newest = not newest
	m.sound("ok")
	var f = root.get_viewport().gui_get_focus_owner()
	keep = f.data.get("id", "") if f is Item else ""
	show_dir(path)

func menu(e: Dictionary) -> void:
	var b := []
	if e.kind != "folder":
		b.append(["スマホに送る", share.bind(e), false])
		b.append(["アプリで開く", func(): m.open_file(e), false])
	if photos:
		b.append(["入っているフォルダーを見る", func(): m.lib.files.reveal(e.id), false])
	else:
		if clip.size():
			b.append(["ここに貼り付ける（%s）" % short(clip.name), paste, false])
		b.append(["コピー", func(): take("copy", e), false])
		b.append(["移動する", func(): take("move", e), false])
		b.append(["名前を変える", func(): m.ask("新しい名前", e.name, func(t): work(["rename", e.id, t])), false])
		b.append(["新しいフォルダーを作る", new_folder, false])
	b.append(["ごみ箱に入れる", func(): m.dialog("「%s」をごみ箱に入れますか？" % short(e.name), [["やめる", Callable(), false], ["ごみ箱に入れる", func(): work(["trash", e.id], beside(e)), true]]), true])
	b.append(["閉じる", Callable(), false])
	m.dialog(e.name, b)

# --- sending to a phone (KDE Connect)

func share_current() -> void:
	var f = m.get_viewport().gui_get_focus_owner()
	if m.overlay:
		share(entries[view_at])
	elif f is Item and f.kind == "file":
		share(f.data)
	else:
		m.toast("送るファイルを選んでください")

func share(e: Dictionary) -> void:
	if e.kind == "folder":
		m.toast("フォルダーは送れません。中のファイルを選んでください")
		return
	m.dialog("スマホを探しています…", [["やめる", Callable(), false]])
	var o = m.overlay
	m.api(["phones"], func(d):
		if m.overlay != o:
			return              # given up meanwhile
		m.close_overlay()
		choose_phone(e, d.get("devices", [])))

func choose_phone(e: Dictionary, list: Array) -> void:
	var b := []
	for p in list:
		if p.paired and p.share:
			b.append(["%s に送る" % short(p.name), send.bind(e, p), false])
	var ready := b.size()
	for p in list:
		if not p.paired:
			b.append(["%s を登録する" % short(p.name), pair.bind(e, p), false])
	if not ready:
		b.append(["もう一度探す", share.bind(e), false])
	b.append(["やめる", Callable(), false])
	if ready:
		m.dialog("「%s」を送る" % short(e.name), b)
	elif list.size():
		m.dialog("登録するスマホを選んでください", b)
	else:
		m.dialog("スマホが見つかりません", b)
		m.toast("スマホでKDE Connectを開き、同じWi-Fiにつないでください")

func send(e: Dictionary, p: Dictionary) -> void:
	m.toast("%s に送っています…" % p.name)
	m.api(["share", p.id, e.id], func(d):
		m.toast("%s へ送信しました。スマホの通知を確認してください" % p.name if d.get("ok", false) else "送れませんでした。スマホの接続を確かめてください"))

func pair(e: Dictionary, p: Dictionary) -> void:
	m.dialog("スマホの画面で許可してください", [["やめる", Callable(), false]])
	var o = m.overlay
	m.api(["pair", p.id], func(d):
		if m.overlay == o:
			m.close_overlay()
			if d.get("ok", false):
				p.paired = true
				p.share = true
				choose_phone(e, [p])
			else:
				m.toast("登録できませんでした"))
	await m.get_tree().create_timer(1.2).timeout
	m.api(["pair-code", p.id], func(d):
		if m.overlay == o and d.get("code", "") != "":
			m.overlay.get_meta("label").text = "スマホで許可（番号 %s）" % d.code)

func page_menu() -> void:
	# For an empty folder, where there is nothing to open a menu on.
	var b := []
	if clip.size():
		b.append(["ここに貼り付ける（%s）" % short(clip.name), paste, false])
	b.append(["新しいフォルダーを作る", new_folder, false])
	b.append(["閉じる", Callable(), false])
	m.dialog(path.get_file(), b)

func short(s: String) -> String:
	return s if s.length() < 16 else s.left(14) + "…"

func beside(e: Dictionary) -> String:
	for i in entries.size():
		if entries[i].id == e.id and entries.size() > 1:
			return entries[i + 1 if i + 1 < entries.size() else i - 1].id
	return ""

func take(op: String, e: Dictionary) -> void:
	clip = {op = op, path = e.id, name = e.name}
	m.toast("入れたいフォルダーを開いて、メニューから「ここに貼り付ける」を選んでください")

func paste() -> void:
	var c := clip
	if c.op == "move":
		clip = {}
	m.toast("貼り付けています…")
	work([c.op, c.path, path])

func new_folder() -> void:
	m.ask("フォルダーの名前", "新しいフォルダー", func(t): work(["mkdir", path, t]))

func work(args: Array, focus := "") -> void:
	var here := path
	m.api(["file"] + args, func(d):
		if not d.get("ok"):
			m.toast(d.get("error", "うまくいきませんでした"))
			return
		m.toast({trash = "ごみ箱に入れました", rename = "名前を変えました", mkdir = "フォルダーを作りました", copy = "コピーしました", move = "移動しました"}[args[0]])
		if photos:
			keep = focus
			load_photos()
		elif path == here:
			keep = d.get("path", focus)
			show_dir(path))

func reveal(p: String) -> void:
	var go_there := func():
		tab = 0
		var best := -1
		for i in tabs.size():
			if p.begins_with(tabs[i].path + "/") and tabs[i].path.length() > best:
				best = tabs[i].path.length()
				tab = i
		mark_tab()
		path = p.get_base_dir()
		m.go("files")
		keep = p
	if tabs.size():
		go_there.call()
		return
	m.api(["places"], func(d):
		icons = d.get("icons", {})
		set_tabs(d.get("places", []))
		go_there.call())

# --- one picture, full screen

func fit_rect(t: Vector2) -> Rect2:
	var s: Vector2 = m.size
	var k := minf(1.0 if t.x > 480 else 4.0, minf(s.x / t.x, (s.y - 96) / t.y))
	return Rect2((s - Vector2(0, 96) - t * k) / 2, t * k)

func add_pic(t: Texture2D) -> TextureRect:
	var p := TextureRect.new()
	p.texture = t
	p.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	p.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	p.clip_contents = true
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	viewer.add_child(p)
	view_pics.append(p)
	return p

func open_viewer(i: int) -> void:
	var cell: Item = grid.get_child(i)
	m.show_overlay("Viewer")
	m.overlay.color = Color(0, 0, 0, 0)
	m.create_tween().tween_property(m.overlay, "color", Color(0.06, 0.06, 0.07, 0.98), 0.2)
	viewer = Item.new(m, "viewer")
	viewer.set_anchors_preset(Control.PRESET_FULL_RECT)
	viewer.mouse_default_cursor_shape = Control.CURSOR_ARROW
	m.overlay.add_child(viewer)
	viewer.moved.connect(step)
	viewer.options.connect(func(): menu(entries[view_at]))
	view_pics.clear()
	m.quiet = true
	viewer.grab_focus()
	if cell.thumb:
		var p := add_pic(cell.thumb)
		var r := cell.get_global_rect()
		var to := fit_rect(cell.thumb.get_size() * 100)
		p.position = r.position
		p.size = r.size
		var tw: Tween = m.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(p, "position", to.position, 0.24)
		tw.tween_property(p, "size", to.size, 0.24)
	m.overlay.set_meta("cancel", shrink)
	show_picture(i, 0)

func step(d: int) -> void:
	if d == 0:
		m.back()
		return
	var i := view_at + d
	while i >= 0 and i < entries.size() and entries[i].kind != "image":
		i += d
	if i < 0 or i >= entries.size():
		return
	m.sound("move")
	show_picture(i, d)

func show_picture(i: int, d: int) -> void:
	view_at = i
	var e: Dictionary = entries[i]
	viewer.title = e.name
	viewer.queue_redraw()
	var s := Vector2i(root.get_viewport().get_window().size)
	m.api(["scaled", s.x, s.y, e.id], func(r):
		if not is_instance_valid(viewer) or view_at != i:
			return
		var t: Texture2D = m.load_pic(r.get("files", {}).get(e.id, ""))
		if not t:
			m.toast("この画像は表示できません")
			return
		if d == 0:
			await root.get_tree().create_timer(0.25).timeout
			if not is_instance_valid(viewer) or view_at != i:
				return
		var old := view_pics.duplicate()
		view_pics.clear()
		var p := add_pic(t)
		var to := fit_rect(t.get_size())
		p.size = to.size
		p.position = to.position + Vector2(d * 160, 0)
		p.modulate.a = 0
		var tw: Tween = m.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(p, "position", to.position, 0.2)
		tw.tween_property(p, "modulate:a", 1.0, 0.14)
		for o in old:
			if d != 0:
				tw.tween_property(o, "position", o.position - Vector2(d * 160, 0), 0.2)
				tw.tween_property(o, "modulate:a", 0.0, 0.14)
			tw.chain().tween_callback(o.queue_free)
		# Have the neighbour ready before it is asked for.
		var next: int = i + (d if d else 1)
		if next >= 0 and next < entries.size() and entries[next].kind == "image":
			m.api(["scaled", s.x, s.y, entries[next].id]))

func shrink() -> void:
	# The picture goes back into its place in the grid.
	while grid.get_child_count() <= view_at:
		add_chunk()
	var cell: Item = grid.get_child(view_at)
	m.quiet = true
	cell.grab_focus()
	if not cell.thumb:
		return
	var from := fit_rect(cell.thumb.get_size() * 100)
	var p := TextureRect.new()
	p.texture = cell.thumb
	p.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	p.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	p.clip_contents = true
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.position = from.position
	p.size = from.size
	m.add_child(p)
	await root.get_tree().process_frame
	await root.get_tree().process_frame
	if not is_instance_valid(cell):
		p.queue_free()
		return
	var to := cell.get_global_rect()
	var tw: Tween = m.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(p, "position", to.position, 0.2)
	tw.tween_property(p, "size", to.size, 0.2)
	tw.chain().tween_property(p, "modulate:a", 0.0, 0.08)
	tw.chain().tween_callback(p.queue_free)
