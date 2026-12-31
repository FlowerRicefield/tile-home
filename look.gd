class_name Look
# Every colour comes from look/look.json: theme (surfaces and text) and accent, which brings the colour of warnings.
# backend/look.py paints the panels inside KWin from the same file.
static var table := {}

static func load_table() -> Dictionary:
	if table.is_empty():
		table = load("res://look/look.json").data
	return table

static func colors(cfg: Dictionary) -> Dictionary:
	var t := load_table()
	var side := "dark" if cfg.dark else "light"
	var theme: Dictionary = t.themes.get(cfg.theme, t.themes.standard)
	var res := {soft = theme.soft, dark = cfg.dark}
	for k in theme[side]:
		res[k] = Color(theme[side][k])
	var a: Array = t.accents.get(cfg.accent, t.accents.blue)[side]
	res.accent = Color(a[0])
	res.on = Color(a[1])             # what is written on the accent
	# The selection frame breathes between the accent and this one.
	res.accent2 = (Color("#3ee0d6") if cfg.dark else Color("#35c2e8")) if cfg.accent == "blue" else res.accent.lerp(res.text if cfg.dark else Color.WHITE, 0.35)
	res.danger = Color(t.accents.get(cfg.accent, t.accents.blue).warn[int(cfg.dark)])
	return res

# --- soft surfaces: light from the upper left, shade to the lower right

static func flat(c: Color, rad: float) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(int(rad))
	s.corner_detail = 12
	return s

static func raised(on: CanvasItem, col: Dictionary, r: Rect2, rad: float, depth := 1.0) -> void:
	for k in [["low", 1.0, 0.75], ["high", -1.0, 0.95 if not col.dark else 0.7]]:
		var s := flat(col.card, rad)
		s.shadow_color = Color(col[k[0]], k[2])
		s.shadow_size = int(11 * depth)
		s.shadow_offset = Vector2(5, 5) * k[1] * depth
		on.draw_style_box(s, r)

static func sunken(col: Dictionary, c: Color, rad: float) -> Array:
	# Drawn one over the other: shade along the upper left edge, light along the lower right.
	var a := flat(c, rad)
	a.border_blend = true
	a.border_color = c.lerp(col.low, 0.75)
	a.border_width_left = 7
	a.border_width_top = 7
	var b := flat(Color(c, 0), rad)
	b.border_blend = true
	b.border_color = Color(col.high, 0.8)
	b.border_width_right = 5
	b.border_width_bottom = 5
	return [a, b]
