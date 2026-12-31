class_name Home
extends RefCounted
# The home page: the row of tiles, the round buttons below it, and what is pinned.

var m: Main
const DEFAULT_PINS := ["com.valvesoftware.Steam.desktop", "steam.desktop", "com.discordapp.Discord.desktop", "discord.desktop", "org.kde.dolphin.desktop", "org.kde.konsole.desktop", "org.kde.kate.desktop", "org.kde.kcalc.desktop", "org.gnome.Calculator.desktop"]
const TILE := 360.0
const APART := 34.0         # more room after the first tile, with a line in it
var row: Control
var tiles: Array[Item] = []
var navs: Array[Item] = []
var now: Item                # the first tile: the app used last, while it is open; null when none is
var now_id := ""             # its window
var line: Control
var last_tile: Item
var last_nav: Item
var wheel_part := 0.0        # part of a wheel notch not used yet
var wheeled := -1000         # when the wheel last turned on the home page
var row_blur: ColorRect      # covers the tiles while they scroll
var row_blur_tween: Tween

func _init(main: Main) -> void:
	m = main

func reset_pins() -> void:
	m.cfg.pins = []
	for a in m.apps:
		if a.kind == "steam":
			m.cfg.pins.append(a.id)
	for i in [m.browser] + DEFAULT_PINS:
		if m.by_id.has(i) and not i in m.cfg.pins:
			m.cfg.pins.append(i)
	m.save()

func wheel_tiles(by: float) -> void:
	# One notch is one tile; touchpads and sticks send small parts that add up.
	if signf(by) != signf(wheel_part) or Time.get_ticks_msec() - wheeled > 400:
		wheel_part = 0.0
	wheel_part += by
	wheeled = Time.get_ticks_msec()
	var n := int(wheel_part)
	if n == 0:
		return
	wheel_part -= n
	tiles[clampi(tiles.find(last_tile) + n, 0, tiles.size() - 1)].grab_focus()

func scroll_row(it: Item) -> void:
	var x := row.position.x
	var l := x + it.position.x
	if l < m.MARGIN:
		x += m.MARGIN - l
	elif l + TILE > m.size.x - m.MARGIN:
		x -= l + TILE - (m.size.x - m.MARGIN)
	smear_row(x - row.position.x, 0.18)
	m.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT).tween_property(row, "position:x", x, 0.18)

func build_home() -> void:
	m.clear(m.pages.home)
	tiles.clear()
	now = null
	now_id = ""
	line = null
	navs.clear()
	m.last_focus.erase("home")
	row = Control.new()
	row.position = Vector2(m.MARGIN, 0)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.pages.home.add_child(row)
	for id in m.cfg.pins:
		if m.by_id.has(id):
			var a: Dictionary = m.by_id[id]
			var t := Item.new(m, "tile", a.name)
			t.data = a
			t.pressed.connect(func(): m.launch(a))
			t.options.connect(tile_menu.bind(a))
			add_tile(t)
			m.icon_queue.append([t, a])
	var more := Item.new(m, "tile", L.t("すべてのアプリ"), "apps")
	more.pressed.connect(m.go.bind("apps"))
	add_tile(more)
	var round := [[L.t("すべてのアプリ"), "apps", m.go.bind("apps")], [L.t("開いているアプリ"), "tasks", m.go.bind("tasks")], [L.t("インターネット"), "web", m.web], [L.t("ファイル"), "files", m.go.bind("files")], [L.t("ギャラリー"), "photo", m.go.bind("photos")], [L.t("クリップボード"), "clip", m.go.bind("clips")], [L.t("設定"), "settings", m.go.bind("settings")], [L.t("デスクトップ"), "desktop", func(): m.link.cmd("desktop")], [L.t("電源"), "power", m.power_menu]]
	if m.own_session:
		round = round.filter(func(n): return n[1] != "desktop")      # there is none behind this one
	for n in round:
		var i := Item.new(m, "nav", n[0], n[1])
		i.danger = n[1] == "power"
		i.pressed.connect(n[2])
		m.pages.home.add_child(i)
		navs.append(i)
	for i in navs.size():
		navs[i].focus_neighbor_left = navs[i].get_path_to(navs[posmod(i - 1, navs.size())])
		navs[i].focus_neighbor_right = navs[i].get_path_to(navs[(i + 1) % navs.size()])
		navs[i].focus_neighbor_bottom = NodePath(".")
	for t in tiles:
		t.focus_neighbor_bottom = t.get_path_to(navs[0])
		t.focus_neighbor_top = NodePath(".")
	row_blur = ColorRect.new()
	row_blur.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row_blur.visible = false
	row_blur.z_index = 2         # the focused tile is at 1
	row_blur.material = ShaderMaterial.new()
	row_blur.material.shader = preload("res://row.gdshader")
	m.pages.home.add_child(row_blur)
	m.pages.home.move_child(row_blur, row.get_index() + 1)
	last_tile = tiles[0]
	show_now()
	mark_running()
	m.layout()

func add_tile(t: Item) -> void:
	t.custom_minimum_size = Vector2(TILE, TILE)
	t.size = t.custom_minimum_size
	t.position = Vector2(tiles.size() * (TILE + 30), 0)
	row.add_child(t)
	tiles.append(t)

func pinned() -> Array:
	return tiles.filter(func(t): return t != now)

func last_window() -> Dictionary:
	var st := m.stage
	for r in m.recent:
		for w in m.windows:
			if w.id == r:
				return w
		if r == st.stage_id:         # so new that it is not in the list yet
			return {id = r, title = st.stage_title, app = st.stage_app}
	return m.windows[0] if m.windows.size() else {}

func show_now() -> void:
	# Called when the home page is about to be seen, and on it when windows come and go.
	if not row:
		return
	var w := last_window()
	now_id = w.get("id", "")
	var name: String = w.app.get("name", w.title) if w.size() else ""
	if (now and w.size() and now.data == w.app and now.title == name) or (not now and w.is_empty()):
		return
	var old := now
	var had: bool = old != null and old.has_focus()
	if old:
		tiles.erase(old)
		if last_tile == old:
			last_tile = null
		if m.last_focus.get("home") == old:
			m.last_focus.erase("home")
		row.remove_child(old)
		old.queue_free()
		now = null
	if w.size():
		now = Item.new(m, "tile", name)
		now.open_now = true
		now.data = w.app
		now.custom_minimum_size = Vector2(TILE, TILE)
		now.size = now.custom_minimum_size
		now.pressed.connect(func(): m.switch_to(now_id))
		now.options.connect(func():
			if now.data.has("id"):
				tile_menu(now.data, true)
			else:
				m.dialog(now.title, [[L.t("アプリを閉じる"), m.close_windows.bind([now_id]), false], [L.t("やめる"), Callable(), false]]))
		row.add_child(now)
		tiles.push_front(now)
		now.focus_neighbor_top = NodePath(".")
		now.focus_neighbor_bottom = now.get_path_to(last_nav if is_instance_valid(last_nav) and last_nav.is_inside_tree() else navs[0])
		if w.app.size():
			m.set_icon(now, w.app)
	if not line:
		line = Control.new()
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.draw.connect(func(): line.draw_rect(Rect2(0, 0, 4, 200), m.col.line))
		row.add_child(line)
	line.visible = now != null
	line.position = Vector2(TILE + (30 + APART) / 2 - 2, (TILE - 200) / 2)
	var x := 0.0
	for t in tiles:
		t.position = Vector2(x, 0)
		x += TILE + 30 + (APART if t == now else 0.0)
	if not last_tile:
		last_tile = tiles[0]
	for n in navs:
		n.focus_neighbor_top = n.get_path_to(last_tile)
	if had and m.page == "home" and not m.overlay:
		m.quiet = true
		tiles[0].grab_focus()
	if OS.get_environment("TILE_HOME_LOG") != "":
		print("NOW ", name)

func mark_running() -> void:
	for t in tiles:
		t.running = t.data.has("id") and m.windows_of(t.data.id).size() > 0
		t.queue_redraw()
	for n in navs:
		if n.icon == "tasks":
			n.badge = m.windows.size()
			if OS.get_environment("TILE_HOME_LOG") != "":
				print("OPEN ", n.badge)
			n.queue_redraw()

func open_tile(i: int) -> void:
	# Super+1 to 9, from anywhere.
	# The first tile does not count, or the numbers would change with every app.
	var list := pinned()
	if i >= list.size() or list[i].data.get("id", "") == "":
		return
	var a: Dictionary = list[i].data
	var open_ids := m.windows_of(a.id)
	if m.page == "stage" and open_ids.size():
		if not m.stage.stage_id in open_ids:
			m.link.cmd("activate:" + open_ids[0])
		return
	if m.page != "home" or not m.active:
		m.link.cmd("home")
		if m.page == "stage":
			m.stage.leave_stage(false)
		elif m.page != "home":
			m.go("home")
		await m.get_tree().create_timer(m.stage.FLY).timeout
	if m.page == "home" and is_instance_valid(list[i]):
		m.quiet = true
		list[i].grab_focus()
		m.launch(a)

func smear_row(dist: float, time: float) -> void:
	if row_blur_tween:
		row_blur_tween.kill()
	if m.cfg.blur <= 0 or absf(dist) < 20 or not row_blur:
		if row_blur:
			row_blur.visible = false
		return
	var mat: ShaderMaterial = row_blur.material
	row_blur.position = Vector2(0, row.position.y - 60)
	row_blur.size = Vector2(m.size.x, TILE + 160)
	row_blur.visible = true
	# An ease-out (quad) move starts at twice its average speed and slows down evenly.
	row_blur_tween = row_blur.create_tween()
	row_blur_tween.tween_method(func(v: float): mat.set_shader_parameter("amount", v), 2 * dist / time * m.stage.shutter() / m.size.x, 0.0, time)
	row_blur_tween.tween_callback(func(): row_blur.visible = false)

func tile_menu(a: Dictionary, first := false) -> void:
	var i: int = m.cfg.pins.find(a.id)
	var b := []
	var ids := m.windows_of(a.id)
	if ids.size():
		b.append([L.t("アプリを閉じる"), m.close_windows.bind(ids), false])
		if a.kind == "app":
			b.append([L.t("もう一つ開く"), func(): m.launch(a, true), false])
	if i < 0:
		b.append([L.t("ホームに追加"), func():
			m.cfg.pins.append(a.id)
			pins_changed(a.id), false])
	else:
		if m.page == "home" and not first:
			if i > 0:
				b.append([L.t("左へ動かす"), swap_pin.bind(i, i - 1), false])
			if i < m.cfg.pins.size() - 1:
				b.append([L.t("右へ動かす"), swap_pin.bind(i, i + 1), false])
		b.append([L.t("ホームから外す"), func():
			m.cfg.pins.remove_at(i)
			pins_changed(""), true])
	b.append([L.t("やめる"), Callable(), false])
	m.dialog(a.name, b)

func swap_pin(i: int, j: int) -> void:
	var t = m.cfg.pins[i]
	m.cfg.pins[i] = m.cfg.pins[j]
	m.cfg.pins[j] = t
	pins_changed(t)

func pins_changed(id: String) -> void:
	m.save()
	build_home()
	for c in m.grid.get_children():
		c.selected = c.data.id in m.cfg.pins
		c.queue_redraw()
	if m.page == "home":
		for t in pinned():
			if t.data.get("id", "") == id:
				t.grab_focus()
				return
		tiles[0].grab_focus()
