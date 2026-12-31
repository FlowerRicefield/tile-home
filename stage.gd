class_name Stage
extends RefCounted
# The stage: where the window of an app sits inside Tile Home, alone or with a second one, and the bar below it.

var m: Main
const FLY := 0.32            # seconds a tile takes to become an app, and back
# The "stage" is where an app window sits inside Tile Home.
# GAP and BAR must match backend/shell.js.
const GAP := 12.0
const BAR := 84.0
var card: Item
var choosing := false        # the second app is already picked and on its way
var want_split := false
var pill_drag := []          # [window id, start x] while an app name in the bar is dragged
var split := {}              # last "layout" event while two apps are side by side
var pair: Array = [null, null]   # stand-in cards behind the two apps
var picker: Control
var mark: Control            # highlight around the selected app
var mark_rect := Rect2()
var mark_tween: Tween
var dock: Control
var dock_items: Array[Item] = []
var stage_app := {}
var stage_id := ""           # window on stage; "" while an app is still opening
var stage_title := ""
var stage_tween: Tween
var stage_n := 0
var dividing := false
var stage_full := false

func _init(main: Main) -> void:
	m = main

func stage_rect() -> Rect2:
	return Rect2(GAP, GAP, m.size.x - 2 * GAP, m.size.y - GAP - BAR)

func build_stage() -> void:
	dock = Control.new()
	dock.set_anchors_preset(Control.PRESET_FULL_RECT)
	dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dock.draw.connect(func():
		var n := Time.get_datetime_dict_from_system()
		var clock := "%d:%02d" % [n.hour, n.minute]
		var w := Item.BOLD.get_string_size(clock, 0, -1, 30).x
		m.say(dock, Item.BOLD, clock, Vector2(m.size.x - 32 - w, m.size.y - 31), 30, m.col.text)
		if not split.is_empty() and not split.pending:
			m.say(dock, Item.REG, L.t("Super+Space で2つに戻す") if split.zoom else L.t("Super+Space で拡大"), Vector2(m.size.x - 742, m.size.y - 34), 20, m.col.sub))
	m.pages.stage.add_child(dock)
	mark = Control.new()
	mark.set_anchors_preset(Control.PRESET_FULL_RECT)
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.visible = false
	mark.draw.connect(func():
		var s := StyleBoxFlat.new()
		s.draw_center = false
		s.border_color = m.col.accent
		s.set_border_width_all(6)
		s.set_corner_radius_all(14)
		mark.draw_style_box(s, mark_rect.grow(7)))
	m.pages.stage.add_child(mark)

func make_card(a: Dictionary, title: String) -> Item:
	var c := Item.new(m, "card", a.get("name", title))
	c.focus_mode = Control.FOCUS_NONE
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.data = {app = a}
	m.pages.stage.add_child(c)
	m.pages.stage.move_child(c, 0)
	if not a.is_empty():
		m.set_icon(c, a)
	return c

func set_card(a: Dictionary, title: String) -> void:
	if card:
		card.queue_free()
	stage_app = a
	card = make_card(a, title)

func place(c: Item, r: Rect2) -> void:
	c.position = r.position
	c.size = r.size

func card_rect(r: Rect2) -> void:
	place(card, r)

func caption(t: String) -> void:
	# The part after # is what Alt+Tab calls this window (tabbox/); on other pages it is home.
	var n: String = {files = "files:" + L.t("ファイル"), photos = "photos:" + L.t("ギャラリー")}.get(m.opened, "")
	DisplayServer.window_set_title("Tile Home" + t + (" #" + n if n != "" and m.page in ["stage", m.opened] else ""))

func tell(sign: String, r: Rect2, sec: float) -> void:
	# The KWin effect reads this to move the app's window along with our card (effect/).
	caption(" %s%.4f,%.4f,%.4f,%.4f,%d,%.3f" % [sign, r.position.x / m.size.x, r.position.y / m.size.y, r.size.x / m.size.x, r.size.y / m.size.y, int(sec * 1000), shutter() * 1000])

func tile_of(a: Dictionary) -> Item:
	for t in m.home.pinned():
		if t.data.get("id", "") == a.get("id", "-"):
			return t
	return null

func home_rect(target: Item) -> Rect2:
	# Where the tile will be once the row has finished scrolling.
	if not target:
		return Rect2(m.size / 2 - Vector2(180, 180), Vector2(360, 360))
	return Rect2(clampf(m.home.row.position.x + target.position.x, m.MARGIN, m.size.x - m.MARGIN - m.home.TILE), m.home.row.position.y, m.home.TILE, m.home.TILE)

func now_rect() -> Rect2:
	# The first tile, where an app that stays open goes; the row scrolls back to it.
	return Rect2(m.MARGIN, m.home.row.position.y, m.home.TILE, m.home.TILE)

func shutter() -> float:
	# How long the "camera" stays open, in seconds: motion blur is speed times this.
	return m.cfg.blur / 100.0 * 0.033

func blur_amount() -> float:
	return shutter() * 7.5

func smear(c: Item, from: Rect2, to: Rect2, time: float) -> void:
	# Motion blur while a card flies. It has its own tween, so it always ends sharp.
	if blur_amount() <= 0 or c.get_parent() is CanvasGroup:
		return
	var still := func(a: float, w: float, b: float, v: float) -> float:
		return a + w / 2 if absf(w - v) < 1 else a + w * (b - a) / (w - v)
	var g := CanvasGroup.new()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://motion.gdshader")
	mat.set_shader_parameter("focus", Vector2(still.call(from.position.x, from.size.x, to.position.x, to.size.x), still.call(from.position.y, from.size.y, to.position.y, to.size.y)) / m.size)
	g.material = mat
	var home := c.get_parent()
	home.add_child(g)
	home.move_child(g, c.get_index())
	c.reparent(g, false)
	var tw := g.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float): mat.set_shader_parameter("amount", v), blur_amount(), 0.0, time)
	var id := c.get_instance_id()
	tw.tween_callback(func():
		var it: Item = instance_from_id(id) if is_instance_id_valid(id) else null
		if it and it.get_parent() == g:
			var at := g.get_index()
			it.reparent(home, false)
			home.move_child(it, at)
		g.queue_free())

func fly(tw: Tween, c: Item, from: Rect2, to: Rect2, time: float) -> void:
	place(c, from)
	smear(c, from, to, time)
	var id := c.get_instance_id()       # the card may be replaced on the way
	tw.tween_method(func(k: float): if is_instance_id_valid(id): place(instance_from_id(id), Rect2(from.position.lerp(to.position, k), from.size.lerp(to.size, k))), 0.0, 1.0, time)

func arr_rect(a: Array) -> Rect2:
	return Rect2(a[0], a[1], a[2], a[3])

func slot_rect(i: int) -> Rect2:
	return arr_rect(split.full if split.zoom and split.sel == i else split.rects[i])

func free_side() -> int:
	return 0 if split.ids[0] == "" else 1

func drop_pair() -> void:
	choosing = false
	for i in 2:
		if pair[i]:
			pair[i].queue_free()
			pair[i] = null
	close_picker()
	if mark:
		mark.visible = false

func sync_split(was := {}) -> void:
	card.visible = split.is_empty()
	if split.is_empty():
		drop_pair()
		return
	for i in 2:
		if split.ids[i] == "":
			continue
		var a := m.app_for(split.cls[i])
		if pair[i] and (pair[i].data.app != a or a.is_empty()):
			pair[i].queue_free()
			pair[i] = null
		if not pair[i]:
			pair[i] = make_card(a, split.titles[i])
		pair[i].sub = ""
		pair[i].visible = true
		pair[i].modulate.a = 1
		pair[i].queue_redraw()
		place(pair[i], arr_rect(split.rects[i]))
	if split.pending:
		mark.visible = false
		if picker and picker.get_meta("side") != free_side():
			close_picker()
			for i in 2:
				if pair[i] and split.ids[i] == "":
					pair[i].queue_free()
					pair[i] = null
		if not picker and not choosing:
			open_picker()
		return
	close_picker()
	choosing = false
	var to := slot_rect(int(split.sel))
	if mark_tween:
		mark_tween.kill()
	if mark.visible and not was.is_empty() and not dividing:
		# Keep pace with the window, which grows or shrinks over the same time.
		var from := mark_rect
		var zooming: bool = was.zoom != split.zoom
		mark_tween = m.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		mark_tween.tween_method(func(k: float):
			mark_rect = Rect2(from.position.lerp(to.position, k), from.size.lerp(to.size, k))
			mark.queue_redraw(), 0.0, 1.0, 0.26 if zooming else 0.12)
	else:
		mark_rect = to
		mark.visible = true
		mark.queue_redraw()

func close_picker() -> void:
	if picker:
		picker.queue_free()
		picker = null

func open_picker() -> void:
	var r := arr_rect(split.rects[free_side()])
	picker = Control.new()
	picker.set_meta("side", free_side())
	picker.position = r.position
	picker.size = r.size
	m.pages.stage.add_child(picker)
	var l := Label.new()
	l.text = L.t("となりに並べるアプリを選んでください")
	l.add_theme_font_override("font", Item.BOLD)
	l.add_theme_font_size_override("font_size", 28)
	l.add_theme_color_override("font_color", m.col.text)
	l.position = Vector2(16, 20)
	picker.add_child(l)
	var choices := []
	for w in m.windows:
		if not w.id in split.ids:
			choices.append([w.app, w.app.get("name", w.title), w.id])
	for id in m.cfg.pins:
		if m.by_id.has(id) and m.windows_of(id).is_empty():
			choices.append([m.by_id[id], m.by_id[id].name, ""])
	var cols := maxi(1, int((r.size.x + 4) / 230))
	for i in mini(choices.size(), cols * 4):
		var c: Array = choices[i]
		var it := Item.new(m, "cell", c[1])
		it.on_press = true
		it.focus_mode = Control.FOCUS_NONE
		it.selected = c[2] != ""
		it.position = Vector2(12 + (i % cols) * 230, 84 + (i / cols) * 220)
		it.size = Vector2(214, 204)
		it.pressed.connect(func(): pick(it, c[0], c[1], c[2]))
		picker.add_child(it)
		if not c[0].is_empty():
			m.icon_queue.append([it, c[0]])
	picker.modulate.a = 0
	m.create_tween().tween_property(picker, "modulate:a", 1.0, 0.25)

func pick(it: Item, a: Dictionary, title: String, id: String) -> void:
	var from := it.get_global_rect()
	picker.visible = false       # stays allocated so that it is not opened again
	var side := free_side()
	pair[side] = make_card(a, title)
	var c: Item = pair[side]
	var tw := m.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	fly(tw, c, from, arr_rect(split.rects[side]), 0.24)
	bring_second(c, a, id)

func bring_second(c: Item, a: Dictionary, id: String) -> void:
	stage_n += 1
	var n := stage_n
	if id != "":
		await m.get_tree().create_timer(0.24).timeout
		m.link.cmd("activate:" + id)
		return
	if a.kind == "steam":
		m.api(["launch-steam", a.appid])
	else:
		m.api(["launch", a.path])
	await m.get_tree().create_timer(1.2).timeout
	if is_instance_valid(c) and not split.is_empty() and split.pending:
		c.sub = L.t("開いています…")
		c.queue_redraw()
	await m.get_tree().create_timer(60.0 if a.kind == "steam" else 15.0).timeout
	if n == stage_n and not split.is_empty() and split.pending:
		m.link.cmd("unsplit")

func open_beside(a: Dictionary, title: String, id: String) -> void:
	# From home: the app used last goes left, the pressed tile grows into the right half.
	m.ctrl = false
	var left := {}
	for r in m.recent + m.windows.map(func(w): return w.id):
		for w in m.windows:
			if left.is_empty() and w.id == r and r != id:
				left = w
	if left.is_empty():
		# Nothing to pair with yet: open it, then offer the choice for the other side.
		want_split = true
		if id != "":
			m.switch_to(id)
		else:
			m.launch(a)
		return
	var f := m.get_viewport().gui_get_focus_owner()
	var from := Rect2(m.size / 2 - Vector2(180, 180), Vector2(360, 360))
	if f is Item and f.kind in ["tile", "cell", "task", "file"]:
		from = f.get_global_rect()
	var old: Control = m.pages[m.page]
	drop_pair()
	split = {}
	stage_id = ""
	set_card(left.app, left.title)
	card.visible = false
	m.go("stage")
	fill_dock()
	mark.visible = false
	choosing = true
	var full := stage_rect()
	var w := (full.size.x - 16) / 2
	pair[0] = make_card(left.app, left.title)
	pair[1] = make_card(a, title)
	place(pair[0], Rect2(full.position, Vector2(w, full.size.y)))
	pair[0].modulate.a = 0
	dock.modulate.a = 0
	old.visible = true
	old.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	stage_tween = m.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	fly(stage_tween, pair[1], from, Rect2(full.position + Vector2(w + 16, 0), Vector2(w, full.size.y)), 0.24)
	stage_tween.tween_property(pair[0], "modulate:a", 1.0, 0.2)
	stage_tween.tween_property(old, "modulate:a", 0.0, 0.18)
	stage_tween.tween_property(dock, "modulate:a", 1.0, 0.24)
	for i in dock_items:
		i.modulate.a = 0
		stage_tween.tween_property(i, "modulate:a", 1.0, 0.24)
	var second: Item = pair[1]
	await m.get_tree().create_timer(0.26).timeout
	old.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	old.modulate.a = 1
	if m.page != "stage":
		return
	old.visible = false
	m.link.cmd("beside:" + left.id)
	bring_second(second, a, id)

func open_stage(a: Dictionary, title: String, id := "") -> void:
	# The pressed tile grows into the place where the app will appear.
	var f := m.get_viewport().gui_get_focus_owner()
	var from := Rect2(m.size / 2 - Vector2(180, 180), Vector2(360, 360))
	if f is Item and f.kind in ["tile", "cell", "task", "file"]:
		from = f.get_global_rect()
	if m.page == "home" and id != "" and id == m.home.now_id and m.home.now and not (f is Item and f.kind == "tile" and f.data == a):
		from = m.home.now.get_global_rect()      # called back with Super, whatever is selected
	var old: Control = m.pages[m.page]
	stage_n += 1
	stage_id = ""
	stage_title = title
	set_card(a, title)
	m.go("stage")
	fill_dock()
	old.visible = true
	old.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	dock.modulate.a = 0
	mark.visible = false
	var to := stage_rect()
	var slot: int = split.ids.find(id) if id != "" and not split.is_empty() else -1
	for i in 2:
		if pair[i]:
			pair[i].visible = slot >= 0 and i != slot
	if slot >= 0:
		to = arr_rect(split.rects[slot])
	stage_tween = m.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	fly(stage_tween, card, from, to, FLY)
	if slot >= 0 and pair[1 - slot]:
		place(pair[1 - slot], arr_rect(split.rects[1 - slot]))
		pair[1 - slot].modulate.a = 0
		stage_tween.tween_property(pair[1 - slot], "modulate:a", 1.0, 0.24)
	stage_tween.tween_property(old, "modulate:a", 0.0, 0.18)
	stage_tween.tween_property(dock, "modulate:a", 1.0, 0.24)
	for i in dock_items:
		i.modulate.a = 0
		stage_tween.tween_property(i, "modulate:a", 1.0, 0.24)
	stage_tween.chain().tween_callback(func():
		old.visible = m.page != "stage" and m.pages[m.page] == old
		old.modulate.a = 1)
	# go() may kill the tween, so the page is made usable again independently.
	m.get_tree().create_timer(FLY + 0.05).timeout.connect(func():
		old.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
		if m.page == "stage":
			old.visible = false
		old.modulate.a = 1)

func leave_stage(returning := true) -> void:
	# Each app on stage shrinks into the first tile; one that was closed into its own, if it has one.
	stage_n += 1
	want_split = false
	var leaving := []        # [card, rect]
	if not split.is_empty() and split.pending:
		leaving.append([card, arr_rect(split.rects[1 - free_side()])])
		card.visible = true
		for i in 2:
			if pair[i]:
				pair[i].visible = false
	elif split.is_empty():
		leaving.append([card, Rect2(Vector2.ZERO, m.size) if m.bigs.get(stage_id, false) else stage_rect()])
		card.visible = true
		for i in 2:
			if pair[i]:
				pair[i].visible = false
	else:
		card.visible = false
		for i in [1 - int(split.sel), int(split.sel)]:
			if pair[i]:
				pair[i].visible = not split.zoom or i == int(split.sel)
				if pair[i].visible:
					leaving.append([pair[i], slot_rect(i)])
	close_picker()
	mark.visible = false
	var dest := m.came_from if returning and m.came_from != "" else "home"
	m.came_from = ""
	if returning and stage_id != "":
		# Closed, though the list of windows may not say so yet.
		m.recent.erase(stage_id)
		m.windows = m.windows.filter(func(w): return w.id != stage_id)
		m.home.mark_running()
		stage_id = ""
	m.pages[dest].focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	m.go(dest)
	caption("")
	stage_id = ""
	m.pages.stage.visible = true
	stage_tween = m.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	for l in leaving:
		var c: Item = l[0]
		var target: Item = null
		if dest == "home":
			target = tile_of(c.data.app) if returning or not m.home.now else m.home.now
		if target:
			m.quiet = true
			target.grab_focus()
		if target and target == m.home.now:
			# Its band comes once the card, which has none, has landed.
			target.band = 0.0
			target.create_tween().tween_property(target, "band", 1.0, 0.16).set_delay(FLY)
		c.sub = ""
		c.modulate.a = 1
		var to := home_rect(target)
		fly(stage_tween, c, l[1], to, FLY)
		if not target:
			stage_tween.tween_property(c, "modulate:a", 0.0, FLY)
	stage_tween.tween_property(dock, "modulate:a", 0.0, 0.15)
	for i in dock_items:
		stage_tween.tween_property(i, "modulate:a", 0.0, 0.15)
	stage_tween.chain().tween_callback(func():
		m.pages.stage.visible = m.page == "stage"
		dock.modulate.a = 1)

func fill_dock() -> void:
	for i in dock_items:
		i.queue_free()
	dock_items.clear()
	if m.page == "stage":
		dock.modulate.a = 1      # otherwise it is fading away
	var y := m.size.y - BAR + 10
	var x := 20.0
	var add := func(at: float, title: String, ic: String, w: float, press: Callable) -> Item:
		var i := Item.new(m, "dock", title, ic)
		i.focus_mode = Control.FOCUS_NONE
		i.position = Vector2(at, y)
		i.size = Vector2(w, 64)
		i.pressed.connect(press)
		if m.page != "stage":
			i.modulate.a = 0
		m.pages.stage.add_child(i)
		dock_items.append(i)
		return i
	add.call(x, L.t("ホーム"), "home", 160.0, func():
		m.came_from = ""
		if stage_id == "": leave_stage()
		else: m.link.cmd("home"))
	x += 190
	var two := not split.is_empty()
	var right := m.size.x - (718 if two else 518) - (78 if m.cursor_on else 0)
	var order := m.windows
	if two:
		# The pair comes first, left app on the left.
		order = m.windows.filter(func(w): return w.id in split.ids)
		order.sort_custom(func(p, q): return split.ids.find(p.id) < split.ids.find(q.id))
		order += m.windows.filter(func(w): return not w.id in split.ids)
	for w in order:
		var on: bool = w.id == stage_id or (two and w.id in split.ids)
		var wide := minf(300, 92 + Item.BOLD.get_string_size(w.app.get("name", w.title), 0, -1, 24).x) if on else 68.0
		if x + wide > right:
			break
		var i: Item = add.call(x, w.app.get("name", w.title) if on else "", "", wide, func():
			if on and two:
				pill_drag = [w.id, m.get_viewport().get_mouse_position().x]
			if w.id == stage_id:
				return
			m.came_from = ""
			if m.ctrl and not two and stage_id != "":
				choosing = true
				m.link.cmd("split")
			m.link.cmd("activate:" + w.id))
		i.selected = w.id == stage_id
		i.running = on
		i.sub = w.app.get("name", w.title)
		if not w.app.is_empty():
			m.set_icon(i, w.app)
		x += wide + 10
	if two:
		add.call(m.size.x - 418, L.t("1つに戻す"), "single", 210.0, func(): m.link.cmd("unsplit"))
	elif stage_id != "":
		add.call(m.size.x - 498, L.t("2つ並べる"), "split", 210.0, func(): m.link.cmd("split"))
		add.call(m.size.x - 278, "", "max", 68.0, func(): m.link.cmd("max"))
	if m.cursor_on:
		var c: Item = add.call(m.size.x - (792 if two else 592), "", "gamepad", 68.0, func(): m.link.cmd("cursor"))
		c.lit = true
	add.call(m.size.x - 200, "", "mute" if m.stat.get("muted", false) else "sound", 68.0, func(): m.link.cmd("quick"))
	dock.queue_redraw()
