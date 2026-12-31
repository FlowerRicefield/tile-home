class_name Grab
extends RefCounted
# A file held with the mouse: a small copy of it follows the pointer, and the pockets line up at the bottom to drop it on.
# Nothing is moved by this. Let go anywhere else, or press Esc, and nothing has happened.

var m: Main
var lib: Library
var list := []                # the entries in hand; empty while nothing is held
var ghost: Item
var shelf: Panel
var chips := []               # [Item, pocket]; an empty pocket is "a new one"

func _init(main: Main, library: Library) -> void:
	m = main
	lib = library

func start(e: Dictionary, from: Item) -> void:
	list = lib.chosen(e)
	m.banding = true              # the release must not open the file under the pointer
	ghost = Item.new(m, "file", e.name)
	ghost.custom_minimum_size = Vector2(200, 170)
	ghost.size = ghost.custom_minimum_size
	ghost.data = {kind = e.kind}
	ghost.tex = from.tex
	ghost.focus_mode = Control.FOCUS_NONE
	ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ghost.z_index = 60
	m.add_child(ghost)
	if from.thumb:
		ghost.set_thumb(from.thumb, false)
	if list.size() > 1:
		var n := Panel.new()
		n.add_theme_stylebox_override("panel", Look.flat(m.col.accent, 24))
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
		n.size = Vector2(58, 48)
		n.position = Vector2(164, -18)
		var l: Label = Forms.words(m, str(list.size()), Rect2(0, 0, 58, 48), 24)
		l.add_theme_color_override("font_color", m.col.on)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		n.add_child(l)
		ghost.add_child(n)
	move(m.get_global_mouse_position())
	var mine := ghost
	m.api(["ls", Library.POCKETS], func(d):
		if ghost == mine and is_instance_valid(mine):
			show_shelf(d.get("entries", [])))

func show_shelf(pockets: Array) -> void:
	# Two rows at most, so that the files stay in sight; "a new one" always has its place.
	var width: float = m.size.x - 2 * m.MARGIN
	var made := []
	var x := 24.0
	var row := 0
	var last := L.wide(L.t("新しいポケット"), 180, 100)
	for p in pockets:
		if p.kind != "pocket" or p.id == lib.path:
			continue
		var w := minf(L.wide(p.name, 160, 64), 340)
		if x + w + (last + 14 if row == 1 else 0.0) > width - 24:
			if row == 1:
				break
			row = 1
			x = 24.0
		made.append([p.name, p, Rect2(x, 58 + row * 88, w, 74)])
		x += w + 14
	if x + last > width - 24:
		row += 1
		x = 24.0
	made.append(["+  " + L.t("新しいポケット"), {}, Rect2(x, 58 + row * 88, last, 74)])
	shelf = Panel.new()
	var s := Look.flat(m.col.bg, 28)
	s.border_color = m.col.line
	s.set_border_width_all(2)
	s.shadow_color = Color(0, 0, 0, 0.25)
	s.shadow_size = 24
	shelf.add_theme_stylebox_override("panel", s)
	shelf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shelf.z_index = 40
	shelf.size = Vector2(width, 156 + row * 88)
	var y: float = m.size.y - 90 - shelf.size.y
	shelf.position = Vector2(m.MARGIN, y + 40)
	shelf.modulate.a = 0
	shelf.add_child(Forms.words(m, L.t("ポケットに落とすと入ります。ファイルは元の場所のままです"), Rect2(28, 14, width - 56, 34), 22))
	for c in made:
		var i := Item.new(m, "tab", c[0])
		i.focus_mode = Control.FOCUS_NONE
		i.mouse_filter = Control.MOUSE_FILTER_IGNORE
		i.position = c[2].position
		i.size = c[2].size
		shelf.add_child(i)
		chips.append([i, c[1]])
	m.add_child(shelf)
	var tw := shelf.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(shelf, "position:y", y, 0.16)
	tw.tween_property(shelf, "modulate:a", 1.0, 0.12)

func move(p: Vector2) -> void:
	ghost.position = p + Vector2(18, 14)
	for c in chips:
		var on: bool = c[0].get_global_rect().grow(7).has_point(p)
		if c[0].selected != on:
			c[0].selected = on
			c[0].queue_redraw()
			if on:
				m.sound("move")

func release(p: Vector2) -> void:
	var held := list
	move(p)
	var hit := chips.filter(func(c): return c[0].selected)
	stop()
	if hit.is_empty():
		return
	m.sound("ok")
	var ids := held.map(func(e): return e.id)
	lib.guest = {}
	if hit[0][1].is_empty():
		lib.new_pocket(ids)
	else:
		lib.put(hit[0][1], ids)

func stop() -> void:
	if list.is_empty():
		return
	list = []
	chips.clear()
	ghost.queue_free()
	ghost = null
	if shelf:
		shelf.queue_free()
		shelf = null
	(func(): m.banding = false).call_deferred()
