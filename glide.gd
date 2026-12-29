class_name Glide
extends ScrollContainer
# A vertical list that glides to where it is sent, by the wheel, a touchpad or the focus.
# Every new push only moves the goal, so quick turns of the wheel become one long movement.

const NOTCH := 130.0        # pixels per wheel notch
const PULL := 14.0          # how eagerly it follows the goal

var goal := 0.0
var at := 0.0               # exact position; scroll_vertical is whole pixels
var shown := 0
var wheeling := false       # moved by the wheel: the pointer must not pull it back
var shutter := Callable()   # seconds of movement to smear over; see main.gd
var veil: ColorRect         # motion blur on top of the list

func _ready() -> void:
	horizontal_scroll_mode = SCROLL_MODE_DISABLED
	veil = ColorRect.new()
	veil.mouse_filter = MOUSE_FILTER_IGNORE
	veil.visible = false
	veil.z_index = 2            # the focused item is at 1
	veil.material = ShaderMaterial.new()
	veil.material.shader = preload("res://glide.gdshader")
	get_parent().add_child.call_deferred(veil)

func smear(speed: float) -> void:
	var long := minf(absf(speed) * (shutter.call() if shutter.is_valid() else 0.0), size.y / 5)
	veil.visible = long >= 1.0
	if not veil.visible:
		return
	var bar := get_v_scroll_bar()
	veil.position = position
	veil.size = size - Vector2(bar.size.x if bar.visible else 0.0, 0)
	var tall := get_viewport_rect().size.y
	veil.material.set_shader_parameter("amount", long / tall)
	veil.material.set_shader_parameter("span", size.y / tall)

func send(to: float) -> void:
	_sync()
	var bar := get_v_scroll_bar()
	goal = clampf(to, 0.0, maxf(0.0, bar.max_value - bar.page))
	wheeling = false

func _sync() -> void:
	# Something else moved it: the scroll bar, or a jump to the top.
	if scroll_vertical != shown:
		shown = scroll_vertical
		at = shown
		goal = at
		wheeling = false

func _gui_input(e: InputEvent) -> void:
	var by := 0.0
	if e is InputEventMouseButton and e.pressed and not (e.ctrl_pressed or e.shift_pressed or e.alt_pressed):
		if e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			by = NOTCH
		elif e.button_index == MOUSE_BUTTON_WHEEL_UP:
			by = -NOTCH
		by *= e.factor if e.factor > 0 else 1.0
	elif e is InputEventPanGesture:
		by = e.delta.y * size.y / 8
	if by == 0.0:
		return
	send(goal + by if scroll_vertical == shown else scroll_vertical + by)
	wheeling = true
	accept_event()

func _process(dt: float) -> void:
	_sync()
	if at == goal:
		wheeling = false
		if veil.visible:
			veil.visible = false
		return
	var was := at
	at = lerpf(goal, at, exp(-PULL * minf(dt, 0.034)))
	if absf(goal - at) < 0.5:
		at = goal
	scroll_vertical = roundi(at)
	shown = scroll_vertical
	if shown != roundi(at):     # the list got shorter meanwhile
		at = shown
		goal = at
	smear((at - was) / clampf(dt, 0.0001, 0.034))
