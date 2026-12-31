class_name Library extends Node
# The files page and the gallery ("photos" inside): tabs on top, big thumbnails below.
const CHUNK := 60
const NOTHING := "まだ空です。ファイルのメニューから「ポケットに入れる」を選んでください"

var m                         # Main
var photos := false
var root: Control
var tab_box: HBoxContainer
var scroll: Glide
var grid: GridContainer
var empty: Label
var places := []              # all of them, also those there was no room for
var tabs := []                # [{name, path}] or [{name, album}]
var tab := 0
var tab_items: Array[Item] = []
var icons := {}
var path := ""
const POCKETS := "pocket:"    # the page with all of them; "pocket:<id>" is one (backend/files.py)
var pocket := {}              # the open one
var looking := false          # other drives are being searched for the open pocket
var inside := {}              # a real folder opened from a pocket: {at, back}
var entries := []             # everything on this page, in display order
var all := []                 # everything the gallery knows
var want := {}                # gallery: {text, project, tag, album}, only those that are set
var finder: Item
const PICTURED := ["image", "video", "pdf", "note", "doc", "sheet", "slides", "audio", "model"]
var newest := false
var clip := {}                # {op, paths, name} waiting to be pasted
var marks := {}               # chosen entries: id -> true
var mark_from := 0            # where Shift+click counts from
var band: Panel               # the rectangle being drawn with the mouse
var band_at := Vector2.INF    # where it began, in the list; INF while no button is down
var band_kept := {}           # chosen before it began
var grab: Grab
var grab_at := Vector2.INF    # where a file was pressed; INF while none is
var grab_item: Item
var guest := {}               # {back, saved}: files came from this app window, which is shown again afterwards; saved: from the web
var ticket := 0               # stale listings are dropped
var keep := ""                # entry to focus after the next listing
var viewer: Item
var view_at := 0
var view_pics: Array[Control] = []

func _init(main, is_photos: bool, page: Control) -> void:
	m = main
	grab = Grab.new(main, self)
	photos = is_photos
	root = page
	tab_box = HBoxContainer.new()
	tab_box.position = Vector2(m.MARGIN, 150)
	tab_box.add_theme_constant_override("separation", 8)
	root.add_child(tab_box)
	var send := Item.new(m, "tab", L.t("スマホに送る"))
	send.icon = "share"
	send.focus_mode = Control.FOCUS_NONE
	send.size = Vector2(L.wide(L.t("スマホに送る"), 150, 90), 56)
	send.pressed.connect(share_current)
	root.add_child(send)
	var place := func(): send.position = Vector2(root.size.x - m.MARGIN - send.size.x, 150)
	root.resized.connect(place)
	place.call()
	if photos:
		finder = Item.new(m, "tab", L.t("さがす"))
		finder.icon = "find"
		finder.focus_mode = Control.FOCUS_NONE
		finder.size = Vector2(170, 56)
		finder.pressed.connect(ask_filter)
		root.add_child(finder)
		var beside_it := func(): finder.position = Vector2(root.size.x - m.MARGIN - send.size.x - 182, 150)
		root.resized.connect(beside_it)
		beside_it.call()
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
		if m.lib.files.icons.is_empty():
			m.api(["places"], func(d):
				if m.lib.files.icons.is_empty():
					m.lib.files.icons = d.get("icons", {})
				load_photos())
		else:
			load_photos()
	elif tabs.is_empty():
		m.api(["places"], func(d):
			icons = d.get("icons", {})
			set_tabs(d.get("places", []))
			if tabs.size():
				show_dir(tabs[0].path))
	else:
		show_dir(path)
		# A drive may have been connected or taken away.
		m.api(["places"], func(d):
			var now: Array = d.get("places", [])
			if now.is_empty() or JSON.stringify(now) == JSON.stringify(places):
				return
			var at: String = tabs[tab].path if tab < tabs.size() else ""
			tab = 0
			for i in now.size():
				if now[i].path == at:
					tab = i
			set_tabs(now))

func set_tabs(list: Array) -> void:
	tabs = list
	places = list
	m.clear(tab_box)
	tab_items.clear()
	var width := 0.0
	for i in tabs.size():
		var t := Item.new(m, "tab", tabs[i].name)
		t.focus_mode = Control.FOCUS_NONE
		t.custom_minimum_size = Vector2(minf(320, Item.BOLD.get_string_size(tabs[i].name, 0, -1, 24).x + 56), 56)
		width += t.custom_minimum_size.x + 8
		if width > root.size.x - 2 * m.MARGIN - (340 if photos else 170):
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
	marks.clear()
	if photos:
		show_album()
	else:
		newest = tabs[i].path.get_file() in ["ダウンロード", "Downloads"]
		show_dir(tabs[i].path)

# --- listings

func show_dir(p: String) -> void:
	ticket += 1
	var n := ticket
	stop_looking()
	if inside.size() and p != inside.at and not p.begins_with(inside.at + "/"):
		inside = {}
	if in_pocket(p) and p != path:
		# It looks through the whole home folder: say so if that takes a moment.
		m.get_tree().create_timer(0.25).timeout.connect(func():
			if n == ticket and path != p:
				m.clear(grid)
				empty.text = L.t("集めています…")
				empty.show())
	m.api(["ls", p], func(d):
		if n != ticket:
			return
		ticket += 1
		pocket = d.get("pocket", {})
		if path != p:
			scroll.scroll_vertical = 0
			marks.clear()
		path = p
		entries = d.get("entries", [])
		order()
		looking = d.get("drives", false) and m.link.pipe != null
		if looking:
			m.link.cmd("gather:" + p)
		fill(L.t("このフォルダーは開けません") if d.has("error") else ((L.t("ドライブの中をさがしています…") if looking else L.t(NOTHING)) if in_pocket(p) else L.t("このフォルダーは空です"))))

func stop_looking() -> void:
	if looking:
		looking = false
		m.link.cmd("gather:")

func on_drive(e: Dictionary) -> void:
	# Found on another drive. Added at the end: what is there already must not move under the pointer.
	if not looking or e.pocket != path:
		return
	var have := {}
	for x in entries:
		have[x.id] = true
	var new: Array = e.entries.filter(func(x): return not have.has(x.id))
	var shown := grid.get_child_count() == entries.size()
	var first := entries.is_empty()
	entries.append_array(new)
	if e.get("done", false):
		looking = false
		empty.text = L.t(NOTHING)
	empty.visible = entries.is_empty()
	if new.size() and shown:
		add_chunk()
	if new.size() and first and m.lib.get(m.page) == self and not m.overlay:
		m.quiet = true
		grid.get_child(0).grab_focus()
	m.top.queue_redraw()

func in_pocket(p: String) -> bool:
	return p.begins_with(POCKETS) and p != POCKETS

func order() -> void:
	if newest and path != POCKETS:
		entries.sort_custom(func(a, b): return a.mtime > b.mtime)

func load_photos() -> void:
	ticket += 1
	var n := ticket
	m.api(["photos"], func(d):
		if n != ticket:
			return
		all = d.get("entries", [])
		var t := [{name = L.t("すべて"), album = ""}]
		for g in [["image", L.t("写真")], ["video", L.t("動画")], ["audio", L.t("音楽")], ["model", "3D"], ["paper", L.t("ドキュメント")]]:
			if all.any(func(e): return e.group == g[0]):
				t.append({name = g[1], album = g[0]})
		var was: String = tabs[tab].album if tab < tabs.size() else ""
		tab = 0
		for i in t.size():
			if t[i].album == was:
				tab = i
		set_tabs(t)
		show_album())

func show_album() -> void:
	var a: String = tabs[tab].album if tab < tabs.size() else ""
	entries = all.filter(func(e): return (a == "" or e.group == a) and wanted(e))
	fill(L.t("見つかりませんでした") if want.size() else L.t("まだ何もありません"))

func wanted(e: Dictionary) -> bool:
	if want.has("project") and not want.project in e.get("projects", []):
		return false
	if want.has("tag") and not want.tag in e.get("tags", []):
		return false
	if want.has("more") and not want.more in e.get("more", []):
		return false
	if want.has("album") and e.album != want.album:
		return false
	# Every word has to turn up somewhere: name, folder, project or a tag.
	var hay := " ".join([e.name, e.album] + e.get("projects", []) + e.get("tags", []) + e.get("more", [])).to_lower()
	for w in want.get("text", "").to_lower().replace("　", " ").split(" ", false):
		if not w in hay:
			return false
	return true

func ask_filter() -> void:
	Forms.filter(m, all, want, func(w):
		want = w
		keep = ""
		marks.clear()
		finder.selected = want.size() > 0
		finder.queue_redraw()
		show_album())

func fill(none: String) -> void:
	if m.overlay:
		m.close_overlay()
	m.clear(grid)
	empty.text = none
	empty.visible = entries.is_empty()
	var here := {}
	for e in entries:
		if marks.has(e.id):
			here[e.id] = true
	marks = here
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
		var bare: bool = photos and e.kind in ["image", "video"]
		var it := Item.new(m, "file", "" if bare else e.name)
		it.custom_minimum_size = Vector2(w, 220 if photos else 236)
		it.data = e
		it.mouse_filter = Control.MOUSE_FILTER_PASS
		it.pressed.connect(func(): press(i))
		it.options.connect(menu.bind(e))
		it.selected = marks.has(e.id)
		grid.add_child(it)
		if e.kind in PICTURED:
			m.want_thumb(it, e.id)
		if not bare:
			it.tex = m.load_tex(m.lib.files.icons.get(e.kind, ""))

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
	if path == POCKETS and not photos:
		if e.kind == "new":
			edit_pocket({}, func(d): show_dir(d.path))
		else:
			keep = ""
			show_dir(e.id)
		return
	if m.shift and marks.size():
		for k in range(mini(i, mark_from), maxi(i, mark_from) + 1):
			marks[entries[k].id] = true
		show_marks()
		return
	if m.ctrl or marks.size():
		mark(i)
		return
	if e.kind == "folder":
		keep = ""
		if in_pocket(path):
			inside = {at = e.id, back = path}
		show_dir(e.id)
	elif e.kind == "image":
		open_viewer(i)
	else:
		m.open_file(e)

func up() -> bool:
	# Back lets go of the chosen ones first, then goes to the folder above until the top of this place.
	if marks.size():
		marks.clear()
		show_marks()
		return true
	if photos and want.size():
		want = {}
		finder.selected = false
		finder.queue_redraw()
		show_album()
		return true
	if photos or tab >= tabs.size() or path == tabs[tab].path or path == "/" or path == "":
		return false
	keep = path
	if in_pocket(path):
		show_dir(POCKETS)
	elif inside.get("at", "") == path:
		show_dir(inside.back)
	else:
		show_dir(path.get_base_dir())
	return true

func title() -> String:
	if marks.size():
		return L.t("%d個を選択中") % marks.size()
	if photos:
		var w := []
		for k in ["project", "tag", "more", "album", "text"]:
			if want.has(k):
				w.append(("#" if k == "tag" else "") + want[k])
		return "  ›  ".join([L.t("ギャラリー")] + w)
	if in_pocket(path):
		return "  ›  ".join([L.t("ポケット"), pocket.get("name", "")]) + ("   " + L.t("ドライブの中をさがしています…") if looking and entries.size() else "")
	if inside.size():
		return "  ›  ".join([L.t("ポケット")] + Array(path.trim_prefix(inside.at.get_base_dir() + "/").split("/")).slice(-2))
	if tab < tabs.size() and path != tabs[tab].path and path != POCKETS:
		return L.t("ファイル") + "  ›  " + "  ›  ".join(Array(path.trim_prefix(tabs[tab].path).trim_prefix("/").split("/")).slice(-2))
	return L.t("ファイル")

func toggle_order() -> void:
	newest = not newest
	m.sound("ok")
	var f = root.get_viewport().gui_get_focus_owner()
	keep = f.data.get("id", "") if f is Item else ""
	show_dir(path)

# --- choosing several

func mark(i: int) -> void:
	if path == POCKETS and not photos:
		return
	var id: String = entries[i].id
	if marks.has(id):
		marks.erase(id)
	else:
		marks[id] = true
	mark_from = i
	show_marks()

func mark_all() -> void:
	if path == POCKETS and not photos:
		return
	for e in entries:
		marks[e.id] = true
	show_marks()

func show_marks() -> void:
	for it in grid.get_children():
		var on: bool = marks.has(it.data.get("id", ""))
		if it.selected != on:
			it.selected = on
			it.over.queue_redraw()
	m.top.queue_redraw()
	m.hints.queue_redraw()

func chosen(e: Dictionary) -> Array:
	# A menu on one of the chosen is about all of them, on another file only about that one.
	return entries.filter(func(x): return marks.has(x.id)) if marks.has(e.id) else [e]

func in_list(p: Vector2) -> Vector2:
	return p - scroll.global_position + Vector2(0, scroll.scroll_vertical)

func file_at(p: Vector2) -> Item:
	if scroll.get_global_rect().has_point(p):
		for it in grid.get_children():
			if it.get_global_rect().has_point(p):
				return it
	return null

func _input(e: InputEvent) -> void:
	if m.lib.get(m.page) != self or m.overlay:
		drop_band()
		let_go()
		return
	if grab.list.size() and e is InputEventKey:
		if e.pressed and e.keycode == KEY_ESCAPE:
			let_go()
		m.get_viewport().set_input_as_handled()       # one thing at a time
		return
	if grab_at != Vector2.INF and e is InputEventMouseMotion:
		if not e.button_mask & MOUSE_BUTTON_MASK_LEFT or not is_instance_valid(grab_item):
			let_go()
		elif grab.list.size():
			grab.move(e.position)
		elif e.position.distance_to(grab_at) > 14:
			grab.start(grab_item.data, grab_item)
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		var on := file_at(e.position) if e.pressed and path != POCKETS or e.pressed and photos else null
		if not e.pressed:
			drop_band()
			if grab.list.size():
				grab.release(e.position)
			let_go()
		elif on and not e.ctrl_pressed and not e.shift_pressed:
			# On a file: it is picked up. Beside one: a rectangle.
			grab_at = e.position
			grab_item = on
		elif path == POCKETS and not photos:
			return
		elif absf(e.position.y - scroll.get_global_rect().get_center().y) < scroll.size.y / 2 and e.position.x < scroll.get_global_rect().end.x - 24:
			# From the margins beside the list as well.
			band_at = in_list(e.position)
			band_kept = marks.duplicate() if e.ctrl_pressed or e.shift_pressed else {}
	elif e is InputEventMouseMotion and band_at != Vector2.INF:
		if not e.button_mask & MOUSE_BUTTON_MASK_LEFT:
			drop_band()
		elif band or in_list(e.position).distance_to(band_at) > 14:
			pull_band()
	elif e is InputEventKey and e.pressed and e.keycode == KEY_A and e.ctrl_pressed and entries.size():
		mark_all()
		m.get_viewport().set_input_as_handled()

func let_go() -> void:
	grab_at = Vector2.INF
	grab_item = null
	grab.stop()

func pull_band() -> void:
	if not band:
		band = Panel.new()
		band.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var s := StyleBoxFlat.new()
		s.bg_color = Color(m.col.accent, 0.18)
		s.border_color = m.col.accent
		s.set_border_width_all(2)
		s.set_corner_radius_all(8)
		band.add_theme_stylebox_override("panel", s)
		band.z_index = 3
		root.add_child(band)
		m.banding = true
	var box := Rect2(band_at, Vector2.ZERO).expand(in_list(root.get_viewport().get_mouse_position()))
	var view := Rect2(scroll.position, scroll.size)
	var seen := Rect2(box.position - Vector2(0, scroll.scroll_vertical) + scroll.position, box.size).intersection(view)
	band.position = seen.position
	band.size = seen.size
	marks = band_kept.duplicate()
	for i in grid.get_child_count():
		var it: Control = grid.get_child(i)
		if Rect2(in_list(it.global_position), it.size).intersects(box):
			marks[entries[i].id] = true
			mark_from = i
	show_marks()

func _process(dt: float) -> void:
	# Held at the edge, the list moves on under the rectangle.
	if not band:
		return
	var y := root.get_viewport().get_mouse_position().y - scroll.global_position.y
	var push := minf(y - 50, 0) + maxf(y - scroll.size.y + 50, 0)
	if push != 0:
		scroll.send(scroll.goal + push * 14 * dt)
	pull_band()

func drop_band() -> void:
	band_at = Vector2.INF
	if band:
		band.queue_free()
		band = null
		# The release still reaches the file under the pointer, and must not open it.
		(func(): m.banding = false).call_deferred()

# --- the menu

func menu(e: Dictionary) -> void:
	if e.kind == "new":
		press(entries.find(e))
	elif e.kind == "pocket":
		m.dialog(e.name, [[L.t("開く"), func(): show_dir(e.id), false], [L.t("ポケットの設定"), edit_pocket.bind(e), false],
			[L.t("ポケットを消す"), drop_pocket.bind(e), false], [L.t("閉じる"), Callable(), false]])
	else:
		file_menu(e)

func file_menu(e: Dictionary) -> void:
	# What is done often, and one way to all the rest.
	var held := in_pocket(path) and not photos
	var list := chosen(e)
	var ids := list.map(func(x): return x.id)
	var b := []
	if clip.size() and not photos:
		b.append([(L.t("ここに入れる（%s）") if held else L.t("ここに貼り付ける（%s）")) % short(clip.name), paste, false])
	if list.all(func(x): return x.kind != "folder"):
		b.append([L.t("スマホに送る"), share.bind(list), false])
	b.append([L.t("コピー"), take.bind("copy", list), false])
	if held:
		b.append([L.t("ポケットから外す"), take_out.bind(list), false])      # only taken out here, never deleted
	else:
		if not photos:
			b.append([L.t("移動する"), take.bind("move", list), false])
		b.append([L.t("ポケットに入れる"), choose_pocket.bind(ids), false])
		b.append([L.t("ごみ箱に入れる"), work.bind(ids, "trash", {}, beside(list)), true])
	b.append([L.t("そのほか…"), more_menu.bind(e), false])
	m.dialog(name_of(list), b)

func name_of(list: Array) -> String:
	return list[0].name if list.size() == 1 else L.t("%d個を選択中") % list.size()

func more_menu(e: Dictionary) -> void:
	var held := in_pocket(path) and not photos
	var list := chosen(e)
	var one := list.size() == 1
	var ids := list.map(func(x): return x.id)
	var b := []
	if one and e.kind != "folder":
		b.append([L.t("アプリで開く"), func(): m.open_file(e), false])
	if one and (photos or held):
		b.append([L.t("入っているフォルダーを見る"), func(): m.lib.files.reveal(e.id), false])
	if one:
		b.append([L.t("名前を変える"), func(): m.ask(L.t("新しい名前"), e.name, func(t): work([e.id], "rename", {pairs = [[e.id, t]]})), false])
	else:
		b.append([L.t("まとめて名前を変える"), func(): Forms.rename(m, list, func(p): work(ids, "rename", {pairs = p})), false])
	b.append([L.t("タグとプロジェクト"), tag.bind(list), false])
	if not held and not targets(list).is_empty():
		b.append([L.t("ほかの形式に変換"), choose_format.bind(list), false])
	if not photos and not held:
		b.append([L.t("ZIPで圧縮"), func(): m.toast(L.t("圧縮しています…"), "busy"); work(ids, "zip"), false])
	if m.cfg.phone != "" and m.cfg.phones > 1 and list.all(func(x): return x.kind != "folder"):
		b.append([L.t("ほかのスマホに送る"), share.bind(list, true), false])
	b.append([L.t("プロパティ"), func(): m.api(["files", "details", JSON.stringify({paths = ids})], func(d): if d.get("ok", false) and not m.overlay: Forms.details(m, list, d, tag.bind(list))), false])
	if m.has_pad():
		# With a mouse and keyboard: Ctrl+click or a rectangle, and Ctrl+Shift+N.
		b.append([L.t("選択を外す") if marks.has(e.id) else L.t("選択する"), func(): mark(entries.find(e)), false])
		if not photos and not held:
			b.append([L.t("新しいフォルダーを作る"), new_folder, false])
	m.dialog(L.t("ほかの操作（%s）") % short(name_of(list)), b)

func edit_pocket(e: Dictionary, done := Callable()) -> void:
	m.api(["files", "known", "{}"], func(k):
		if not m.overlay:
			Forms.pocket(m, e, k, func(d):
				m.api(["files", "pocket-save", JSON.stringify(d)], func(r):
					if not r.get("ok", false):
						m.toast(r.get("error", L.t("うまくいきませんでした。もう一度試してください")), "error")
					elif done.is_valid():
						done.call(r)
					else:
						keep = r.path
						show_dir(path))))

func drop_pocket(e: Dictionary) -> void:
	m.dialog(L.t("ポケットを消します（中のファイルは残ります）"), [[L.t("やめる"), Callable(), false], [L.t("ポケットを消す"), func():
		m.api(["files", "pocket-drop", JSON.stringify({id = e.id})], func(r):
			m.toast(L.t("ポケットを消しました。ファイルはそのままです") if r.get("ok", false) else r.get("error", L.t("うまくいきませんでした。もう一度試してください")), "done" if r.get("ok", false) else "error")
			show_dir(POCKETS)), false]])

func choose_pocket(ids: Array, from := {}) -> void:
	guest = from
	m.api(["ls", POCKETS], func(d):
		if m.overlay:
			return
		var b := []
		for p in d.get("entries", []):
			# As many as the window has room for; the rest are on their own page.
			if p.kind == "pocket" and b.size() < 10:
				b.append([short(p.name), put.bind(p, ids), false])
		b.append([L.t("新しいポケット"), new_pocket.bind(ids), false])
		b.append([L.t("やめる"), see_off, false])
		m.dialog(L.t("どのポケットに入れますか？"), b)
		m.overlay.set_meta("cancel", see_off))

func new_pocket(ids: Array) -> void:
	edit_pocket({}, func(r):
		m.api(["ls", r.path], func(n): put(n.get("pocket", {}), ids)))

func put(p: Dictionary, ids: Array) -> void:
	if p.is_empty():
		return
	if p.all or p.rules.size() == 1:
		work(ids, "put", {id = p.id})
		return
	# Any of several will do, so only the user knows which one this is.
	var b := []
	for r in p.rules.slice(0, 11):
		b.append([short(r[1]) if r[0] == "more" else (L.t("プロジェクト") if r[0] == "project" else L.t("タグ")) + ": " + short(r[1]), work.bind(ids, "put", {id = p.id, rule = r}), false])
	b.append([L.t("やめる"), see_off, false])
	m.dialog(L.t("どれを付けますか？"), b)
	m.overlay.set_meta("cancel", see_off)

func see_off(told := "") -> void:
	# Files dropped by an app: back to that app, which the message has to lie above.
	if guest.is_empty():
		return
	var id: String = guest.get("back", "")
	if told == "" and guest.get("saved", false):
		told = L.t("「ダウンロード」に保存しました")
	guest = {}
	if id == "":
		if told != "":
			m.toast(told)
		return
	if told != "":
		m.link.cmd("tell:" + told)
	m.switch_to(id)

func take_out(list: Array) -> void:
	work(list.map(func(x): return x.id), "take", {id = path}, beside(list))

func tag(list: Array) -> void:
	m.api(["files", "known", "{}"], func(k):
		if not m.overlay:
			Forms.label(m, list, k, func(d): work(list.map(func(x): return x.id), "label", d)))

func targets(list: Array) -> Array:
	# [extension, name] that at least one of them can become.
	var TO := [["png", "PNG", ["image"]], ["jpg", "JPG", ["image"]], ["webp", "WebP", ["image"]], ["mp4", L.t("MP4（動画）"), ["video"]],
		["mp3", L.t("MP3（音だけ）"), ["video", "audio"]], ["wav", L.t("WAV（音だけ）"), ["video", "audio"]]]
	return TO.filter(func(t): return list.any(func(x): return x.kind in t[2] and x.name.get_extension().to_lower() != t[0]))

func choose_format(list: Array) -> void:
	var b := []
	for t in targets(list):
		b.append([t[1], func():
			m.toast(L.t("%sに変換しています…") % t[0].to_upper(), "busy")
			work(list.map(func(x): return x.id), "convert", {to = t[0]}), false])
	b.append([L.t("やめる"), Callable(), false])
	m.dialog(L.t("どの形式に変換しますか？"), b)

# --- sending to a phone (KDE Connect)

func share_current() -> void:
	var f = m.get_viewport().gui_get_focus_owner()
	if m.overlay:
		share([entries[view_at]])
	elif marks.size():
		share(entries.filter(func(x): return marks.has(x.id)))
	elif f is Item and f.kind == "file":
		share([f.data])
	else:
		m.toast(L.t("送るファイルを選んでください"), "note")

func share(e: Array, ask := false) -> void:
	if e.any(func(x): return x.kind in ["folder", "pocket", "new"]):
		m.toast(L.t("フォルダーは送れません。中のファイルを選んでください"), "note")
		return
	if m.cfg.phone != "" and not ask:
		# Always the same phone: one press is enough.
		m.toast(L.t("スマホを探しています…"), "busy")
		m.api(["phones"], func(d):
			var list: Array = d.get("devices", [])
			for p in list:
				if p.id == m.cfg.phone and p.paired and p.share:
					send(e, p)
					return
			if not m.overlay:
				choose_phone(e, list))
		return
	m.dialog(L.t("スマホを探しています…"), [[L.t("やめる"), Callable(), false]])
	var o = m.overlay
	m.api(["phones"], func(d):
		if m.overlay != o:
			return              # given up meanwhile
		m.close_overlay()
		choose_phone(e, d.get("devices", [])))

func choose_phone(e: Array, list: Array) -> void:
	var b := []
	for p in list:
		if p.paired and p.share:
			b.append([L.t("%s に送る") % short(p.name), func():
				m.cfg.phone = p.id
				m.save()
				send(e, p), false])
	var ready := b.size()
	if ready:
		m.cfg.phones = ready
		m.save()
	for p in list:
		if not p.paired:
			b.append([L.t("%s を登録する") % short(p.name), pair.bind(e, p), false])
	if not ready:
		b.append([L.t("もう一度探す"), share.bind(e), false])
	b.append([L.t("やめる"), Callable(), false])
	if ready:
		m.dialog((L.t("「%s」を送る") % short(e[0].name)) if e.size() == 1 else L.t("%d個を送る") % e.size(), b)
	elif list.size():
		m.dialog(L.t("登録するスマホを選んでください"), b)
	else:
		m.dialog(L.t("スマホが見つかりません"), b)
		m.toast(L.t("スマホでKDE Connectを開き、同じWi-Fiにつないでください"), "note")

func send(e: Array, p: Dictionary, at := 0) -> void:
	m.toast(L.t("%s に送っています…%s") % [p.name, L.t("（%d / %d）") % [at + 1, e.size()] if e.size() > 1 else ""], "busy")
	m.api(["share", p.id, e[at].id], func(d):
		if d.get("ok", false) and at + 1 < e.size():
			send(e, p, at + 1)
			return
		m.toast(L.t("%s へ送信しました。スマホの通知を確認してください") % p.name if d.get("ok", false) else L.t("送れませんでした。スマホの接続を確かめてください"), "done" if d.get("ok", false) else "error"))

func pair(e: Array, p: Dictionary) -> void:
	m.dialog(L.t("スマホの画面で許可してください"), [[L.t("やめる"), Callable(), false]])
	var o = m.overlay
	m.api(["pair", p.id], func(d):
		if m.overlay == o:
			m.close_overlay()
			if d.get("ok", false):
				p.paired = true
				p.share = true
				choose_phone(e, [p])
			else:
				m.toast(L.t("登録できませんでした。スマホの画面を確かめてください"), "error"))
	await m.get_tree().create_timer(1.2).timeout
	m.api(["pair-code", p.id], func(d):
		if m.overlay == o and d.get("code", "") != "":
			m.overlay.get_meta("label").text = L.t("スマホで許可（番号 %s）") % d.code)

func page_menu() -> void:
	# For an empty folder, where there is nothing to open a menu on.
	if path == POCKETS:
		return
	var b := []
	if in_pocket(path):
		if clip.size():
			b.append([L.t("ここに入れる（%s）") % short(clip.name), paste, false])
		b.append([L.t("ポケットの設定"), edit_pocket.bind(pocket), false])
	else:
		if clip.size():
			b.append([L.t("ここに貼り付ける（%s）") % short(clip.name), paste, false])
		b.append([L.t("新しいフォルダーを作る"), new_folder, false])
	b.append([L.t("閉じる"), Callable(), false])
	m.dialog(pocket.get("name", "") if in_pocket(path) else path.get_file(), b)

func short(s: String) -> String:
	return s if s.length() < 16 else s.left(14) + "…"

func beside(list: Array) -> String:
	# Which one to stand on when these are gone.
	var ids := list.map(func(x): return x.id)
	var last := ""
	var passed := false
	for e in entries:
		if e.id in ids:
			passed = true
		elif passed:
			return e.id
		else:
			last = e.id
	return last

func take(op: String, list: Array) -> void:
	clip = {op = op, paths = list.map(func(x): return x.id), name = list[0].name if list.size() == 1 else L.t("%d個") % list.size()}
	marks.clear()
	show_marks()
	if op == "move":
		m.toast(L.t("入れたいフォルダーを開いて、メニューから「ここに貼り付ける」を選んでください"), "note")
		return
	# On the real clipboard too, for other apps and the suggestions while typing.
	m.api(["clips", "files", JSON.stringify({paths = clip.paths})], func(d):
		m.toast(L.t("コピーしました。ほかのアプリでは Ctrl+V、フォルダーではメニューの「ここに貼り付ける」") if d.get("ok", false) else L.t("コピーしました。フォルダーのメニューから「ここに貼り付ける」を選んでください")))

func paste() -> void:
	var c := clip
	if c.op == "move":
		clip = {}
	if in_pocket(path):
		put(pocket, c.paths)
		return
	m.toast(L.t("貼り付けています…"), "busy")
	work(c.paths, c.op, {to = path})

func copy_current() -> void:
	var f = m.get_viewport().gui_get_focus_owner()
	if f is Item and f.kind == "file" and not f.data.kind in ["pocket", "new"]:
		take("copy", chosen(f.data))

func paste_outside() -> void:
	# Ctrl+V: files copied in any app. In a pocket they get its attribute and stay where they are.
	if path == POCKETS:
		return
	var at := path
	m.api(["clips", "files-now"], func(d):
		var found: Array = d.get("files", [])
		if at != path or m.overlay:
			return
		if clip.size() and (found.is_empty() or found == clip.paths):
			paste()               # our own, which may also be a move
		elif found.is_empty():
			m.toast(L.t("コピーしたファイルがありません"), "note")
		else:
			arrive(found))

func arrive(found: Array) -> void:
	# From another app, onto the open page.
	guest = {}
	if in_pocket(path):
		put(pocket, found)
	else:
		m.toast(L.t("貼り付けています…"), "busy")
		work(found, "copy", {to = path})

func new_folder() -> void:
	m.ask(L.t("フォルダーの名前"), L.t("新しいフォルダー"), func(t): call_files(["file", "mkdir", path, t], "mkdir", ""), true)

func work(ids: Array, op: String, more := {}, focus := "") -> void:
	var a := {paths = ids}
	a.merge(more)
	call_files(["files", op, JSON.stringify(a)], op, focus if focus != "" else ids[0])

func call_files(args: Array, op: String, focus: String) -> void:
	var here := path
	m.api(args, func(d):
		if not d.get("ok", false):
			m.toast(d.get("error", L.t("うまくいきませんでした。もう一度試してください")), "error")
			return
		var t: String = {unmove = L.t("元に戻しました"), restore = L.t("元に戻しました"), relabel = L.t("元に戻しました"), trash = L.t("ごみ箱に入れました"), rename = L.t("名前を変えました"), mkdir = L.t("フォルダーを作りました"), copy = L.t("コピーしました"), move = L.t("移動しました"), zip = L.t("ZIPにまとめました"), convert = L.t("変換しました"), label = L.t("タグを保存しました"), put = L.t("ポケットに入れました"), take = L.t("ポケットから外しました。ファイルは元の場所にあります")}[op]
		if int(d.get("count", 1)) > 1:
			t = {unmove = L.t("%d個を元に戻しました"), restore = L.t("%d個を元に戻しました"), relabel = L.t("%d個を元に戻しました"), trash = L.t("%d個をごみ箱に入れました"), rename = L.t("%d個の名前を変えました"), mkdir = L.t("%d個のフォルダーを作りました"), copy = L.t("%d個をコピーしました"), move = L.t("%d個を移動しました"), zip = L.t("%d個をZIPにまとめました"), convert = L.t("%d個を変換しました"), label = L.t("%d個のタグを保存しました"), put = L.t("%d個をポケットに入れました"), take = L.t("%d個をポケットから外しました。ファイルは元の場所にあります")}[op] % d.count
		if int(d.get("failed", 0)) > 0:
			t += L.t("（%d個はできませんでした）") % d.failed
		var lost: bool = d.get("lost", 0) > 0
		if lost:
			t += L.t("。このドライブではタグなどが消えます")
		var back := Callable()
		var way: Array = d.get("undo", [])
		if d.get("backs", []).size():
			back = call_files.bind(["files", "unmove", JSON.stringify({backs = d.backs})], "unmove", "")
		if way.size() and op == "trash":
			back = call_files.bind(["files", "restore", JSON.stringify({pairs = way})], "restore", "")
		elif way.size() and op in ["take", "put"]:
			back = call_files.bind(["files", "relabel", JSON.stringify({was = way})], "relabel", way[0][0])
		if op == "put" and guest.get("back", "") != "":
			see_off(t)
			return
		m.toast(t, "note" if lost or int(d.get("failed", 0)) > 0 else "done", back)
		if op != "label":
			marks.clear()
		if m.overlay and m.lib.get(m.page) == self:
			return                  # busy with something else by now; it is listed afresh later
		if photos:
			keep = focus
			load_photos()
		elif path == here and m.lib.get(m.page) == self:
			keep = d.get("path", "") if d.get("path", "") != "" else focus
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
		inside = {}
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

var peeking := false          # every sort of file, not just pictures

func peek() -> void:
	var f = m.get_viewport().gui_get_focus_owner()
	var i: int = entries.find(f.data)
	if i >= 0:
		open_viewer(i, true)

func note(t: String, big := false) -> void:
	# Words where a picture would be: the start of a text, or that there is nothing to show.
	for o in view_pics:
		o.queue_free()
	view_pics.clear()
	var s := root.size
	var w := minf(1200, s.x - 200)
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", Look.flat(m.col.card, 28))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size = Vector2(w, s.y - 260) if big else Vector2(w, 160)
	p.position = Vector2((s.x - w) / 2, 130 if big else (s.y - 160) / 2)
	var l: Label = Forms.words(m, t, Rect2(Vector2(48, 40), p.size - Vector2(96, 80)), 24, true)
	l.add_theme_font_override("font", Item.REG)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.clip_text = true
	l.vertical_alignment = VERTICAL_ALIGNMENT_TOP if big else VERTICAL_ALIGNMENT_CENTER
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if big else HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	viewer.add_child(p)
	view_pics.append(p)

func words_of(p: String) -> String:
	# The start of a file, if it is text at all.
	var f := FileAccess.open(p, FileAccess.READ)
	if not f or f.get_length() == 0:
		return ""
	var b := f.get_buffer(mini(f.get_length(), 6000))
	if b.has(0):
		return ""
	for cut in 4:                 # a character may be cut in two at the end
		var t := b.slice(0, b.size() - cut).get_string_from_utf8()
		if t != "" and t.to_utf8_buffer().size() == b.size() - cut and not t.contains("\ufffd"):
			return t
	return ""

func show_other(i: int, pic: String) -> void:
	var e: Dictionary = entries[i]
	if pic.begins_with("3d:"):
		var at := pic.find(".jpg:")
		pic = pic.substr(3, at + 1)
	var t: Texture2D = m.load_pic(pic) if pic != "" else null
	if t:
		for o in view_pics:
			o.queue_free()
		view_pics.clear()
		var p := add_pic(t)
		var to := fit_rect(t.get_size() * 100)
		p.position = to.position
		p.size = to.size
		return
	var w := words_of(e.id)
	note(w if w != "" else L.t("中を見られない種類です。Enterでアプリを開きます"), w != "")

func open_viewer(i: int, every := false) -> void:
	peeking = every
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
	viewer.pressed.connect(func():
		var e: Dictionary = entries[view_at]
		m.close_overlay()
		m.open_file(e))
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

func shows(e: Dictionary) -> bool:
	return e.kind == "image" or (peeking and not e.kind in ["folder", "pocket", "new"])

func step(d: int) -> void:
	if d == 0:
		m.back()
		return
	var i := view_at + d
	while i >= 0 and i < entries.size() and not shows(entries[i]):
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
		if e.kind != "image":
			show_other(i, r.get("files", {}).get(e.id, ""))
			return
		var t: Texture2D = m.load_pic(r.get("files", {}).get(e.id, ""))
		if not t:
			m.toast(L.t("この画像は表示できません"), "error")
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
