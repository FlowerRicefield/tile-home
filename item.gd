class_name Item extends Control
# One focusable element. `kind` selects how it is drawn.
signal pressed
signal options
signal adjusted(value: int)

const BOLD := preload("res://fonts/LINESeedJP-Bold.ttf")
const REG := preload("res://fonts/LINESeedJP-Regular.ttf")
const ROUND := preload("res://rounded.gdshader")

var main                      # Main
var kind := "row"             # tile nav cell cat row button
var title := ""
var sub := ""
var icon := ""                # Icons name
var tex: Texture2D
var cover := false            # tex fills the tile
var logo: Texture2D
var tint := Color.WHITE
var control := ""             # row: "" toggle slider radio value link
var value: Variant = ""
var selected := false
var danger := false
var running := false
var badge := 0
var hover := false
var on_press := false        # act on press; used where focus jumps back to an app
var closable := false
signal closed
signal moved(dir: int)       # viewer: -1 previous, 1 next, 0 close
var data := {}
var pulse := 0.0
var thumb: Texture2D
var dragging := false

func _init(m, k: String, t := "", ic := "") -> void:
	main = m
	kind = k
	title = t
	icon = ic
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

func _ready() -> void:
	focus_entered.connect(func():
		z_index = 1
		pulse = 0.0
		main.on_focus(self)
		queue_redraw())
	if kind == "dock" or on_press:
		mouse_entered.connect(func(): hover = true; queue_redraw())
		mouse_exited.connect(func(): hover = false; queue_redraw())
	focus_exited.connect(func():
		z_index = 0
		queue_redraw())

func _process(dt: float) -> void:
	if has_focus() and main.active:
		pulse += dt
		queue_redraw()

func set_cover(t: Texture2D) -> void:
	tex = t
	cover = true
	var r := TextureRect.new()
	r.texture = t
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.show_behind_parent = true
	var m := ShaderMaterial.new()
	m.shader = ROUND
	m.set_shader_parameter("rect_size", size.max(custom_minimum_size))
	resized.connect(func(): m.set_shader_parameter("rect_size", size))
	m.set_shader_parameter("tex_size", t.get_size())
	m.set_shader_parameter("radius", 28.0)
	r.material = m
	add_child(r)
	queue_redraw()

func set_thumb(t: Texture2D, video: bool) -> void:
	thumb = t
	var h := custom_minimum_size.y - (0 if title == "" else 60)
	var r := TextureRect.new()
	r.texture = t
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.size = Vector2(custom_minimum_size.x, h)
	var m := ShaderMaterial.new()
	m.shader = ROUND
	m.set_shader_parameter("rect_size", r.size)
	m.set_shader_parameter("tex_size", t.get_size())
	m.set_shader_parameter("radius", 24.0)
	r.material = m
	add_child(r)
	if video:
		var p := Control.new()
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.draw.connect(func():
			var c := r.size / 2
			p.draw_circle(c, 36, Color(0, 0, 0, 0.6), true, -1, true)
			p.draw_colored_polygon(PackedVector2Array([c + Vector2(-11, -17), c + Vector2(19, 0), c + Vector2(-11, 17)]), Color.WHITE))
		add_child(p)
	queue_redraw()

func _viewer_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		match e.button_index:
			MOUSE_BUTTON_LEFT:
				if e.position.y < 110 and e.position.x > size.x - 130:
					moved.emit(0)
				elif e.position.x < size.x * 0.25:
					moved.emit(-1)
				elif e.position.x > size.x * 0.75:
					moved.emit(1)
			MOUSE_BUTTON_WHEEL_UP: moved.emit(-1)
			MOUSE_BUTTON_WHEEL_DOWN: moved.emit(1)
			MOUSE_BUTTON_RIGHT: options.emit()
	elif e.is_action_pressed("ui_left", true):
		moved.emit(-1)
	elif e.is_action_pressed("ui_right", true) or e.is_action_pressed("ui_accept"):
		moved.emit(1)
	elif not (e.is_action_pressed("ui_up") or e.is_action_pressed("ui_down")):
		return
	accept_event()

func _gui_input(e: InputEvent) -> void:
	if kind == "viewer":
		_viewer_input(e)
		return
	if e is InputEventMouseMotion:
		if focus_mode != FOCUS_NONE and not has_focus() and e.relative != Vector2.ZERO:
			main.by_pointer = true
			grab_focus()
			main.by_pointer = false
		if dragging:
			_drag(e.position.x)
	elif e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_LEFT:
			if control == "slider":
				dragging = e.pressed
				if e.pressed:
					_drag(e.position.x)
			elif kind == "dock" or on_press:
				# Focus moves back to the app before the release arrives.
				if e.pressed:
					if closable and e.position.x > size.x - 48:
						closed.emit()
					else:
						_press(e)
			elif kind == "task" and close_rect().has_point(e.position):
				if not e.pressed:
					closed.emit()
			elif not e.pressed and Rect2(Vector2.ZERO, size).has_point(e.position):
				_press(e)
			accept_event()
		elif e.button_index == MOUSE_BUTTON_RIGHT and e.pressed:
			options.emit()
			accept_event()
	elif e.is_action_pressed("ui_accept"):
		_press(e)
		accept_event()
	elif control == "slider" and (e.is_action_pressed("ui_left", true) or e.is_action_pressed("ui_right", true)):
		set_value(int(value) + (-5 if e.is_action("ui_left") else 5))
		accept_event()

func close_rect() -> Rect2:
	return Rect2(size.x - 68, 8, 60, 60)

func _press(e: InputEvent = null) -> void:
	# Ctrl means "open next to the app I was using".
	main.ctrl = main.ctrl_next or (e is InputEventWithModifiers and e.ctrl_pressed)
	main.ctrl_next = false
	main.sound("ok")
	pressed.emit()

func _bar() -> Rect2:
	return Rect2(size.x - 560, size.y / 2 - 5, 420, 10)

func _drag(x: float) -> void:
	set_value(int(round((x - _bar().position.x) / _bar().size.x * 100)))

func set_value(v: int) -> void:
	v = clampi(v, 0, 100)
	if v != int(value):
		value = v
		adjusted.emit(v)
		queue_redraw()

func box(r: Rect2, c: Color, rad: float, border := 0.0, bc := Color.WHITE) -> void:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(int(rad))
	s.corner_detail = 12
	s.anti_aliasing_size = 1.0
	if border > 0:
		s.set_border_width_all(int(border))
		s.border_color = bc
		s.draw_center = c.a > 0
	draw_style_box(s, r)

func ring(r: Rect2, rad: float) -> void:
	var c: Color = main.col.accent
	c = c.lerp(main.col.accent2, 0.5 + 0.5 * sin(pulse * 4.0))
	box(r.grow(11), Color(0, 0, 0, 0), rad + 11, 6, c)

func fit(t: Texture2D, r: Rect2, c := Color.WHITE) -> void:
	var ts := t.get_size()
	var s := ts * minf(r.size.x / ts.x, r.size.y / ts.y)
	draw_texture_rect(t, Rect2(r.position + (r.size - s) / 2, s), false, c)

func ellipsis(f: Font, s: String, w: float, fs: int) -> String:
	if f.get_string_size(s, 0, -1, fs).x <= w:
		return s
	while s.length() > 1 and f.get_string_size(s + "…", 0, -1, fs).x > w:
		s = s.left(-1)
	return s + "…"

func text(f: Font, s: String, r: Rect2, fs: int, c: Color, al := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	s = ellipsis(f, s, r.size.x, fs)
	var y := r.position.y + (r.size.y - f.get_height(fs)) / 2 + f.get_ascent(fs)
	draw_string(f, Vector2(r.position.x, y), s, al, r.size.x + 2, fs, c)

func _draw() -> void:
	var C: Dictionary = main.col
	var foc := has_focus()
	var full := Rect2(Vector2.ZERO, size)
	match kind:
		"tile":
			if not cover:
				box(full, C.card.lerp(tint, 0.22) if tex else C.card, 28)
				if tex:
					fit(tex, full.grow(-size.x * 0.24))
				elif icon != "":
					fit(Icons.tex(icon), full.grow(-size.x * 0.32), C.sub)
				else:
					text(BOLD, title.left(1), full, 140, C.sub, HORIZONTAL_ALIGNMENT_CENTER)
			elif logo:
				fit(logo, full.grow(-size.x * 0.12))
			if running:
				box(Rect2(size.x / 2 - 32, size.y + 22, 64, 8), C.accent, 4)
			if foc:
				ring(full, 28)
				text(BOLD, title, Rect2(0, -76, 640, 44), 32, C.accent)
		"nav":
			var r := Rect2((size.x - 104) / 2, 0, 104, 104)
			box(r, C.card, 52)
			fit(Icons.tex(icon), r.grow(-27), C.danger if danger else C.text)
			if badge > 0:
				var br := Rect2(r.end.x - 36, 0, 40, 40)
				box(br, C.accent, 20)
				text(BOLD, str(badge), br, 22, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
			if foc:
				ring(r, 52)
			text(BOLD if foc else REG, title, Rect2(-10, 118, size.x + 20, 34), 22, C.accent if foc else C.text, HORIZONTAL_ALIGNMENT_CENTER)
		"cell":
			box(full, C.card, 24)
			var ir := Rect2((size.x - 104) / 2, 30, 104, 104)
			if tex:
				fit(tex, ir)
			else:
				box(ir, C.line, 24)
				text(BOLD, title.left(1), ir, 52, C.sub, HORIZONTAL_ALIGNMENT_CENTER)
			text(REG, title, Rect2(12, 150, size.x - 24, 36), 21, C.text, HORIZONTAL_ALIGNMENT_CENTER)
			if selected:
				draw_circle(Vector2(size.x - 26, 26), 9, C.accent, true, -1, true)
			if foc or hover:
				ring(full, 24)
		"card":                    # stands in for an app while it opens or closes
			var rad := lerpf(28, 16, clampf((size.x - 360) / 1200, 0, 1))
			if not cover:
				box(full, C.card.lerp(tint, 0.22) if tex else C.card, rad)
				var s := clampf(size.y * 0.52, 80, 200)
				var ir := Rect2((size - Vector2(s, s)) / 2, Vector2(s, s))
				if tex:
					fit(tex, ir)
				else:
					text(BOLD, title.left(1), full, 140, C.sub, HORIZONTAL_ALIGNMENT_CENTER)
			elif logo:
				fit(logo, Rect2(size * 0.3, size * 0.4))
			if sub != "" and size.x > 900:
				var tag := Rect2(size.x / 2 - 220, size.y - 120, 440, 64)
				box(tag, C.bg, 32)
				text(BOLD, sub, tag, 26, C.text, HORIZONTAL_ALIGNMENT_CENTER)
		"dock":
			if selected or running:
				box(full, C.card, 18)
			if selected:
				box(Rect2(size.x / 2 - 22, size.y - 5, 44, 5), C.accent, 2.5)
			elif hover and not running:
				box(full, C.line, 18)
			var ir := Rect2(12, 10, 44, 44)
			if tex:
				fit(tex, ir)
			elif icon != "":
				fit(Icons.tex(icon), ir.grow(-3), C.text)
			else:
				box(ir, C.line, 10)
				text(BOLD, sub.left(1), ir, 24, C.sub, HORIZONTAL_ALIGNMENT_CENTER)
			if title != "":
				text(BOLD, title, Rect2(68, 0, size.x - (118 if closable else 80), size.y), 24, C.text)
			if closable:
				var x := Vector2(size.x - 26, size.y / 2)
				draw_line(x + Vector2(-7, -7), x + Vector2(7, 7), C.sub, 3, true)
				draw_line(x + Vector2(7, -7), x + Vector2(-7, 7), C.sub, 3, true)
		"file":
			box(full, C.card, 24)
			var area := Rect2(0, 0, size.x, size.y - (0 if title == "" else 60))
			if not thumb:
				if tex:
					fit(tex, Rect2(area.get_center() - Vector2(60, 56), Vector2(120, 120)))
				else:
					fit(Icons.tex("photo"), Rect2(area.get_center() - Vector2(32, 32), Vector2(64, 64)), C.line)
			if title != "":
				text(BOLD if foc else REG, title, Rect2(16, size.y - 56, size.x - 32, 50), 21, C.text, HORIZONTAL_ALIGNMENT_CENTER)
			if foc:
				ring(full, 24)
		"toast":
			box(full, C.text, 36)
			text(BOLD, title, full.grow_individual(-30, 0, -30, 0), 26, C.bg, HORIZONTAL_ALIGNMENT_CENTER)
		"viewer":
			var cy := size.y / 2
			for x in [70.0, size.x - 70.0]:
				var d := -1.0 if x < 100 else 1.0
				draw_circle(Vector2(x, cy), 38, Color(1, 1, 1, 0.16), true, -1, true)
				draw_polyline(PackedVector2Array([Vector2(x - 6 * d, cy - 14), Vector2(x + 8 * d, cy), Vector2(x - 6 * d, cy + 14)]), Color.WHITE, 5, true)
			var q := Vector2(size.x - 70, 60)
			draw_circle(q, 32, Color(1, 1, 1, 0.16), true, -1, true)
			draw_line(q + Vector2(-10, -10), q + Vector2(10, 10), Color.WHITE, 4, true)
			draw_line(q + Vector2(10, -10), q + Vector2(-10, 10), Color.WHITE, 4, true)
			text(REG, title, Rect2(200, size.y - 78, size.x - 400, 50), 24, Color(1, 1, 1, 0.85), HORIZONTAL_ALIGNMENT_CENTER)
		"task":
			box(full, C.card, 28)
			var ir := Rect2(32, (size.y - 112) / 2, 112, 112)
			if tex:
				fit(tex, ir)
			else:
				box(ir, C.line, 24)
				text(BOLD, title.left(1), ir, 56, C.sub, HORIZONTAL_ALIGNMENT_CENTER)
			text(BOLD, title, Rect2(172, size.y / 2 - 48, size.x - 250, 44), 28, C.text)
			text(REG, sub, Rect2(172, size.y / 2 + 4, size.x - 200, 34), 20, C.sub)
			var x := close_rect().get_center()
			draw_line(x + Vector2(-9, -9), x + Vector2(9, 9), C.sub, 4, true)
			draw_line(x + Vector2(9, -9), x + Vector2(-9, 9), C.sub, 4, true)
			if foc:
				ring(full, 28)
		"cat":
			if selected:
				box(Rect2(0, 16, 6, size.y - 32), C.accent, 3)
			var c: Color = C.accent if selected else C.text
			fit(Icons.tex(icon), Rect2(28, size.y / 2 - 20, 40, 40), c)
			text(BOLD if selected else REG, title, Rect2(92, 0, size.x - 100, size.y), 28, c)
			if foc:
				ring(full.grow(-6), 14)
		"tab":
			if selected:
				box(full, C.accent, size.y / 2)
			if icon != "":
				box(full, C.card, size.y / 2)
				fit(Icons.tex(icon), Rect2(24, size.y / 2 - 15, 30, 30), C.text)
				text(BOLD, title, Rect2(62, 0, size.x - 70, size.y), 24, C.text)
			else:
				text(BOLD, title, full, 24, Color.WHITE if selected else C.sub, HORIZONTAL_ALIGNMENT_CENTER)
		"button":
			box(full, C.card, 20)
			text(BOLD, title, full, 28, C.danger if danger else C.text, HORIZONTAL_ALIGNMENT_CENTER)
			if foc:
				ring(full, 20)
		"row":
			box(full, C.card, 20)
			var tw := size.x - 72
			if control in ["toggle", "radio", "link"]:
				tw -= 130
			elif control == "slider":
				tw = _bar().position.x - 60
			elif control in ["value", "choice"]:
				tw = 330
			if sub != "":
				text(REG, title, Rect2(36, 16, tw, 40), 28, C.text)
				text(REG, sub, Rect2(36, 56, tw, 30), 20, C.sub)
			else:
				text(REG, title, Rect2(36, 0, tw, size.y), 28, C.text)
			match control:
				"toggle":
					var on: bool = value == true
					var s := Rect2(size.x - 124, size.y / 2 - 24, 88, 48)
					box(s, C.accent if on else C.line, 24)
					draw_circle(Vector2(s.end.x - 24 if on else s.position.x + 24, size.y / 2), 18, Color.WHITE, true, -1, true)
				"radio":
					if selected:
						draw_polyline(PackedVector2Array([Vector2(size.x - 80, size.y / 2), Vector2(size.x - 66, size.y / 2 + 14), Vector2(size.x - 40, size.y / 2 - 14)]), C.accent, 6, true)
				"choice":
					text(REG, str(value), Rect2(380, 0, size.x - 460, size.y), 26, C.sub, HORIZONTAL_ALIGNMENT_RIGHT)
					draw_polyline(PackedVector2Array([Vector2(size.x - 54, size.y / 2 - 12), Vector2(size.x - 42, size.y / 2), Vector2(size.x - 54, size.y / 2 + 12)]), C.sub, 4, true)
				"link":
					draw_polyline(PackedVector2Array([Vector2(size.x - 54, size.y / 2 - 12), Vector2(size.x - 42, size.y / 2), Vector2(size.x - 54, size.y / 2 + 12)]), C.sub, 4, true)
				"value":
					text(REG, str(value), Rect2(380, 0, size.x - 416, size.y), 26, C.sub, HORIZONTAL_ALIGNMENT_RIGHT)
				"slider":
					var b := _bar()
					box(b, C.line, 5)
					var x := b.size.x * int(value) / 100.0
					if x >= 8:
						box(Rect2(b.position, Vector2(x, 10)), C.accent, 5)
					draw_circle(Vector2(b.position.x + x, size.y / 2), 18, C.accent, true, -1, true)
					text(BOLD, "%d%%" % int(value), Rect2(size.x - 120, 0, 90, size.y), 26, C.text, HORIZONTAL_ALIGNMENT_RIGHT)
			if foc:
				ring(full, 20)
