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
var swatch := []               # row: [table, id, sort] of a colour in look.json
var danger := false
var running := false
var open_now := false         # tile: the first one, with a band that says it is open
var band := 1.0:
	set(v):
		band = v
		queue_redraw()
var lit := false               # dock: something is switched on
var badge := 0
var hover := false
var on_press := false        # act on press; used where focus jumps back to an app
var closable := false
signal closed
signal moved(dir: int)       # viewer: -1 previous, 1 next, 0 close
var data := {}
var pulse := 0.0
var halo: ColorRect            # the frame, while this item has the focus
var halo_at := Vector4.ZERO    # where it is now: centre and half size, in our coordinates
var halo_r := 0.0
var halo_from := Vector4.ZERO  # where this slide began
var halo_grown := 1.0          # 0: a small ball in flight, 1: the full frame, a bit more while it pops
var halo_push := 0.0           # how fast that changes
var halo_big := Vector3.ZERO   # half size and radius it grows to
var halo_pop := false          # chosen with the mouse
var halo_still := false        # appears in place instead of sliding in
var thumb: Texture2D
var over: Control               # file: the check mark and tags, above the picture
var dragging := false

func _init(m, k: String, t := "", ic := "") -> void:
	main = m
	kind = k
	title = t
	icon = ic
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if kind == "file":
		over = Control.new()
		over.mouse_filter = Control.MOUSE_FILTER_IGNORE
		over.set_anchors_preset(Control.PRESET_FULL_RECT)
		over.draw.connect(draw_over)
		add_child(over)

func draw_over() -> void:
	var C: Dictionary = main.col
	if selected:
		var s := StyleBoxFlat.new()
		s.bg_color = Color(C.accent, 0.28)
		s.border_color = C.accent
		s.set_border_width_all(5)
		s.set_corner_radius_all(24)
		over.draw_style_box(s, Rect2(Vector2.ZERO, size))
		var c := Vector2(size.x - 32, 32)
		over.draw_circle(c, 19, C.accent, true, -1, true)
		over.draw_polyline(PackedVector2Array([c + Vector2(-8, 0), c + Vector2(-2, 7), c + Vector2(9, -7)]), C.on, 4, true)
	# Project first, then tags, as far as they fit. At the bottom of the picture: the top of a page is its title.
	var x := 12.0
	var y := size.y - (40.0 if title == "" else 94.0)
	var projects: Array = data.get("projects", [])
	var tags: int = projects.size() + data.get("tags", []).size()
	var list: Array = projects + data.get("tags", []) + data.get("more", [])
	for i in list.size():
		# Tags carry a # and the rest a name, so that the sorts differ by more than their colour.
		var t := ellipsis(BOLD, ("#" if i >= projects.size() and i < tags else "") + str(list[i]), 130, 17)
		var w := BOLD.get_string_size(t, 0, -1, 17).x + 20
		if x + w > size.x - 12:
			break
		var s := StyleBoxFlat.new()
		s.bg_color = C.accent if i < projects.size() else Color(0.12, 0.12, 0.14, 0.86)
		s.set_corner_radius_all(14)
		over.draw_style_box(s, Rect2(x, y, w, 28))
		over.draw_string(BOLD, Vector2(x + 10, y + 20), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, C.on if i < projects.size() else Color.WHITE)
		x += w + 6

func _ready() -> void:
	focus_entered.connect(func():
		z_index = 1
		pulse = 0.0
		show_halo(main.quiet)
		main.on_focus(self)
		queue_redraw())
	if kind == "dock" or on_press:
		mouse_entered.connect(func(): hover = true; queue_redraw())
		mouse_exited.connect(func(): hover = false; queue_redraw())
	focus_exited.connect(func():
		z_index = 0
		if halo:
			halo.queue_free()
			halo = null
		queue_redraw())

func _process(dt: float) -> void:
	if has_focus() and main.active:
		pulse += dt
		move_halo(dt)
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
	var shade := Control.new()        # a soft theme's shadow, below the picture
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.show_behind_parent = true
	shade.draw.connect(func(): if main.col.soft: Look.raised(shade, main.col, Rect2(Vector2.ZERO, size), 28))
	add_child(shade)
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
	if over:
		move_child(over, -1)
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
	elif e.is_action_pressed("ui_accept") and main.lib[main.page].peeking:
		pressed.emit()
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
			elif not e.pressed and not main.banding and Rect2(Vector2.ZERO, size).has_point(e.position):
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
	main.shift = e is InputEventWithModifiers and e.shift_pressed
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

func plate(r: Rect2, c: Color, rad: float, depth := 1.0) -> void:
	# Something to press. In a soft theme it stands out of the background.
	if main.col.soft:
		Look.raised(self, main.col, r, rad, depth)
	box(r, c, rad)

func groove(r: Rect2, c: Color, rad: float) -> void:
	# Something to slide in: a switch that is off, the rail of a slider.
	if not main.col.soft:
		box(r, c, rad)
		return
	for s in Look.sunken(main.col, main.col.bg.lerp(c, 0.45), rad):
		draw_style_box(s, r)

# --- the frame around the selected item slides over from the previous one

func halo_shape() -> Array:
	var full := Rect2(Vector2.ZERO, size)
	match kind:
		"tile", "task": return [full, 28.0]
		"cell", "file": return [full, 24.0]
		"button", "row": return [full, 20.0]
		"cat": return [full.grow(-6), 14.0]
		"tab": return [full.grow(-5), size.y / 2 - 5]
		"nav": return [Rect2((size.x - 104) / 2, 0, 104, 104), 52.0]
	return []

func halo_goal() -> Vector4:
	var r: Rect2 = halo_shape()[0].grow(11)
	var c := r.get_center()
	return Vector4(c.x, c.y, r.size.x / 2, r.size.y / 2)

func show_halo(still: bool) -> void:
	if halo_shape().is_empty():
		return
	halo = ColorRect.new()
	halo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	halo.material = ShaderMaterial.new()
	halo.material.shader = preload("res://halo.gdshader")
	add_child(halo)
	# Start from where the frame was last seen, if that was just now.
	var last: Dictionary = main.halo_last
	halo_still = still or not main.active or last.is_empty() or last.page != main.page or last.overlay != main.overlay or Time.get_ticks_msec() - last.time > 250
	halo_at = halo_goal()
	halo_r = halo_shape()[1] + 11
	if not halo_still:
		var p: Vector2 = Vector2(last.at.x, last.at.y) - global_position
		halo_at = Vector4(p.x, p.y, last.at.z, last.at.w)
		halo_r = last.r
	var g := halo_goal()
	halo_big = Vector3(g.z, g.w, halo_shape()[1] + 11)
	if not halo_still:
		halo_grown = minf(last.grown, 1.0)
		halo_big = last.big
	halo_from = halo_at
	halo_pop = main.by_pointer and not halo_still
	if halo_pop:
		# The mouse is faster than any flight: the frame just pops open where it points.
		halo_grown = 0.9
		halo_push = 0.0
		pop_at(halo_goal(), halo_shape()[1] + 11)
	draw_halo(halo_at, halo_r)

func move_halo(dt: float) -> void:
	if not halo:
		return
	var goal := halo_goal()
	var rad: float = halo_shape()[1] + 11
	if halo_still:
		halo_at = goal          # the page may still be finding its layout
		halo_r = rad
		halo_still = pulse < 0.1
		draw_halo(halo_at, halo_r)
	else:
		dt = clampf(dt, 0.0001, 0.034)
		var was := halo_at
		var was_r := halo_r
		if halo_pop:
			pop_halo(dt)
			pop_at(goal, rad)
			was = halo_at
			was_r = halo_r
		else:
			roll_ball(goal, rad, dt)
		# Motion blur: the way it went while the "shutter" was open.
		# Never from before the start, and short enough that the frame stays easy to follow.
		var step := was.distance_to(halo_at)
		var open: float = 0.0
		if step > 0.01:
			open = minf(main.stage.shutter() / dt, minf(halo_from.distance_to(halo_at), 90.0) / step)
		draw_halo(halo_at + (was - halo_at) * open, halo_r + (was_r - halo_r) * open)
	main.halo_last = {at = halo_at + Vector4(global_position.x, global_position.y, 0, 0), r = halo_r, grown = halo_grown, big = halo_big, page = main.page, overlay = main.overlay, time = Time.get_ticks_msec()}

func roll_ball(goal: Vector4, rad: float, dt: float) -> void:
	# One thing after the other: shrink on the spot, cross over at a steady speed, pop open there.
	var left := Vector2(goal.x - halo_at.x, goal.y - halo_at.y)
	if left.length() > 1.0 and halo_grown > 0.0:
		halo_grown = maxf(0.0, halo_grown - dt / main.ROLL_SHRINK)
		halo_push = 0.0
	elif left.length() > 1.0:
		halo_big = Vector3(goal.z, goal.w, rad)     # unseen as a ball, so it can change here
		var way := Vector2(goal.x - halo_from.x, goal.y - halo_from.y).length()
		left = left.move_toward(Vector2.ZERO, maxf(way / main.ROLL_TIME, 3000.0) * dt)
	else:
		left = Vector2.ZERO
		halo_big = halo_big.lerp(Vector3(goal.z, goal.w, rad), 1.0 - exp(-30.0 * dt))
		pop_halo(dt)
	place_ball(Vector2(goal.x, goal.y) - left)

func pop_at(goal: Vector4, rad: float) -> void:
	# At 0.9 the frame hugs the item, at 1 it has its place; it overshoots a little in between.
	var off := (halo_grown - 1.0) * 110.0
	halo_big = Vector3(goal.z, goal.w, rad)
	halo_at = Vector4(goal.x, goal.y, goal.z + off, goal.w + off)
	halo_r = rad + off

func pop_halo(dt: float) -> void:
	# A spring that overshoots once. Small steps keep it the same at any frame rate.
	for _i in 4:
		halo_push += ((1.0 - halo_grown) * 1500.0 - halo_push * 42.0) * dt / 4
		halo_grown += halo_push * dt / 4
	if absf(1.0 - halo_grown) < 0.002 and absf(halo_push) < 0.1:
		halo_grown = 1.0
		halo_push = 0.0

func place_ball(c: Vector2) -> void:
	# Popping past the full size by a few pixels, not by a share of a wide row.
	var g := minf(halo_grown, 1.0)
	var over := maxf(halo_grown - 1.0, 0.0) * 90.0
	halo_at = Vector4(c.x, c.y, lerpf(main.BALL, halo_big.x, g) + over, lerpf(main.BALL, halo_big.y, g) + over)
	halo_r = lerpf(main.BALL, halo_big.z, g) + over

func draw_halo(from: Vector4, from_r: float) -> void:
	# Looking back from a frame that is popping open can end up below nothing.
	from.z = maxf(from.z, 1.0)
	from.w = maxf(from.w, 1.0)
	from_r = clampf(from_r, 0.0, minf(from.z, from.w))
	var a := Rect2(from.x - from.z, from.y - from.w, from.z * 2, from.w * 2)
	var b := Rect2(halo_at.x - halo_at.z, halo_at.y - halo_at.w, halo_at.z * 2, halo_at.w * 2)
	var r := a.merge(b).grow(7)
	halo.position = r.position
	halo.size = r.size
	var m: ShaderMaterial = halo.material
	m.set_shader_parameter("rim", 4.0 * clampf((1.0 - halo_grown) * 1.6, 0, 1))
	m.set_shader_parameter("rim_tint", main.col.card)
	m.set_shader_parameter("origin", r.position)
	m.set_shader_parameter("extent", r.size)
	m.set_shader_parameter("a_box", from)
	m.set_shader_parameter("b_box", halo_at)
	m.set_shader_parameter("radius", Vector2(from_r, halo_r))
	m.set_shader_parameter("width", lerpf(minf(halo_at.z, halo_at.w) + 1.0, 6.0, clampf(halo_grown * 2.2, 0, 1)))    # the ball is solid
	m.set_shader_parameter("tint", main.col.accent.lerp(main.col.accent2, 0.5 + 0.5 * sin(pulse * 4.0)))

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
				plate(full, C.card.lerp(tint, 0.22) if tex else C.card, 28)
				if tex:
					fit(tex, full.grow(-size.x * 0.24))
				elif icon != "":
					fit(Icons.tex(icon), full.grow(-size.x * 0.32), C.sub)
				else:
					text(BOLD, title.left(1), full, 140, C.sub, HORIZONTAL_ALIGNMENT_CENTER)
			elif logo:
				fit(logo, full.grow(-size.x * 0.12))
			if open_now:
				if band > 0:
					var s := StyleBoxFlat.new()
					s.bg_color = Color(C.accent, band)
					s.corner_radius_bottom_left = 28
					s.corner_radius_bottom_right = 28
					s.corner_detail = 12
					var r := Rect2(0, size.y - 66, size.x, 66)
					draw_style_box(s, r)
					text(BOLD, L.t("開いています"), r, 26, Color(C.on, band), HORIZONTAL_ALIGNMENT_CENTER)
			elif running:
				box(Rect2(size.x / 2 - 32, size.y + 22, 64, 8), C.accent, 4)
			if foc:
				text(BOLD, title, Rect2(0, -76, 640, 44), 32, C.accent)
		"nav":
			var r := Rect2((size.x - 104) / 2, 0, 104, 104)
			plate(r, C.card, 52)
			fit(Icons.tex(icon), r.grow(-27), C.danger if danger else C.text)
			if badge > 0:
				var br := Rect2(r.end.x - 36, 0, 40, 40)
				box(br, C.accent, 20)
				text(BOLD, str(badge), br, 22, C.on, HORIZONTAL_ALIGNMENT_CENTER)
			text(BOLD if foc else REG, title, Rect2(-10, 118, size.x + 20, 34), 22, C.accent if foc else C.text, HORIZONTAL_ALIGNMENT_CENTER)
		"cell":
			plate(full, C.card, 24)
			var ir := Rect2((size.x - 104) / 2, 30, 104, 104)
			if tex:
				fit(tex, ir)
			else:
				box(ir, C.line, 24)
				text(BOLD, title.left(1), ir, 52, C.sub, HORIZONTAL_ALIGNMENT_CENTER)
			text(REG, title, Rect2(12, 150, size.x - 24, 36), 21, C.text, HORIZONTAL_ALIGNMENT_CENTER)
			if selected:
				draw_circle(Vector2(size.x - 26, 26), 9, C.accent, true, -1, true)
			if hover and not foc:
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
			if lit:
				box(full, C.accent, 18)
			elif selected or running:
				plate(full, C.card, 18, 0.6)
			if selected:
				box(Rect2(size.x / 2 - 22, size.y - 5, 44, 5), C.accent, 2.5)
			elif hover and not running and not lit:
				box(full, C.line, 18)
			var ir := Rect2(12, 10, 44, 44)
			if tex:
				fit(tex, ir)
			elif icon != "":
				fit(Icons.tex(icon), ir.grow(-3), C.on if lit else C.text)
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
			plate(full, C.card, 24)
			var area := Rect2(0, 0, size.x, size.y - (0 if title == "" else 60))
			if not thumb:
				if data.get("what", "") in ["text", "other"]:
					draw_multiline_string(REG, Vector2(22, 44), data.text if data.what == "text" else L.t("このアプリだけで使えるデータ"), HORIZONTAL_ALIGNMENT_LEFT, size.x - 44, 22, 5, C.text)
				elif tex:
					fit(tex, Rect2(area.get_center() - Vector2(60, 56), Vector2(120, 120)))
				else:
					fit(Icons.tex("photo"), Rect2(area.get_center() - Vector2(32, 32), Vector2(64, 64)), C.line)
			if title != "":
				text(BOLD if foc else REG, title, Rect2(16, size.y - 56, size.x - 32, 50), 21, C.text, HORIZONTAL_ALIGNMENT_CENTER)
		"toast":
			box(full, C.text, 36)
			var left := 34.0
			if control != "busy":
				# A mark for each sort of message, told apart by its shape.
				var c := Vector2(50, size.y / 2)
				draw_circle(c, 18, C.bg, true, -1, true)
				match control:
					"done": draw_polyline(PackedVector2Array([c + Vector2(-8, 0), c + Vector2(-2, 7), c + Vector2(9, -6)]), C.text, 4, true)
					"error":
						draw_line(c + Vector2(-7, -7), c + Vector2(7, 7), C.text, 4, true)
						draw_line(c + Vector2(7, -7), c + Vector2(-7, 7), C.text, 4, true)
					"note":
						draw_line(c + Vector2(0, -9), c + Vector2(0, 3), C.text, 4, true)
						draw_circle(c + Vector2(0, 9), 2.4, C.text, true, -1, true)
				left = 84.0
			var more := float(value) if sub != "" else 0.0
			text(BOLD, title, full.grow_individual(-left, 0, -30 - more, 0), 26, C.bg, HORIZONTAL_ALIGNMENT_LEFT)
			if sub != "":
				var r := Rect2(size.x - more - 8, 10, more - 6, size.y - 20)
				box(r, C.bg, 26)
				text(BOLD, sub, r, 24, C.text, HORIZONTAL_ALIGNMENT_CENTER)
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
			plate(full, C.card, 28)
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
		"cat":
			if selected:
				box(Rect2(0, 16, 6, size.y - 32), C.accent, 3)
			var c: Color = C.accent if selected else C.text
			fit(Icons.tex(icon), Rect2(28, size.y / 2 - 20, 40, 40), c)
			text(BOLD if selected else REG, title, Rect2(92, 0, size.x - 100, size.y), 28, c)
		"tab":
			if selected:
				box(full, C.accent, size.y / 2)
			if icon != "":
				plate(full, C.accent if selected else C.card, size.y / 2, 0.7)
				fit(Icons.tex(icon), Rect2(24, size.y / 2 - 15, 30, 30), C.on if selected else C.text)
				text(BOLD, title, Rect2(62, 0, size.x - 70, size.y), 24, C.on if selected else C.text)
			else:
				text(BOLD, title, full, 24, C.on if selected else C.sub, HORIZONTAL_ALIGNMENT_CENTER)
		"button":
			plate(full, C.card, 20)
			text(BOLD, title, full, 28, C.danger if danger else C.text, HORIZONTAL_ALIGNMENT_CENTER)
		"row":
			plate(full, C.card, 20)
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
					if on: box(s, C.accent, 24)
					else: groove(s, C.line, 24)
					draw_circle(Vector2(s.end.x - 24 if on else s.position.x + 24, size.y / 2), 18, Color.WHITE, true, -1, true)
				"radio":
					if swatch.size():
						var e = swatch[0][swatch[1]]["dark" if C.dark else "light"]
						var at := Vector2(size.x - 130, size.y / 2)
						draw_circle(at, 21, C.line, true, -1, true)
						draw_circle(at, 18, Color(e[0] if e is Array else e), true, -1, true)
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
					groove(b.grow(3) if C.soft else b, C.line, 8 if C.soft else 5)
					var x := b.size.x * int(value) / 100.0
					if x >= 8:
						box(Rect2(b.position, Vector2(x, 10)), C.accent, 5)
					draw_circle(Vector2(b.position.x + x, size.y / 2), 18, C.accent, true, -1, true)
					text(BOLD, "%d%%" % int(value), Rect2(size.x - 120, 0, 90, size.y), 26, C.text, HORIZONTAL_ALIGNMENT_RIGHT)
