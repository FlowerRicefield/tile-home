extends Control
# Tile Home: a console-style home screen for the Linux desktop.

const BALL := 15.0          # radius of the frame as a ball in flight
const ROLL_SHRINK := 0.03   # seconds to become a ball, in the step by step style
const ROLL_TIME := 0.06     # seconds to cross over
const FLY := 0.32            # seconds a tile takes to become an app, and back
const TABS := [["すべて", []], ["ゲーム", ["Game"]], ["インターネット", ["Network"]], ["音楽・映像・画像", ["AudioVideo", "Audio", "Video", "Graphics"]], ["仕事・文書", ["Office", "Education", "TextEditor"]], ["開発", ["Development"]], ["ツール・設定", ["Utility", "System", "Settings"]]]
const DEFAULT_PINS := ["com.valvesoftware.Steam.desktop", "steam.desktop", "com.discordapp.Discord.desktop", "discord.desktop", "org.kde.dolphin.desktop", "org.kde.konsole.desktop", "org.kde.kate.desktop", "org.kde.kcalc.desktop", "org.gnome.Calculator.desktop"]
const CATS := [["画面", "display"], ["音", "sound"], ["ネットワーク", "net"], ["Bluetooth", "bluetooth"], ["見た目", "look"], ["コントローラー", "gamepad"], ["キーボード", "keyboard"], ["Tile Home", "home"], ["本体の情報", "info"]]
const KEYS := [["Super", "ホーム（ホームではさっきのアプリにもどる）"], ["Super を2回", "すべてのアプリ"], ["Super + F", "アプリ・ファイル・ウェブをさがす、Hermesに聞く"], ["Super + Tab", "開いているアプリ"], ["Super + 1〜9", "その番目のタイルを開く"], 
	["Super + E", "ファイル"], ["Super + P", "ギャラリー"], ["Super + V", "クリップボード（選ぶとその場に貼り付け）"], ["Alt + 1〜3", "入力中に出た候補を貼り付け"], ["Super + I", "設定"], ["Super + S", "クイック設定"], 
	["Super + Space", "拡大 / 元に戻す"], ["Super + W", "2つ並べる / 1つに戻す"], ["Super + ← →", "その側に並べる"], ["Super + Shift + ← →", "2つの幅を変える"], ["Super + ↑", "最大化 / 元に戻す"], ["Super + ↓", "小さくする / ホーム"],
	["Alt + W", "ホームにもどる"], ["Alt + Q", "使っているアプリを閉じる"], ["Alt + Tab", "アプリの切り替え（そのままQで閉じる）"], ["Super + L", "画面ロック"], ["Super + Shift + S", "スクリーンショット"]]
const TILE := 360.0
const MARGIN := 120.0

var col := {}                 # Look.colors
var active := true
var cfg := {dark = false, sounds = true, swap = false, rumble = 60, superkey = true, blur = 40, theme = "standard", accent = "blue", lang = "", phone = "", phones = 0, pins = []}
var cfg_path := ""
var first_run := false
var polling := false
var unanswered := 0           # pings that shell.py has not answered
var health_cb := Callable()
var health_n := 0
var backend := ""
var apps := []
var by_id := {}
var user := ""
var stat := {}
var page := "home"
var pages := {}
var overlay: Control
var overlay_back: Control
var row: Control
var tiles: Array[Item] = []
var navs: Array[Item] = []
var last_tile: Item
var last_nav: Item
var last_focus := {}
var top: Control
var hints: Control
var tab := 0
var tab_items: Array[Item] = []
var grid: GridContainer
var grid_scroll: Glide
var cats: Array[Item] = []
var cat := 0
var rows: VBoxContainer
var rows_scroll: Glide
var icon_queue := []
var tex_cache := {}
# The "stage" is where an app window sits inside Tile Home.
# GAP and BAR must match backend/shell.js.
const GAP := 12.0
const BAR := 84.0
var card: Item
var ctrl := false            # Ctrl was held for the current press
var ctrl_next := false
var recent := []             # window ids, last used first
var bigs := {}               # windows covering the whole screen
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
var pipe: FileAccess
var opened := ""              # "files" or "photos" once visited: listed in Alt+Tab until left with "back"
var last_page := ""           # the same, while it was used after any app
var all_at := -10000          # Super pressed twice, ms
var clicked_at := -10000      # last mouse press on Tile Home itself, ms
var shift := false             # the last press was with Shift
var banding := false           # files are being chosen with a rectangle
var browser := ""              # desktop file of the default browser
var pipe_thread: Thread
var shell_pid := 0
var shell_falls: Array = []    # when shell.py ended by itself
var closing := false
var pad_dir := Vector2i.ZERO
var pad_t := 0.0
var players := {}
var pending := {}
var quiet := true
var pad_side := ""          # "<" or ">": the hand that should feel the current move
var idle_n := 0
var wheel_part := 0.0        # part of a wheel notch not used yet
var wheeled := -1000         # when the wheel last turned on the home page
var halo_last := {}         # where the selection frame was last seen (item.gd)
var by_pointer := false      # the focus is moving because the mouse passed over something
var row_blur: ColorRect      # covers the tiles while they scroll
var row_blur_tween: Tween
var dividing := false
var tasks_tab := 0           # 0: apps with a window, 1: apps without one
var task_tabs: Array[Item] = []
var behind := []             # apps running without a window
var stage_full := false
var pad_push := false       # the move comes from a button (d-pad, LB/RB), not the stick
var cursor_on := false       # the pad is driving the mouse pointer (backend/pad.py)
var task_focus := ""         # window to select when the open-apps page appears
var task_back := ""          # app to return to when Select is pressed again
var sandbox := ""
var lib := {}                # page name -> Library
var thumb_queue := []        # [item, path] waiting for a thumbnail
var thumb_jobs := 0
var model: Model              # draws the thumbnails of 3D files
var came_from := ""          # page to return to when a file's app is closed
var toast_box: Control
var quick_hit := Rect2()
var find_hit := Rect2()
var hint_hits := []
var subs := []                # open detail pages: [title, builder]
var windows := []             # open windows, each with its matching app
var tasks: GridContainer
var tasks_scroll: Glide
var tasks_empty: Label
var active_at := 0
var gen := 0                  # bumps when the rows are rebuilt; stale replies are dropped
var threads: Array[Thread] = []

func _ready() -> void:
	DisplayServer.window_set_title("Tile Home")
	backend = OS.get_environment("TILE_HOME_BACKEND")
	if backend == "":
		backend = ProjectSettings.globalize_path("res://backend/th.py")
	# Test sandbox: own config, and a pad in someone's hands must not drive it.
	sandbox = OS.get_environment("TILE_HOME_FILES")
	var base := (sandbox if sandbox != "" else OS.get_environment("HOME")) + "/.config/tile-home"
	DirAccess.make_dir_recursive_absolute(base)
	cfg_path = base + "/config.json"
	first_run = not FileAccess.file_exists(cfg_path) and not FileAccess.file_exists(cfg_path + ".bak")
	if not first_run:
		load_cfg()
	L.use(cfg.lang)
	OS.set_environment("TILE_HOME_LANG", L.now)     # for the helpers
	col = Look.colors(cfg)
	# Directions from pads are generated in _process (with key repeat), so the
	# built-in joypad bindings are removed to avoid double moves.
	for a in ["ui_left", "ui_right", "ui_up", "ui_down", "ui_accept", "ui_cancel", "ui_focus_next", "ui_focus_prev"]:
		for e in InputMap.action_get_events(a):
			if e is InputEventJoypadButton or e is InputEventJoypadMotion:
				InputMap.action_erase_event(a, e)
	make_sounds()
	Input.joy_connection_changed.connect(func(_j, _c): hints.queue_redraw())
	top = Control.new()
	hints = Control.new()
	for c in [top, hints]:
		c.mouse_filter = MOUSE_FILTER_IGNORE
		c.set_anchors_preset(PRESET_FULL_RECT)
		c.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		add_child(c)
	top.draw.connect(draw_top)
	hints.draw.connect(draw_hints)
	for p in ["home", "apps", "tasks", "settings", "files", "photos", "clips", "stage"]:
		var c := Control.new()
		c.set_anchors_preset(PRESET_FULL_RECT)
		c.mouse_filter = MOUSE_FILTER_IGNORE
		c.visible = p == "home"
		pages[p] = c
		add_child(c)
	resized.connect(layout)
	api(["apps"], func(d):
		apps = d.get("steam", []) + d.get("apps", [])
		user = d.get("user", "")
		browser = d.get("browser", "")
		for a in apps:
			by_id[a.id] = a
		for w in windows:                # after a crash apps are open already, and may be listed first
			w.app = app_for(w.raw.cls)
		if cfg.pins.is_empty():
			reset_pins()
		build_home()
		build_apps()
		build_tasks()
		for k in ["files", "photos"]:
			lib[k] = Library.new(self, k == "photos", pages[k])
			add_child(lib[k])
		lib.clips = Clips.new(self, pages.clips)
		add_child(lib.clips)
		build_stage()
		start_shell()
		build_settings()
		tiles[0].grab_focus()
		top.queue_redraw()
		var shot := OS.get_environment("TILE_HOME_SHOT")
		if shot != "":
			selftest(shot)
		var run := OS.get_environment("TILE_HOME_RUN")
		if by_id.has(run):
			launch(by_id[run])
		elif first_run and shot == "":
			welcome())
	poll()
	var t := Timer.new()
	t.wait_time = 5
	t.timeout.connect(func():
		poll()
		watch_shell()
		if page == "stage" and dock:
			dock.queue_redraw())
	add_child(t)
	t.start()

func _exit_tree() -> void:
	closing = true
	if pipe_thread:
		cmd("quit")
		pipe_thread.wait_to_finish()
	# Static textures must go before the rendering server does.
	for t in threads:
		t.wait_to_finish()
	Icons.cache.clear()
	tex_cache.clear()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), col.bg)

# ------------------------------------------------------------ backend

func api(args: Array, cb := Callable()) -> void:
	# OS.execute hands its arguments to a shell inside double quotes without escaping them, so
	# a file name with " or $( ) in it would break the call or even run as a command.
	var a := PackedStringArray([backend])
	for x in args:
		a.append(str(x).replace("\\", "\\\\").replace("\"", "\\\"").replace("$", "\\$").replace("`", "\\`"))
	var t := Thread.new()
	threads.append(t)
	t.start(func():
		var o := []
		OS.execute("/usr/bin/python3", a, o)
		var d = JSON.parse_string(o[0]) if o.size() else null
		api_done.call_deferred(t, cb, d if d is Dictionary else {}))

func api_done(t: Thread, cb: Callable, d: Dictionary) -> void:
	t.wait_to_finish()
	threads.erase(t)
	if cb.is_valid():
		cb.call(d)

func poll() -> void:
	if active and not polling:       # one that takes long must not pile up
		polling = true
		api(["status"], func(d):
			polling = false
			if not d.is_empty():
				stat = d
				set_windows(d.get("windows", []))
			top.queue_redraw())

func read_cfg(p: String) -> Dictionary:
	var j := JSON.new()
	if not FileAccess.file_exists(p) or j.parse(FileAccess.get_file_as_string(p)) != OK or not j.data is Dictionary:
		return {}
	return j.data

func load_cfg() -> void:
	# A damaged file must neither stop us nor be written over with the defaults: it is set aside, and the
	# copy made at the last good start is used.
	var d := read_cfg(cfg_path)
	var good := not d.is_empty()
	if not good:
		if FileAccess.file_exists(cfg_path):
			DirAccess.copy_absolute(cfg_path, cfg_path + ".broken")
		d = read_cfg(cfg_path + ".bak")
	for k in d:
		var number: bool = d[k] is float and (cfg.get(k) is int or cfg.get(k) is float)
		if not cfg.has(k) or typeof(d[k]) == typeof(cfg[k]) or number:
			cfg[k] = d[k]
	cfg.pins = cfg.pins.filter(func(i): return i is String)
	if good:
		DirAccess.copy_absolute(cfg_path, cfg_path + ".bak.new")
		DirAccess.rename_absolute(cfg_path + ".bak.new", cfg_path + ".bak")
	elif d.size():
		save()

func save() -> void:
	# Written beside the old one, which then is replaced in one go: there is a whole file at any time.
	var f := FileAccess.open(cfg_path + ".new", FileAccess.WRITE)
	var ok := f != null and f.store_string(JSON.stringify(cfg, "  "))
	if f:
		f.flush()
		ok = ok and f.get_error() == OK
		f.close()
	if not ok or DirAccess.rename_absolute(cfg_path + ".new", cfg_path) != OK:
		toast(L.t("設定を保存できませんでした。空き容量を確かめてください"), "error")

func reset_pins() -> void:
	cfg.pins = []
	for a in apps:
		if a.kind == "steam":
			cfg.pins.append(a.id)
	for i in [browser] + DEFAULT_PINS:
		if by_id.has(i) and not i in cfg.pins:
			cfg.pins.append(i)
	save()

# ------------------------------------------------------------ input

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN:
		active = true
		active_at = Time.get_ticks_msec()
		OS.low_processor_usage_mode_sleep_usec = 6900
		if top:
			poll()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		active = false
		idle_rate()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		get_tree().quit()

func act(a: String) -> void:
	var e := InputEventAction.new()
	e.action = a
	e.pressed = true
	get_viewport().push_input(e)
	e = e.duplicate()
	e.pressed = false
	get_viewport().push_input(e)

func _input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		clicked_at = Time.get_ticks_msec()
	if e is InputEventJoypadButton:
		get_viewport().set_input_as_handled()
		if not pad_ok(e.device):
			return
		if e.pressed and e.button_index == JOY_BUTTON_GUIDE:
			if pipe:
				cmd("guide")         # shell.py counts the presses and knows what is in front
			elif active:
				home_key()
			else:
				api(["raise"])
			return
		# Pads are reported even while a game has focus: ignore them then.
		if not active or not e.pressed:
			return
		var ok := JOY_BUTTON_B if cfg.swap else JOY_BUTTON_A
		var no := JOY_BUTTON_A if cfg.swap else JOY_BUTTON_B
		match e.button_index:
			ok: act("ui_accept")
			no: back()
			JOY_BUTTON_START when lib.has(page) and page != "clips": peek()
			JOY_BUTTON_X, JOY_BUTTON_START: options()
			JOY_BUTTON_Y when undo.is_valid(): take_back()
			JOY_BUTTON_Y: sort_files()
			JOY_BUTTON_RIGHT_STICK: share()
			JOY_BUTTON_LEFT_SHOULDER: switch_tab(-1)
			JOY_BUTTON_RIGHT_SHOULDER: switch_tab(1)
	elif e is InputEventKey and get_viewport().gui_get_focus_owner() and (get_viewport().gui_get_focus_owner() is LineEdit or get_viewport().gui_get_focus_owner() is TextEdit):
		# Typing a name: only Esc is ours (unless the input method is using it).
		if e.pressed and e.keycode == KEY_ESCAPE:
			back()
			get_viewport().set_input_as_handled()
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_ESCAPE, KEY_BACKSPACE: back()
			KEY_MENU, KEY_X: options()
			KEY_HOME: go("home")
			KEY_S when e.get_modifiers_mask() == 0: sort_files()
			KEY_SPACE when page in ["files", "photos"] and can_peek(): peek()
			KEY_Z when e.ctrl_pressed and undo.is_valid(): take_back()
			KEY_N when page == "files" and e.ctrl_pressed and e.shift_pressed and not overlay: lib.files.new_folder()
			KEY_V when page == "files" and e.ctrl_pressed and not overlay: lib.files.paste_outside()
			KEY_C when page in ["files", "photos"] and e.ctrl_pressed and not overlay: lib[page].copy_current()
			KEY_R when e.get_modifiers_mask() == 0: share()
			KEY_PAGEUP, KEY_Q: switch_tab(-1)
			KEY_PAGEDOWN, KEY_E: switch_tab(1)
			_: return
		get_viewport().set_input_as_handled()
	elif e is InputEventMouseButton and not e.pressed and e.button_index == MOUSE_BUTTON_LEFT and pill_drag.size():
		var dx: float = e.position.x - pill_drag[1]
		if not split.is_empty() and absf(dx) > 70 and (dx > 0) == (split.ids.find(pill_drag[0]) == 0):
			cmd("swap")
		pill_drag = []
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_XBUTTON1:
		back()
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and not overlay and hint_at(e.position).is_valid():
		get_viewport().set_input_as_handled()
		hint_at(e.position).call()
	elif e is InputEventMouseButton and e.pressed and page == "home" and not overlay:
		if e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT] and last_tile:
			wheel_tiles((1.0 if e.button_index in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_RIGHT] else -1.0) * (e.factor if e.factor > 0 else 1.0))
			get_viewport().set_input_as_handled()
	elif e is InputEventPanGesture and page == "home" and not overlay and last_tile:
		wheel_tiles(e.delta.x if absf(e.delta.x) > absf(e.delta.y) else e.delta.y)
		get_viewport().set_input_as_handled()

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

func can_peek() -> bool:
	var f := get_viewport().gui_get_focus_owner()
	return overlay.name == "Viewer" if overlay else f is Item and f.kind == "file" and not f.data.get("kind", "") in ["folder", "pocket", "new"]

func peek() -> void:
	# A look at a file without opening its app; the same key puts it back.
	if not can_peek():
		return
	if overlay:
		back()
	else:
		lib[page].peek()

func share() -> void:
	if lib.has(page) and (not overlay or overlay.name == "Viewer"):
		lib[page].share_current()

func sort_files() -> void:
	if page == "files" and not overlay:
		lib.files.toggle_order()
	elif page == "photos" and not overlay:
		lib.photos.ask_filter()
	elif page == "clips" and not overlay:
		lib.clips.search()

func hint_at(p: Vector2) -> Callable:
	if top.visible and quick_hit.has_point(p):
		return cmd.bind("quick")
	if top.visible and find_hit.has_point(p):
		return cmd.bind("find")
	if not hints.visible:
		return Callable()
	for h in hint_hits:
		if h[0].has_point(p):
			return h[1]
	return Callable()

func _process(dt: float) -> void:
	pump_thumbs()
	for _i in 4:
		if icon_queue.is_empty():
			break
		var q: Array = icon_queue.pop_front()
		if is_instance_valid(q[0]):
			set_icon(q[0], q[1])
	if not active:
		pad_dir = Vector2i.ZERO
		return
	var dpad := false
	var d := Vector2i.ZERO
	for j in Input.get_connected_joypads():
		# Virtual mice (e.g. Sunshine's) can show up as unmapped joypads.
		if not pad_ok(j):
			continue
		var x := Input.get_joy_axis(j, JOY_AXIS_LEFT_X)
		var y := Input.get_joy_axis(j, JOY_AXIS_LEFT_Y)
		if absf(x) > 0.55 and absf(x) >= absf(y):
			d.x = int(signf(x))
		elif absf(y) > 0.55:
			d.y = int(signf(y))
		var stick := d
		if Input.is_joy_button_pressed(j, JOY_BUTTON_DPAD_LEFT): d = Vector2i.LEFT
		if Input.is_joy_button_pressed(j, JOY_BUTTON_DPAD_RIGHT): d = Vector2i.RIGHT
		if Input.is_joy_button_pressed(j, JOY_BUTTON_DPAD_UP): d = Vector2i.UP
		if Input.is_joy_button_pressed(j, JOY_BUTTON_DPAD_DOWN): d = Vector2i.DOWN
		dpad = dpad or d != stick
	if d != pad_dir:
		pad_dir = d
		pad_t = 0.4
		pad_push = dpad
		move(d)
		pad_push = false
	elif d != Vector2i.ZERO:
		pad_t -= dt
		if pad_t <= 0:
			pad_t = 0.11
			move(d)

func move(d: Vector2i) -> void:
	if d == Vector2i.ZERO:
		return
	var f := get_viewport().gui_get_focus_owner()
	pad_side = ["<", "", ">"][d.x + 1]
	if d.x: act("ui_left" if d.x < 0 else "ui_right")
	elif d.y: act("ui_up" if d.y < 0 else "ui_down")
	# A thud when there is nothing further that way (once, not while held).
	if f and pad_t > 0.2 and f == get_viewport().gui_get_focus_owner() and not (f is Item and (f.kind == "viewer" or (f.control == "slider" and d.x))):
		cmd("buzz:edge" + pad_side)
	pad_side = ""

func back() -> void:
	if page == "stage":
		leave_stage()
	elif overlay:
		sound("back")
		var cancel: Callable = overlay.get_meta("cancel", Callable())
		close_overlay()
		if cancel.is_valid():
			cancel.call()
	elif page == "settings" and subs.size():
		sound("back")
		close_sub()
	elif page == "settings" and not get_viewport().gui_get_focus_owner() in cats:
		sound("back")
		cats[cat].grab_focus()
	elif lib.has(page) and lib[page].up():
		sound("back")
	elif page != "home":
		sound("back")
		close_page()
		go("home")

func close_page() -> void:
	if page == opened:
		opened = ""
		cmd("open:")

func options() -> void:
	var f := get_viewport().gui_get_focus_owner()
	if f is Item and (not overlay or overlay.name == "Viewer"):
		f.options.emit()
	elif not overlay and page in ["files", "clips"]:
		lib[page].page_menu()

func on_focus(it: Item) -> void:
	if not quiet:
		sound("move")
	quiet = false
	if overlay:
		return
	last_focus[page] = it
	if it.kind == "tile":
		last_tile = it
		for n in navs:
			n.focus_neighbor_top = n.get_path_to(it)
		scroll_row(it)
	elif it.kind == "nav":
		last_nav = it
		for t in tiles:
			t.focus_neighbor_bottom = t.get_path_to(it)
	elif it.kind == "task":
		ensure(tasks_scroll, it)
	elif it.kind == "file":
		lib[page].focused(it)
	elif it.kind == "cell":
		ensure(grid_scroll, it)
	elif it.kind == "cat":
		if cats.find(it) != cat:
			show_cat(cats.find(it))
	elif it.kind == "row":
		ensure(rows_scroll, it)
	hints.queue_redraw()

func ensure(s: Glide, it: Control) -> void:
	var pointed := by_pointer
	await get_tree().process_frame
	if not is_instance_valid(it) or (pointed and s.wheeling):
		return
	# Where it will be once the list has arrived.
	var y := it.global_position.y - s.global_position.y + s.scroll_vertical - s.goal
	if y < 30:
		s.send(s.goal + y - 30)
	elif y + it.size.y > s.size.y - 30:
		s.send(s.goal + y + it.size.y - s.size.y + 30)

func scroll_row(it: Item) -> void:
	var x := row.position.x
	var l := x + it.position.x
	if l < MARGIN:
		x += MARGIN - l
	elif l + TILE > size.x - MARGIN:
		x -= l + TILE - (size.x - MARGIN)
	smear_row(x - row.position.x, 0.18)
	create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT).tween_property(row, "position:x", x, 0.18)

# ------------------------------------------------------------ pages

func go(p: String) -> void:
	if overlay:
		close_overlay()
	if stage_tween:
		stage_tween.kill()
	if page == "clips" and p != "clips":
		lib.clips.back_to = ""
	page = p
	if OS.get_environment("TILE_HOME_LOG") != "":
		print("PAGE ", p)
	if p in ["files", "photos"]:
		opened = p
		last_page = p
		cmd("open:" + p)
	if p != "stage":
		caption("")
	cmd("where:" + p)
	for k in pages:
		pages[k].visible = k == p
	top.queue_redraw()
	hints.queue_redraw()
	var c: Control = pages[p]
	c.modulate.a = 0
	if p != "stage": create_tween().tween_property(c, "modulate:a", 1.0, 0.12)
	quiet = true
	top.visible = p != "stage"
	hints.visible = p != "stage"
	if p == "stage":
		get_viewport().gui_release_focus()
		c.modulate.a = 1
	elif p == "settings":
		show_cat(cat)
		cats[cat].grab_focus()
	elif p == "tasks":
		get_viewport().gui_release_focus()
		tasks_tab = 0
		load_behind()
		fill_tasks()
		refresh_windows()
	elif lib.has(p):
		get_viewport().gui_release_focus()
		lib[p].enter()
	elif p == "apps":
		if grid.get_child_count():
			grid.get_child(0).grab_focus()
	elif last_focus.has("home") and is_instance_valid(last_focus.home):
		last_focus.home.grab_focus()
	elif tiles.size():
		tiles[0].grab_focus()

func clear(c: Node) -> void:
	for x in c.get_children():
		c.remove_child(x)
		x.queue_free()

func build_home() -> void:
	clear(pages.home)
	tiles.clear()
	navs.clear()
	last_focus.erase("home")
	row = Control.new()
	row.position = Vector2(MARGIN, 0)
	row.mouse_filter = MOUSE_FILTER_IGNORE
	pages.home.add_child(row)
	for id in cfg.pins:
		if by_id.has(id):
			var a: Dictionary = by_id[id]
			var t := Item.new(self, "tile", a.name)
			t.data = a
			t.pressed.connect(func(): launch(a))
			t.options.connect(tile_menu.bind(a))
			add_tile(t)
			icon_queue.append([t, a])
	var more := Item.new(self, "tile", L.t("すべてのアプリ"), "apps")
	more.pressed.connect(go.bind("apps"))
	add_tile(more)
	for n in [[L.t("すべてのアプリ"), "apps", go.bind("apps")], [L.t("開いているアプリ"), "tasks", go.bind("tasks")], [L.t("インターネット"), "web", web], [L.t("ファイル"), "files", go.bind("files")], [L.t("ギャラリー"), "photo", go.bind("photos")], [L.t("クリップボード"), "clip", go.bind("clips")], [L.t("設定"), "settings", go.bind("settings")], [L.t("デスクトップ"), "desktop", func(): cmd("desktop")], [L.t("電源"), "power", power_menu]]:
		var i := Item.new(self, "nav", n[0], n[1])
		i.danger = n[1] == "power"
		i.pressed.connect(n[2])
		pages.home.add_child(i)
		navs.append(i)
	for i in navs.size():
		navs[i].focus_neighbor_left = navs[i].get_path_to(navs[posmod(i - 1, navs.size())])
		navs[i].focus_neighbor_right = navs[i].get_path_to(navs[(i + 1) % navs.size()])
		navs[i].focus_neighbor_bottom = NodePath(".")
	for t in tiles:
		t.focus_neighbor_bottom = t.get_path_to(navs[0])
		t.focus_neighbor_top = NodePath(".")
	row_blur = ColorRect.new()
	row_blur.mouse_filter = MOUSE_FILTER_IGNORE
	row_blur.visible = false
	row_blur.z_index = 2         # the focused tile is at 1
	row_blur.material = ShaderMaterial.new()
	row_blur.material.shader = preload("res://row.gdshader")
	pages.home.add_child(row_blur)
	pages.home.move_child(row_blur, row.get_index() + 1)
	last_tile = tiles[0]
	mark_running()
	layout()

func add_tile(t: Item) -> void:
	t.custom_minimum_size = Vector2(TILE, TILE)
	t.size = t.custom_minimum_size
	t.position = Vector2(tiles.size() * (TILE + 30), 0)
	row.add_child(t)
	tiles.append(t)

func layout() -> void:
	queue_redraw()
	if page == "stage" and card:
		card_rect(stage_rect())
		fill_dock()
	if row:
		row.position.y = size.y * 0.29
		var w := 200.0
		var x := (size.x - w * navs.size()) / 2
		for n in navs:
			n.size = Vector2(w, 156)
			n.position = Vector2(x, size.y * 0.735)
			x += w

func make_scroll(parent: Control, l: float, t: float, r: float, b: float) -> Glide:
	var s := Glide.new()
	s.shutter = shutter
	s.set_anchors_preset(PRESET_FULL_RECT)
	s.offset_left = l
	s.offset_top = t
	s.offset_right = -r
	s.offset_bottom = -b
	parent.add_child(s)
	return s

func pad_box(s: ScrollContainer, inner: Control) -> void:
	var m := MarginContainer.new()
	for k in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + k, 24)
	m.size_flags_horizontal = SIZE_EXPAND_FILL
	m.mouse_filter = MOUSE_FILTER_PASS
	inner.mouse_filter = MOUSE_FILTER_PASS
	m.add_child(inner)
	s.add_child(m)

func build_apps() -> void:
	var p: Control = pages.apps
	var hb := HBoxContainer.new()
	hb.position = Vector2(MARGIN, 150)
	hb.add_theme_constant_override("separation", 8)
	p.add_child(hb)
	for i in TABS.size():
		var t := Item.new(self, "tab", L.t(TABS[i][0]))
		t.focus_mode = FOCUS_NONE
		t.custom_minimum_size = Vector2(Item.BOLD.get_string_size(L.t(TABS[i][0]), 0, -1, 24).x + 56, 56)
		t.pressed.connect(func(): switch_tab(i - tab))
		hb.add_child(t)
		tab_items.append(t)
	grid_scroll = make_scroll(p, MARGIN - 24, 226, MARGIN - 40, 100)
	grid = GridContainer.new()
	grid.columns = 7
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 24)
	pad_box(grid_scroll, grid)
	fill_grid()

func fill_grid() -> void:
	clear(grid)
	grid_scroll.scroll_vertical = 0
	for i in tab_items.size():
		tab_items[i].selected = i == tab
		tab_items[i].queue_redraw()
	var want: Array = TABS[tab][1]
	for a in apps:
		var ok: bool = want.is_empty() or (a.kind == "steam" and tab == 1)
		for c in a.get("categories", []):
			ok = ok or c in want
		if not ok:
			continue
		var it := Item.new(self, "cell", a.name)
		it.custom_minimum_size = Vector2(218, 204)
		it.selected = a.id in cfg.pins
		it.data = a
		it.mouse_filter = MOUSE_FILTER_PASS
		it.pressed.connect(func(): launch(a))
		it.options.connect(tile_menu.bind(a))
		grid.add_child(it)
		icon_queue.append([it, a])

# ------------------------------------------------------------ open windows

func build_tasks() -> void:
	for i in 2:
		var t := Item.new(self, "tab", "")
		t.focus_mode = FOCUS_NONE
		t.position = Vector2(MARGIN + i * 318, 150)
		t.size = Vector2(310, 56)
		t.pressed.connect(show_tasks.bind(i))
		pages.tasks.add_child(t)
		task_tabs.append(t)
	tasks_scroll = make_scroll(pages.tasks, MARGIN - 24, 222, MARGIN - 40, 100)
	tasks = GridContainer.new()
	tasks.columns = 3
	tasks.add_theme_constant_override("h_separation", 30)
	tasks.add_theme_constant_override("v_separation", 30)
	pad_box(tasks_scroll, tasks)
	tasks_empty = Label.new()
	tasks_empty.text = L.t("開いているアプリはありません")
	tasks_empty.add_theme_font_size_override("font_size", 32)
	tasks_empty.add_theme_color_override("font_color", col.sub)
	tasks_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tasks_empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tasks_empty.set_anchors_preset(PRESET_FULL_RECT)
	pages.tasks.add_child(tasks_empty)

func app_for(cls: String) -> Dictionary:
	if cls.begins_with("steam_app_"):
		return by_id.get("steam:" + cls.trim_prefix("steam_app_"), {})
	if by_id.has(cls + ".desktop"):
		return by_id[cls + ".desktop"]
	var c := cls.to_lower()
	if c == "":
		return {}
	for a in apps:
		if a.kind == "app" and (a.wmclass.to_lower() == c or a.id.to_lower() == c + ".desktop"):
			return a
	for a in apps:
		if a.kind == "app" and a.id.to_lower().ends_with("." + c + ".desktop"):
			return a
	return {}

func refresh_windows() -> void:
	api(["windows"], func(d): set_windows(d.get("windows", [])))

func set_windows(list: Array) -> void:
	var changed := JSON.stringify(list) != JSON.stringify(windows.map(func(w): return w.raw))
	if not changed:
		return
	windows = []
	for w in list:
		windows.append({raw = w, id = w.id, title = w.title, app = app_for(w.cls)})
	mark_running()
	if page == "tasks" and not overlay:
		fill_tasks()
	elif page == "stage":
		fill_dock()

func mark_running() -> void:
	for t in tiles:
		t.running = t.data.has("id") and windows_of(t.data.id).size() > 0
		t.queue_redraw()
	for n in navs:
		if n.icon == "tasks":
			n.badge = windows.size()
			n.queue_redraw()

func open_tile(i: int) -> void:
	# Super+1 to 9, from anywhere.
	if i >= tiles.size() or tiles[i].data.get("id", "") == "":
		return
	var a: Dictionary = tiles[i].data
	var open_ids := windows_of(a.id)
	if page == "stage" and open_ids.size():
		if not stage_id in open_ids:
			cmd("activate:" + open_ids[0])
		return
	if page != "home" or not active:
		cmd("home")
		if page == "stage":
			leave_stage(false)
		elif page != "home":
			go("home")
		await get_tree().create_timer(FLY).timeout
	if page == "home" and is_instance_valid(tiles[i]):
		quiet = true
		tiles[i].grab_focus()
		launch(a)

func found(e: Dictionary) -> void:
	# Something was chosen in the search bar (find.qml), over an app or over one of our pages.
	if overlay:
		close_overlay()
	var a: Dictionary = by_id.get(browser if e.what == "web" else e.id, {})
	if e.what == "file":
		if e.where or e.kind == "folder":
			if e.front:
				cmd("home")
			if page == "stage":
				leave_stage(false)
			# reveal() opens the folder that something is in.
			lib.files.reveal(e.id if e.where else e.id.path_join("."))
			return
		if e.front:
			await go_home()
		if lib.files.icons.is_empty():
			api(["places"], func(d): lib.files.icons = d.get("icons", {}))
		if page != "stage":
			open_file({id = e.id, name = e.title, kind = e.kind})
		return
	var url: String = e.id if e.what == "web" else ""
	if a.is_empty():
		if url != "":
			open(url)
		return
	var ids := windows_of(a.id)
	if url != "" and ids.size():
		open(url)                    # a new tab there
		url = ""
	if e.front and page == "stage" and ids.size():
		if not stage_id in ids:
			cmd("activate:" + ids[0])
		return
	if e.front or page == "stage":
		await go_home()
	launch(a, false, url)

func go_home() -> void:
	cmd("home")
	if page == "stage":
		leave_stage(false)
	await get_tree().create_timer(FLY).timeout

func windows_of(app_id: String) -> Array:
	return windows.filter(func(w): return w.app.get("id", "") == app_id).map(func(w): return w.id)

func show_tasks(i: int) -> void:
	tasks_tab = i
	sound("move")
	fill_tasks()
	load_behind()

func load_behind() -> void:
	api(["background"], func(d):
		var now: Array = d.get("items", [])
		if JSON.stringify(now) == JSON.stringify(behind):
			return
		behind = now
		if page == "tasks" and not overlay:
			fill_tasks())

func behind_open(b: Dictionary) -> void:
	# Ask the tray icon first: that shows the running app instead of starting it again.
	if b.tray != "":
		api(["tray-press", b.tray])
		await get_tree().create_timer(1.5).timeout
		if page != "tasks":
			return
	if by_id.has(b.appid):
		launch(by_id[b.appid])
	else:
		toast(L.t("画面を出せないアプリです"), "note")

func behind_stop(b: Dictionary) -> void:
	dialog(L.t("「%s」を終了します") % b.name, [[L.t("やめる"), Callable(), false], [L.t("終了する"), func():
		sound("back")
		api(["stop-app", b.id], func(_d): load_behind()), true]])

func fill_tasks() -> void:
	var titles := [L.t("画面に出ている  %d") % windows.size(), L.t("裏で動いている  %d") % behind.size()]
	for i in 2:
		task_tabs[i].title = titles[i]
		task_tabs[i].selected = i == tasks_tab
		task_tabs[i].queue_redraw()
	tasks_empty.text = L.t("裏で動いているアプリはありません") if tasks_tab else L.t("開いているアプリはありません")
	if tasks_tab:
		fill_behind()
		return
	var f := get_viewport().gui_get_focus_owner()
	var at := f.get_index() if f is Item and f.kind == "task" else 0
	var keep: String = f.data.id if f is Item and f.kind == "task" else task_focus
	clear(tasks)
	tasks_empty.visible = windows.is_empty()
	var target: Item
	for w in windows:
		var it := Item.new(self, "task", w.app.get("name", w.title))
		it.sub = w.title
		it.data = w
		it.custom_minimum_size = Vector2(540, 200)
		it.mouse_filter = MOUSE_FILTER_PASS
		it.pressed.connect(switch_to.bind(w.id))
		it.closed.connect(close_windows.bind([w.id]))
		it.options.connect(func(): dialog(it.title, [[L.t("切り替える"), switch_to.bind(w.id), false], [L.t("アプリを閉じる"), close_windows.bind([w.id]), true], [L.t("やめる"), Callable(), false]]))
		tasks.add_child(it)
		if not w.app.is_empty():
			icon_queue.append([it, w.app])
		if w.id == keep:
			target = it
	if not target and tasks.get_child_count():
		target = tasks.get_child(mini(at, tasks.get_child_count() - 1))
	if target:
		quiet = true
		target.grab_focus()
	hints.queue_redraw()

func fill_behind() -> void:
	var f := get_viewport().gui_get_focus_owner()
	var keep: String = f.data.id if f is Item and f.kind == "task" else ""
	clear(tasks)
	tasks_empty.visible = behind.is_empty()
	var target: Item
	for b in behind:
		var it := Item.new(self, "task", b.name)
		var mb := int(b.memory / 1048576.0)
		it.sub = L.t("裏で待機中") + (L.t("・メモリ %d MB") % mb if mb else "")
		it.data = {id = b.id, app = {id = b.appid, name = b.name, icon = b.icon, kind = "app"}}
		it.custom_minimum_size = Vector2(540, 200)
		it.mouse_filter = MOUSE_FILTER_PASS
		it.pressed.connect(behind_open.bind(b))
		it.closed.connect(behind_stop.bind(b))
		it.options.connect(func(): dialog(b.name, [[L.t("開く"), behind_open.bind(b), false], [L.t("終了する"), behind_stop.bind(b), true], [L.t("閉じる"), Callable(), false]]))
		tasks.add_child(it)
		if b.icon != "":
			icon_queue.append([it, it.data.app])
		if b.id == keep:
			target = it
	if not target and tasks.get_child_count():
		target = tasks.get_child(0)
	if target:
		quiet = true
		target.grab_focus()
	hints.queue_redraw()

func switch_to(id: String) -> void:
	for w in windows:
		if w.id == id:
			if ctrl:
				open_beside(w.app, w.title, id)
				return
			open_stage(w.app, w.title, id)
			stage_id = id
			# The window joins while the card is still growing; a pair waits for its places.
			var wait := 0.05 if split.is_empty() else 0.2
			await get_tree().create_timer(wait).timeout
			if page == "stage" and stage_id == id:
				tell(">", card.get_global_rect(), FLY - wait)
				await get_tree().process_frame
				cmd("activate:" + id)
			return

func close_windows(ids: Array) -> void:
	sound("back")
	# The shell reports each window that really closes ("list" event).
	for id in ids:
		cmd("close:" + id)

func switch_tab(d: int) -> void:
	pad_side = "<" if d < 0 else ">"
	pad_push = true
	turn_tab(d)
	pad_push = false
	pad_side = ""

func turn_tab(d: int) -> void:
	if lib.has(page) and not overlay:
		lib[page].switch_tab(d)
		return
	if page == "tasks" and not overlay:
		show_tasks(1 - tasks_tab)
		return
	if page != "apps" or overlay:
		return
	tab = posmod(tab + d, TABS.size())
	fill_grid()
	sound("move")
	quiet = true
	if grid.get_child_count():
		grid.get_child(0).grab_focus()

# ------------------------------------------------------------ settings

func build_settings() -> void:
	var v := VBoxContainer.new()
	v.position = Vector2(MARGIN - 20, 170)
	v.add_theme_constant_override("separation", 4)
	pages.settings.add_child(v)
	for i in CATS.size():
		var c := Item.new(self, "cat", L.t(CATS[i][0]), CATS[i][1])
		c.custom_minimum_size = Vector2(420, 82)
		c.pressed.connect(enter_rows)
		v.add_child(c)
		cats.append(c)
	rows_scroll = make_scroll(pages.settings, 580, 146, MARGIN - 40, 100)
	rows = VBoxContainer.new()
	rows.add_theme_constant_override("separation", 18)
	pad_box(rows_scroll, rows)

func new_rows() -> int:
	gen += 1
	clear(rows)
	rows_scroll.scroll_vertical = 0
	return gen

# Detail pages replace the right-hand rows; "back" returns one level.
func open_sub(t: String, build: Callable) -> void:
	subs.append([t, build])
	show_sub()

func show_sub() -> void:
	quiet = true
	cats[cat].grab_focus()
	new_rows()
	head(subs.back()[0])
	subs.back()[1].call()
	enter_rows()

func close_sub() -> void:
	subs.pop_back()
	if subs.is_empty():
		show_cat(cat)
		quiet = true
		cats[cat].grab_focus()
		enter_rows()
	else:
		show_sub()

func enter_rows() -> void:
	for r in rows.get_children():
		if r is Item:
			r.grab_focus()
			return

func show_cat(i: int) -> void:
	cat = i
	for k in cats.size():
		cats[k].selected = k == i
		cats[k].queue_redraw()
	subs.clear()
	new_rows()
	match i:
		0:
			var b := add_row(L.t("画面の明るさ"), "slider", 50)
			b.adjusted.connect(func(v): later("bright", ["set-brightness", v]))
			api(["brightness"], func(d): upd(b, d.get("brightness")))
			display_rows()
		1:
			var v := add_row(L.t("音量"), "slider", stat.get("volume", 0))
			v.adjusted.connect(func(x): later("vol", ["set-volume", x]))
			var m := add_row(L.t("音を消す"), "toggle", stat.get("muted", false))
			m.pressed.connect(func():
				upd(m, not m.value)
				api(["toggle-mute"], func(_d): poll()))
			head(L.t("音の出力先"))
			var g1 := gen
			api(["audio"], func(d):
				if g1 != gen: return
				upd(v, d.get("volume"))
				upd(m, d.get("muted"))
				var sinks := []
				for s in d.get("sinks", []):
					var r := add_row(s.description, "radio")
					r.selected = s["default"]
					sinks.append(r)
					r.pressed.connect(func():
						api(["set-sink", s.name])
						for q in sinks:
							q.selected = q == r
							q.queue_redraw())
				add_row(L.t("マイクとアプリごとの音量"), "link").pressed.connect(open_sub.bind(L.t("マイクとアプリごとの音量"), sound_detail)))
		2:
			var g := gen
			api(["net-detail"], func(d):
				if g != gen: return
				var con: Array = d.get("connected", [])
				add_row(L.t("インターネット接続"), "value", L.t("つながっていません") if con.is_empty() else (L.t("接続中") if d.get("connectivity") == "full" else L.t("制限あり")))
				for c in con:
					add_row(L.t("有線") if c.type == "ethernet" else "Wi-Fi", "value", c.connection)
					add_row(L.t("IPアドレス"), "value", c.ip)
					add_row(L.t("ルーター"), "value", c.gateway)
					add_row("DNS", "value", c.dns)
					add_row(L.t("MACアドレス"), "value", c.mac)
				if d.get("has_wifi"):
					var w := add_row("Wi-Fi", "toggle", d.wifi_enabled)
					w.pressed.connect(func():
						upd(w, not w.value)
						api(["wifi", "on" if w.value else "off"])))
		3:
			var g := gen
			api(["bluetooth"], func(d):
				if g != gen: return
				if not d.get("available"):
					add_row("Bluetooth", "value", L.t("使えません"))
					return
				var p := add_row("Bluetooth", "toggle", d.powered)
				p.pressed.connect(func():
					upd(p, not p.value)
					api(["bt-power", "on" if p.value else "off"]))
				head(L.t("登録済みの機器"))
				for x in d.devices:
					var r := add_row(x.name, "toggle", x.connected)
					r.data = {id = x.mac}
					r.options.connect(func(): dialog(x.name, [[L.t("登録を消す"), func():
						api(["bt-remove", x.mac], func(_d): if page == "settings" and cat == 3 and subs.is_empty(): show_cat(3)), true], [L.t("やめる"), Callable(), false]]))
					r.pressed.connect(func():
						upd(r, not r.value)
						api(["bt-connect" if r.value else "bt-disconnect", x.mac]))
				if d.devices.is_empty():
					add_row(L.t("まだありません"), "")
				add_row(L.t("新しい機器を登録する"), "link").pressed.connect(open_sub.bind(L.t("新しい機器を登録する"), bt_detail)))
		4:
			dark_row()
			look_rows()
			var mb := add_row(L.t("動きのぼかし"), "slider", cfg.blur, L.t("アプリを開いたり戻ったりするときの残像。0%で使いません"))
			mb.adjusted.connect(func(v):
				cfg.blur = v
				save())
		5:
			var s := add_row(L.t("右のボタンで決定する"), "toggle", cfg.swap, L.t("任天堂のコントローラーと同じ配置にします"))
			s.pressed.connect(func():
				cfg.swap = not cfg.swap
				upd(s, cfg.swap)
				save()
				send_pad()
				hints.queue_redraw())
			var b := add_row(L.t("コントローラーの振動"), "slider", cfg.rumble, L.t("0%にすると振動しません"))
			b.adjusted.connect(func(v):
				cfg.rumble = v
				save()
				send_pad()
				cmd("buzz:ok"))
			add_row(L.t("カーソル操作"), "value", L.t("左スティックを押し込むと切り替え"))
		6:
			for r in KEYS:
				add_row(L.t(r[0]), "value", L.t(r[1]))
		7:
			sound_row()
			var u := add_row(L.t("SuperキーをTile Homeで使う"), "toggle", cfg.superkey, L.t("オフにするとKDEのショートカットに戻ります"))
			u.pressed.connect(func():
				cfg.superkey = not cfg.superkey
				upd(u, cfg.superkey)
				save()
				cmd("super:%d" % int(cfg.superkey)))
			var path := OS.get_environment("HOME") + "/.config/autostart/tile-home.desktop"
			var a := add_row(L.t("ログインしたら自動で開く"), "toggle", FileAccess.file_exists(path))
			a.pressed.connect(func():
				if a.value:
					DirAccess.remove_absolute(path)
				else:
					DirAccess.make_dir_recursive_absolute(path.get_base_dir())
					DirAccess.copy_absolute(OS.get_environment("HOME") + "/.local/share/applications/tile-home.desktop", path)
				upd(a, FileAccess.file_exists(path)))
			var r := add_row(L.t("タイルを最初の並びに戻す"), "link")
			r.pressed.connect(func(): dialog(L.t("タイルを最初の並びに戻します"), [[L.t("やめる"), Callable(), false], [L.t("戻す"), func():
				reset_pins()
				build_home()
				fill_grid(), true]]))
			add_row("Language / 言語", "choice", {ja = "日本語", en = "English"}.get(cfg.lang, L.t("パソコンの設定に合わせる"))).pressed.connect(open_sub.bind("Language / 言語", func():
				for k in [["", L.t("パソコンの設定に合わせる")], ["ja", "日本語"], ["en", "English"]]:
					var o := add_row(k[1], "radio")
					o.selected = k[0] == cfg.lang
					o.pressed.connect(func():
						if k[0] == cfg.lang:
							return
						cfg.lang = k[0]
						save()
						# Starting again is the simple way to say everything anew. Open apps stay.
						if OS.get_environment("TILE_HOME_GUARD") != "":
							get_tree().quit(75)      # bin/tile-home opens it again
							return
						OS.set_restart_on_exit(true, OS.get_cmdline_args())
						get_tree().quit())))
			var q := add_row(L.t("Tile Homeを終了する"), "link")
			q.pressed.connect(func(): get_tree().quit())
		8:
			add_row(L.t("調子を確かめる"), "link", "", L.t("部品がどれも動いているか調べて、止まっていれば直します")).pressed.connect(open_sub.bind(L.t("調子を確かめる"), show_health))
			var g5 := gen
			api(["sysinfo"], func(d):
				if g5 != gen or d.is_empty(): return
				var g := 1073741824.0
				add_row(L.t("空き容量"), "value", "%.0f GB / %.0f GB" % [d.disk_free / g, d.disk_total / g])
				add_row(L.t("メモリ"), "value", L.t("%.1f GB 使用中 / %.0f GB") % [d.mem_used / g, d.mem_total / g])
				add_row("OS", "value", d.os)
				add_row("CPU", "value", d.cpu)
				add_row("GPU", "value", d.gpu)
				add_row(L.t("パソコンの名前"), "value", d.hostname))

func show_health() -> void:
	var g := gen
	health_n += 1
	var n := health_n
	head(L.t("調べています…"))
	var show := func(e: Dictionary):
		if g != gen or n != health_n:
			return
		health_n += 1                 # the first answer counts
		new_rows()
		head(subs.back()[0])
		var ok: bool = e.parts.all(func(p): return p.ok)
		head(L.t("どれも大丈夫です") if ok else L.t("使えないものがあります。直し続けています"))
		for p in e.parts:
			add_row(p.name, "value", L.t("大丈夫") if p.ok else L.t("使えません"))
		if e.mended.size():
			head(L.t("最近1週間に直したもの"))
			for r in e.mended:
				add_row(r.name, "value", r.at)
		head("")
		add_row(L.t("全部を起動し直す"), "link", "", L.t("開いているアプリはそのままです")).pressed.connect(func():
			restart_shell()
			toast(L.t("起動し直しました")))
		for r in rows.get_children():
			if r is Item:
				quiet = true
				r.grab_focus()
				break
	health_cb = show
	cmd("health")
	await get_tree().create_timer(12.0).timeout
	show.call({parts = [{name = L.t("Tile Homeの土台"), ok = false}], mended = []})

func add_row(t: String, control := "", value: Variant = "", sub := "") -> Item:
	var r := Item.new(self, "row", t)
	r.control = control
	r.value = value if value != null else 0
	r.sub = sub
	r.custom_minimum_size = Vector2(0, 100)
	r.size_flags_horizontal = SIZE_EXPAND_FILL
	r.mouse_filter = MOUSE_FILTER_PASS
	rows.add_child(r)
	r.focus_neighbor_left = r.get_path_to(cats[cat])
	r.focus_neighbor_right = NodePath(".")
	if rows.get_children().filter(func(x): return x is Item).size() == 1:
		cats[cat].focus_neighbor_right = cats[cat].get_path_to(r)
	return r

func head(t: String) -> void:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", Item.BOLD)
	l.add_theme_font_size_override("font_size", 24)
	l.add_theme_color_override("font_color", col.sub)
	rows.add_child(l)

# --- display details

const ROT := {none = "標準", right = "右に回転", inverted = "上下逆", left = "左に回転"}

func display_rows() -> void:
	var g := gen
	api(["displays"], func(d):
		if g != gen: return
		var many: bool = d.get("displays", []).size() > 1
		for o in d.get("displays", []):
			if many:
				head(L.t("モニター ") + o.name)
			var res := []
			var seen := {}
			var hz := []
			for x in o.modes:
				var k := "%d × %d" % [x.w, x.h]
				if not seen.has(k):
					seen[k] = true
					res.append([k, x.id, x.w == o.w and x.h == o.h])
				if x.w == o.w and x.h == o.h:
					hz.append(["%d Hz" % x.hz, x.id, x.hz == o.hz])
			var sc := []
			var pct := int(round(o.scale * 100))
			var steps := [100, 125, 150, 175, 200]
			if not pct in steps:
				steps.append(pct)
				steps.sort()
			for x in steps:
				sc.append(["%d%%" % x, x / 100.0, x == pct])
			var ro := []
			for k in ROT:
				ro.append([L.t(ROT[k]), k, k == o.rotation])
			choice(L.t("解像度"), o.name, "mode", res)
			choice(L.t("画面のなめらかさ"), o.name, "mode", hz)
			choice(L.t("文字やボタンの大きさ"), o.name, "scale", sc)
			choice(L.t("画面の向き"), o.name, "rotation", ro))

func choice(t: String, out: String, key: String, opts: Array) -> void:
	var now := ""
	for o in opts:
		if o[2]:
			now = o[0]
	add_row(t, "choice", now).pressed.connect(open_sub.bind(t, func():
		for o in opts:
			var r := add_row(o[0], "radio")
			r.selected = o[2]
			r.pressed.connect(func():
				if not o[2]:
					try_display(out, key, o[1]))))

func try_display(out: String, key: String, v: Variant) -> void:
	api(["display-set", out, key, v], func(d):
		if not d.get("ok"):
			return
		dialog(L.t("この画面で使いますか？"), [[L.t("元に戻す"), display_done.bind("display-revert"), false], [L.t("このまま使う"), display_done.bind("display-keep"), false]])
		overlay.set_meta("cancel", display_done.bind("display-revert"))
		count(overlay, 15))

func count(o: Control, n: int) -> void:
	# The backend has its own timer too, so a hidden dialog still reverts.
	while n > 0:
		if not is_instance_valid(o) or overlay != o:
			return
		o.get_meta("label").text = L.t("この画面で使いますか？（%d秒）") % n
		await get_tree().create_timer(1.0).timeout
		n -= 1
	if is_instance_valid(o) and overlay == o:
		close_overlay()
		display_done("display-revert")

func display_done(cmd: String) -> void:
	api([cmd], func(_d):
		if page == "settings" and cat == 0:
			show_cat(0)
			cats[0].grab_focus())

# --- sound details

func sound_detail() -> void:
	var g := gen
	api(["audio-detail"], func(d):
		if g != gen: return
		var src: Array = d.get("sources", [])
		for s in src:
			if s["default"]:
				var v := add_row(L.t("マイクの音量"), "slider", s.volume)
				v.adjusted.connect(func(x): later("mic", ["set-mic", x]))
				var m := add_row(L.t("マイクを切る"), "toggle", s.muted)
				m.pressed.connect(func():
					upd(m, not m.value)
					api(["mute-mic", "1" if m.value else "0"]))
		if src.size():
			head(L.t("使うマイク"))
		for s in src:
			var r := add_row(s.description, "radio")
			r.selected = s["default"]
			r.pressed.connect(func():
				api(["set-source", s.name], func(_d): if g == gen: show_sub()))
		head(L.t("アプリごとの音量"))
		for s in d.get("streams", []):
			var r := add_row(s.name, "slider", s.volume, s.media)
			r.adjusted.connect(func(x): later("stream%d" % int(s.index), ["set-stream", int(s.index), x]))
		if d.get("streams", []).is_empty():
			add_row(L.t("いま音を出しているアプリはありません"))
		enter_rows())

# --- bluetooth pairing

func bt_detail() -> void:
	var g := gen
	var wait := add_row(L.t("探しています…"), "", "", L.t("機器をペアリングモードにしてください"))
	api(["bt-scan"], func(d):
		if g != gen: return
		wait.title = L.t("もう一度探す")
		wait.sub = L.t("%d台見つかりました") % d.get("devices", []).size()
		wait.queue_redraw()
		wait.pressed.connect(show_sub)
		for x in d.get("devices", []):
			var r := add_row(x.name, "link")
			r.pressed.connect(func():
				if r.sub == L.t("登録しています…"): return
				r.sub = L.t("登録しています…")
				r.queue_redraw()
				api(["bt-pair", x.mac], func(q):
					if g != gen: return
					if q.get("ok"):
						close_sub()
					else:
						r.sub = L.t("登録できませんでした。ペアリングモードか確認してください")
						r.queue_redraw())))

func dark_row() -> void:
	var r := add_row(L.t("暗い画面にする"), "toggle", cfg.dark)
	r.pressed.connect(func():
		cfg.dark = not cfg.dark
		upd(r, cfg.dark)
		repaint())

func repaint() -> void:
	col = Look.colors(cfg)
	save()
	redraw_all(self)
	cmd("look")                   # the panels inside KWin

func look_rows() -> void:
	# Theme and colours. Each list stays open, so that the choice can be seen at once.
	for k in [["theme", "themes", L.t("テーマ")], ["accent", "accents", L.t("目立たせる色")]]:
		var all: Dictionary = Look.load_table()[k[1]]
		var now: Dictionary = all.get(cfg[k[0]], all.values()[0])
		add_row(k[2], "choice", L.t(now.name)).pressed.connect(open_sub.bind(k[2], func():
			var made := []
			for id in all:
				var r := add_row(L.t(all[id].name), "radio")
				r.selected = id == cfg[k[0]]
				if k[1] != "themes":
					r.swatch = [all, id, k[1]]
				made.append(r)
				r.pressed.connect(func():
					cfg[k[0]] = id
					for o in made:
						o.selected = o == r
					repaint())))

func sound_row() -> void:
	var r := add_row(L.t("操作音を鳴らす"), "toggle", cfg.sounds)
	r.pressed.connect(func():
		cfg.sounds = not cfg.sounds
		upd(r, cfg.sounds)
		save())

func redraw_all(n: Node) -> void:
	if n is CanvasItem:
		n.queue_redraw()
	if n is Label:
		n.add_theme_color_override("font_color", col.sub)
	if n is LineEdit:
		Forms.style(self, n)
	for c in n.get_children():
		redraw_all(c)

func upd(it, v: Variant) -> void:
	if is_instance_valid(it) and v != null:
		it.value = v
		it.queue_redraw()

func later(key: String, args: Array) -> void:
	# Coalesce slider changes: only the newest value is sent.
	var first := not pending.has(key)
	pending[key] = args
	if first:
		await get_tree().create_timer(0.12).timeout
		var a: Array = pending[key]
		pending.erase(key)
		api(a, func(_d): poll())

# ------------------------------------------------------------ actions

func web() -> void:
	# A new tab in the browser that is already open, shown like any other app.
	const START := "https://www.google.com"
	var ids := windows_of(browser)
	if ids.size():
		open(START)
		switch_to(ids[0])
	elif by_id.has(browser):
		launch(by_id[browser], false, START)
	else:
		open(START)

func launch(a: Dictionary, again := false, url := "") -> void:
	if page == "stage":
		return
	var open_ids := windows_of(a.id)
	if open_ids.size() and not again:
		# Already open: go back to it instead of starting a second copy.
		switch_to(open_ids[0])
		return
	if ctrl:
		open_beside(a, a.name, "")
		return
	open_stage(a, a.name)
	var n := stage_n
	if a.kind == "steam":
		api(["launch-steam", a.appid])
	elif url != "":
		open(url)
	else:
		api(["launch", a.path])
	await get_tree().create_timer(1.2).timeout
	if n == stage_n and stage_id == "" and page == "stage":
		card.sub = L.t("開いています…")
		card.queue_redraw()
	await get_tree().create_timer(60.0 if a.kind == "steam" else 15.0).timeout
	if n == stage_n and stage_id == "" and page == "stage":
		leave_stage()

# ------------------------------------------------------------ stage: apps inside Tile Home

func start_shell() -> void:
	var d := OS.execute_with_pipe("/usr/bin/python3", [backend.get_base_dir() + "/shell.py"])
	if d.is_empty():
		return
	pipe = d.stdio
	shell_pid = d.pid
	pipe_thread = Thread.new()
	var from := pipe
	pipe_thread.start(func():
		while from.is_open():
			var l := from.get_line()
			if l == "":
				if from.eof_reached() or from.get_error() != OK:
					break
				continue
			var e = JSON.parse_string(l)
			if e is Dictionary:
				on_shell.call_deferred(e)
		shell_ended.call_deferred())
	send_pad()
	if cfg.superkey:
		cmd("super:1")

func watch_shell() -> void:
	# It may also hang instead of ending. Six answers missing is half a minute.
	if not pipe:
		return
	if unanswered >= 6:
		unanswered = 0
		OS.kill(shell_pid)            # shell_ended() starts the next one
		return
	unanswered += 1
	cmd("ping")

func restart_shell() -> void:
	shell_falls.clear()
	if pipe:
		OS.kill(shell_pid)
	else:
		start_shell()

# Without shell.py neither the Super key nor pads work, so it is started again. Its errors
# are in ~/.cache/tile-home/shell.log.
func shell_ended() -> void:
	if closing or not pipe_thread:
		return
	pipe_thread.wait_to_finish()
	pipe_thread = null
	pipe = null
	OS.is_process_running(shell_pid)    # clears the finished process away
	cursor_on = false
	hints.queue_redraw()
	top.queue_redraw()
	var now := Time.get_ticks_msec()
	shell_falls = shell_falls.filter(func(t): return now - t < 60000)
	shell_falls.append(now)
	unanswered = 0
	var hopeless := shell_falls.size() > 5
	if shell_falls.size() == 6:
		push_error("shell.py keeps ending; see ~/.cache/tile-home/shell.log")
		api(["super-back"])           # better KDE's Super key than none
		toast(L.t("ショートカットが使えません。直し続けています"), "error")
	await get_tree().create_timer(20.0 if hopeless else 0.5).timeout
	if closing or pipe:
		return
	start_shell()
	cmd("open:" + opened)
	cmd("where:" + page)

func cmd(c: String) -> void:
	if pipe:
		pipe.store_line(c)

func on_shell(e: Dictionary) -> void:
	if OS.get_environment("TILE_HOME_LOG") != "":
		print(JSON.stringify(e), " page=", page)
	match e.ev:
		"pong":
			unanswered = 0
		"ping":
			cmd("pong")
		"health":
			if health_cb.is_valid():
				health_cb.call(e)
		"apps":
			reload_apps()
		"all":
			# Super twice: all apps, wherever that was.
			all_at = Time.get_ticks_msec()
			if page == "stage":
				leave_stage(false)
			if page != "apps" or overlay:
				go("apps")
		"stage":
			# The first of two presses may have started an app on its way back.
			if page == "apps" and Time.get_ticks_msec() - all_at < 800:
				return
			last_page = ""
			var a := app_for(e.cls)
			if page != "stage":
				if overlay:
					close_overlay()
				set_card(a, e.title)
				go("stage")
				card_rect(stage_rect())
			elif stage_app != a or stage_app.is_empty():
				set_card(a, e.title)
				card_rect(stage_rect())
			stage_id = e.id
			stage_title = e.title
			recent.erase(e.id)
			recent.push_front(e.id)
			bigs[e.id] = e.big
			if want_split:
				want_split = false
				if split.is_empty():
					cmd("split")
			card.sub = ""
			card.queue_redraw()
			sync_split()
			stage_full = e.full
			if not active:
				idle_rate()
			tell("<", home_rect(tile_of(a)), FLY)
			fill_dock()
			refresh_windows()
		"layout":
			var was := split
			split = e if e.ids.size() else {}
			if bool(e.get("dividing", false)) != dividing:
				# The line between two apps (osd.qml) is being dragged: the effect must not animate each step.
				dividing = not dividing
				if dividing:
					caption(" |")
				else:
					get_tree().create_timer(0.3).timeout.connect(func():
						if page == "stage" and not dividing:
							tell("<", home_rect(tile_of(stage_app)), FLY))
			if page == "stage":
				sync_split(was)
				fill_dock()
			elif split.is_empty():
				drop_pair()
		"cursor":
			cursor_on = e.on
			hints.queue_redraw()
			top.queue_redraw()
			if page == "stage":
				fill_dock()
		"tasks":
			# Select: the open apps; pressed again, back to where it was pressed.
			var here: Array = windows.map(func(w): return w.id)
			if page == "tasks":
				if task_back in here:
					switch_to(task_back)
				else:
					go("home")
			else:
				var last := recent.filter(func(r): return r in here)
				var in_app := page == "stage" and stage_id != ""
				task_back = stage_id if in_app else ""
				task_focus = last[1] if in_app and last.size() > 1 else (last[0] if last.size() else "")
				if page == "stage":
					leave_stage(false)
				go("tasks")
				task_focus = ""
		"page":
			if page == e.page and active:
				if page == "clips" and lib.clips.back_to != "":
					lib.clips.set_words("")
					back()
				else:
					close_page()
					go("home")
			else:
				if e.page == "clips" and lib.has("clips"):
					lib.clips.back_to = stage_id if page == "stage" else ""
				if page == "stage":
					leave_stage(false)
				go(e.page)
		"tile":
			open_tile(int(e.n) - 1)
		"settings":
			if page == "stage":
				leave_stage(false)
			cat = 1
			go("settings")
		"home":
			if page == "stage":
				leave_stage(e.get("closed", false))
		"chosen":
			# Tile Home got the focus while an app shows: Alt+Tab, or only a click on the bar.
			if page == "stage" and opened != "" and Time.get_ticks_msec() - clicked_at > 500:
				cmd("page:" + opened)
		"again":
			home_key()
		"found":
			found(e)
		"toast":
			toast(e.text, "error")
		"list":
			refresh_windows()
		"desktop":
			go("home")

func home_key() -> void:
	# Super, or the home button of a pad, while Tile Home is in front: home, and from there back to
	# what was used last. Pressed twice: all apps (shell.py).
	if page == "stage":
		leave_stage(false)
	elif overlay and page == "home":
		back()
	elif page != "home":
		sound("ok")
		go("home")
	else:
		sound("ok")
		var here := windows.map(func(w): return w.id)
		var last := recent.filter(func(r): return r in here)
		if last_page != "" and last_page == opened:
			go(last_page)
		elif last.size():
			switch_to(last[0])
		else:
			go("apps")

func stage_rect() -> Rect2:
	return Rect2(GAP, GAP, size.x - 2 * GAP, size.y - GAP - BAR)

func build_stage() -> void:
	dock = Control.new()
	dock.set_anchors_preset(PRESET_FULL_RECT)
	dock.mouse_filter = MOUSE_FILTER_IGNORE
	dock.draw.connect(func():
		var n := Time.get_datetime_dict_from_system()
		var clock := "%d:%02d" % [n.hour, n.minute]
		var w := Item.BOLD.get_string_size(clock, 0, -1, 30).x
		say(dock, Item.BOLD, clock, Vector2(size.x - 32 - w, size.y - 31), 30, col.text)
		if not split.is_empty() and not split.pending:
			say(dock, Item.REG, L.t("Super+Space で2つに戻す") if split.zoom else L.t("Super+Space で拡大"), Vector2(size.x - 742, size.y - 34), 20, col.sub))
	pages.stage.add_child(dock)
	mark = Control.new()
	mark.set_anchors_preset(PRESET_FULL_RECT)
	mark.mouse_filter = MOUSE_FILTER_IGNORE
	mark.visible = false
	mark.draw.connect(func():
		var s := StyleBoxFlat.new()
		s.draw_center = false
		s.border_color = col.accent
		s.set_border_width_all(6)
		s.set_corner_radius_all(14)
		mark.draw_style_box(s, mark_rect.grow(7)))
	pages.stage.add_child(mark)

func make_card(a: Dictionary, title: String) -> Item:
	var c := Item.new(self, "card", a.get("name", title))
	c.focus_mode = FOCUS_NONE
	c.mouse_filter = MOUSE_FILTER_IGNORE
	c.data = {app = a}
	pages.stage.add_child(c)
	pages.stage.move_child(c, 0)
	if not a.is_empty():
		set_icon(c, a)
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
	var n: String = {files = "files:" + L.t("ファイル"), photos = "photos:" + L.t("ギャラリー")}.get(opened, "")
	DisplayServer.window_set_title("Tile Home" + t + (" #" + n if n != "" and page in ["stage", opened] else ""))

func tell(sign: String, r: Rect2, sec: float) -> void:
	# The KWin effect reads this to move the app's window along with our card (effect/).
	caption(" %s%.4f,%.4f,%.4f,%.4f,%d,%.3f" % [sign, r.position.x / size.x, r.position.y / size.y, r.size.x / size.x, r.size.y / size.y, int(sec * 1000), shutter() * 1000])

func tile_of(a: Dictionary) -> Item:
	for t in tiles:
		if t.data.get("id", "") == a.get("id", "-"):
			return t
	return null

func home_rect(target: Item) -> Rect2:
	# Where the tile will be once the row has finished scrolling.
	if not target:
		return Rect2(size / 2 - Vector2(180, 180), Vector2(360, 360))
	return Rect2(clampf(row.position.x + target.position.x, MARGIN, size.x - MARGIN - TILE), row.position.y, TILE, TILE)

func idle_rate() -> void:
	# Behind an app there is little to draw, but let a running animation finish smoothly.
	OS.low_processor_usage_mode_sleep_usec = 6900
	idle_n += 1
	var n := idle_n
	await get_tree().create_timer(0.5).timeout
	if n == idle_n and not active and not dividing:
		OS.low_processor_usage_mode_sleep_usec = 30000 if page == "stage" and not stage_full else 100000

func shutter() -> float:
	# How long the "camera" stays open, in seconds: motion blur is speed times this.
	return cfg.blur / 100.0 * 0.033

func blur_amount() -> float:
	return shutter() * 7.5

func smear_row(dist: float, time: float) -> void:
	if row_blur_tween:
		row_blur_tween.kill()
	if cfg.blur <= 0 or absf(dist) < 20 or not row_blur:
		if row_blur:
			row_blur.visible = false
		return
	var mat: ShaderMaterial = row_blur.material
	row_blur.position = Vector2(0, row.position.y - 60)
	row_blur.size = Vector2(size.x, TILE + 160)
	row_blur.visible = true
	# An ease-out (quad) move starts at twice its average speed and slows down evenly.
	row_blur_tween = row_blur.create_tween()
	row_blur_tween.tween_method(func(v: float): mat.set_shader_parameter("amount", v), 2 * dist / time * shutter() / size.x, 0.0, time)
	row_blur_tween.tween_callback(func(): row_blur.visible = false)

func smear(c: Item, from: Rect2, to: Rect2, time: float) -> void:
	# Motion blur while a card flies. It has its own tween, so it always ends sharp.
	if blur_amount() <= 0 or c.get_parent() is CanvasGroup:
		return
	var still := func(a: float, w: float, b: float, v: float) -> float:
		return a + w / 2 if absf(w - v) < 1 else a + w * (b - a) / (w - v)
	var g := CanvasGroup.new()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://motion.gdshader")
	mat.set_shader_parameter("focus", Vector2(still.call(from.position.x, from.size.x, to.position.x, to.size.x), still.call(from.position.y, from.size.y, to.position.y, to.size.y)) / size)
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

# --- two apps side by side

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
		var a := app_for(split.cls[i])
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
		mark_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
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
	pages.stage.add_child(picker)
	var l := Label.new()
	l.text = L.t("となりに並べるアプリを選んでください")
	l.add_theme_font_override("font", Item.BOLD)
	l.add_theme_font_size_override("font_size", 28)
	l.add_theme_color_override("font_color", col.text)
	l.position = Vector2(16, 20)
	picker.add_child(l)
	var choices := []
	for w in windows:
		if not w.id in split.ids:
			choices.append([w.app, w.app.get("name", w.title), w.id])
	for id in cfg.pins:
		if by_id.has(id) and windows_of(id).is_empty():
			choices.append([by_id[id], by_id[id].name, ""])
	var cols := maxi(1, int((r.size.x + 4) / 230))
	for i in mini(choices.size(), cols * 4):
		var c: Array = choices[i]
		var it := Item.new(self, "cell", c[1])
		it.on_press = true
		it.focus_mode = FOCUS_NONE
		it.selected = c[2] != ""
		it.position = Vector2(12 + (i % cols) * 230, 84 + (i / cols) * 220)
		it.size = Vector2(214, 204)
		it.pressed.connect(func(): pick(it, c[0], c[1], c[2]))
		picker.add_child(it)
		if not c[0].is_empty():
			icon_queue.append([it, c[0]])
	picker.modulate.a = 0
	create_tween().tween_property(picker, "modulate:a", 1.0, 0.25)

func pick(it: Item, a: Dictionary, title: String, id: String) -> void:
	var from := it.get_global_rect()
	picker.visible = false       # stays allocated so that it is not opened again
	var side := free_side()
	pair[side] = make_card(a, title)
	var c: Item = pair[side]
	var tw := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	fly(tw, c, from, arr_rect(split.rects[side]), 0.24)
	bring_second(c, a, id)

func bring_second(c: Item, a: Dictionary, id: String) -> void:
	stage_n += 1
	var n := stage_n
	if id != "":
		await get_tree().create_timer(0.24).timeout
		cmd("activate:" + id)
		return
	if a.kind == "steam":
		api(["launch-steam", a.appid])
	else:
		api(["launch", a.path])
	await get_tree().create_timer(1.2).timeout
	if is_instance_valid(c) and not split.is_empty() and split.pending:
		c.sub = L.t("開いています…")
		c.queue_redraw()
	await get_tree().create_timer(60.0 if a.kind == "steam" else 15.0).timeout
	if n == stage_n and not split.is_empty() and split.pending:
		cmd("unsplit")

func open_beside(a: Dictionary, title: String, id: String) -> void:
	# From home: the app used last goes left, the pressed tile grows into the right half.
	ctrl = false
	var left := {}
	for r in recent + windows.map(func(w): return w.id):
		for w in windows:
			if left.is_empty() and w.id == r and r != id:
				left = w
	if left.is_empty():
		# Nothing to pair with yet: open it, then offer the choice for the other side.
		want_split = true
		if id != "":
			switch_to(id)
		else:
			launch(a)
		return
	var f := get_viewport().gui_get_focus_owner()
	var from := Rect2(size / 2 - Vector2(180, 180), Vector2(360, 360))
	if f is Item and f.kind in ["tile", "cell", "task", "file"]:
		from = f.get_global_rect()
	var old: Control = pages[page]
	drop_pair()
	split = {}
	stage_id = ""
	set_card(left.app, left.title)
	card.visible = false
	go("stage")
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
	old.focus_behavior_recursive = FOCUS_BEHAVIOR_DISABLED
	stage_tween = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	fly(stage_tween, pair[1], from, Rect2(full.position + Vector2(w + 16, 0), Vector2(w, full.size.y)), 0.24)
	stage_tween.tween_property(pair[0], "modulate:a", 1.0, 0.2)
	stage_tween.tween_property(old, "modulate:a", 0.0, 0.18)
	stage_tween.tween_property(dock, "modulate:a", 1.0, 0.24)
	for i in dock_items:
		i.modulate.a = 0
		stage_tween.tween_property(i, "modulate:a", 1.0, 0.24)
	var second: Item = pair[1]
	await get_tree().create_timer(0.26).timeout
	old.focus_behavior_recursive = FOCUS_BEHAVIOR_INHERITED
	old.modulate.a = 1
	if page != "stage":
		return
	old.visible = false
	cmd("beside:" + left.id)
	bring_second(second, a, id)

func open_stage(a: Dictionary, title: String, id := "") -> void:
	# The pressed tile grows into the place where the app will appear.
	var f := get_viewport().gui_get_focus_owner()
	var from := Rect2(size / 2 - Vector2(180, 180), Vector2(360, 360))
	if f is Item and f.kind in ["tile", "cell", "task", "file"]:
		from = f.get_global_rect()
	var old: Control = pages[page]
	stage_n += 1
	stage_id = ""
	stage_title = title
	set_card(a, title)
	go("stage")
	fill_dock()
	old.visible = true
	old.focus_behavior_recursive = FOCUS_BEHAVIOR_DISABLED
	dock.modulate.a = 0
	mark.visible = false
	var to := stage_rect()
	var slot: int = split.ids.find(id) if id != "" and not split.is_empty() else -1
	for i in 2:
		if pair[i]:
			pair[i].visible = slot >= 0 and i != slot
	if slot >= 0:
		to = arr_rect(split.rects[slot])
	stage_tween = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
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
		old.visible = page != "stage" and pages[page] == old
		old.modulate.a = 1)
	# go() may kill the tween, so the page is made usable again independently.
	get_tree().create_timer(FLY + 0.05).timeout.connect(func():
		old.focus_behavior_recursive = FOCUS_BEHAVIOR_INHERITED
		if page == "stage":
			old.visible = false
		old.modulate.a = 1)

func leave_stage(returning := true) -> void:
	# Each app on stage shrinks back into its tile.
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
		leaving.append([card, Rect2(Vector2.ZERO, size) if bigs.get(stage_id, false) else stage_rect()])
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
	var dest := came_from if returning and came_from != "" else "home"
	came_from = ""
	pages[dest].focus_behavior_recursive = FOCUS_BEHAVIOR_INHERITED
	go(dest)
	caption("")
	stage_id = ""
	pages.stage.visible = true
	stage_tween = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	for l in leaving:
		var c: Item = l[0]
		var target: Item = tile_of(c.data.app) if dest == "home" else null
		if target:
			quiet = true
			target.grab_focus()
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
		pages.stage.visible = page == "stage"
		dock.modulate.a = 1)

func fill_dock() -> void:
	for i in dock_items:
		i.queue_free()
	dock_items.clear()
	if page == "stage":
		dock.modulate.a = 1      # otherwise it is fading away
	var y := size.y - BAR + 10
	var x := 20.0
	var add := func(at: float, title: String, ic: String, w: float, press: Callable) -> Item:
		var i := Item.new(self, "dock", title, ic)
		i.focus_mode = FOCUS_NONE
		i.position = Vector2(at, y)
		i.size = Vector2(w, 64)
		i.pressed.connect(press)
		if page != "stage":
			i.modulate.a = 0
		pages.stage.add_child(i)
		dock_items.append(i)
		return i
	add.call(x, L.t("ホーム"), "home", 160.0, func():
		came_from = ""
		if stage_id == "": leave_stage()
		else: cmd("home"))
	x += 190
	var two := not split.is_empty()
	var right := size.x - (718 if two else 518) - (78 if cursor_on else 0)
	var order := windows
	if two:
		# The pair comes first, left app on the left.
		order = windows.filter(func(w): return w.id in split.ids)
		order.sort_custom(func(p, q): return split.ids.find(p.id) < split.ids.find(q.id))
		order += windows.filter(func(w): return not w.id in split.ids)
	for w in order:
		var on: bool = w.id == stage_id or (two and w.id in split.ids)
		var wide := minf(300, 92 + Item.BOLD.get_string_size(w.app.get("name", w.title), 0, -1, 24).x) if on else 68.0
		if x + wide > right:
			break
		var i: Item = add.call(x, w.app.get("name", w.title) if on else "", "", wide, func():
			if on and two:
				pill_drag = [w.id, get_viewport().get_mouse_position().x]
			if w.id == stage_id:
				return
			came_from = ""
			if ctrl and not two and stage_id != "":
				choosing = true
				cmd("split")
			cmd("activate:" + w.id))
		i.selected = w.id == stage_id
		i.running = on
		i.sub = w.app.get("name", w.title)
		if not w.app.is_empty():
			set_icon(i, w.app)
		x += wide + 10
	if two:
		add.call(size.x - 418, L.t("1つに戻す"), "single", 210.0, func(): cmd("unsplit"))
	elif stage_id != "":
		add.call(size.x - 498, L.t("2つ並べる"), "split", 210.0, func(): cmd("split"))
		add.call(size.x - 278, "", "max", 68.0, func(): cmd("max"))
	if cursor_on:
		var c: Item = add.call(size.x - (792 if two else 592), "", "gamepad", 68.0, func(): cmd("cursor"))
		c.lit = true
	add.call(size.x - 200, "", "mute" if stat.get("muted", false) else "sound", 68.0, func(): cmd("quick"))
	dock.queue_redraw()

func open_file(e: Dictionary) -> void:
	var from := page
	var icon: String = lib.files.icons.get(e.kind, "")
	var f := get_viewport().gui_get_focus_owner()
	var pic: Texture2D = f.thumb if f is Item and f.kind == "file" else null
	open_stage({id = "file", name = e.name, kind = "app", icon = icon}, e.name)
	if pic:
		card.set_cover(pic)
	came_from = from
	var n := stage_n
	var opener := []
	api(["open-file", e.id], func(d): opener.append(d.get("app", "")))
	await get_tree().create_timer(1.4).timeout
	if n != stage_n or stage_id != "" or page != "stage":
		return
	card.sub = L.t("開いています…")
	card.queue_redraw()
	# An app that was already open shows the file there without coming forward itself.
	var ids := windows_of(opener[0]) if opener.size() else []
	if ids.size():
		cmd("activate:" + ids[0])
	await get_tree().create_timer(12.0).timeout
	if n == stage_n and stage_id == "" and page == "stage":
		leave_stage()
		toast(L.t("開けませんでした。もう一度試してください"), "error")

var undo := Callable()        # takes back the last thing, while its message is up

func toast(t: String, sort := "done", back := Callable()) -> void:
	# sort: "done", "error", "note" (something to know or do first), or "busy" (still at it: no mark, no sound).
	if toast_box:
		toast_box.queue_free()
	undo = back
	var b := Item.new(self, "toast", t)
	b.control = sort
	b.focus_mode = FOCUS_NONE
	b.sub = ("%s  %s" % ["Y" if has_pad() else "Ctrl+Z", L.t("元に戻す")]) if back.is_valid() else ""
	var side := 64.0 if sort != "busy" else 0.0
	var more := Item.BOLD.get_string_size(b.sub, 0, -1, 24).x + 72 if b.sub != "" else 0.0
	var w := minf(Item.BOLD.get_string_size(t, 0, -1, 26).x + 80 + side + more, size.x - 200)
	b.value = more
	b.mouse_filter = MOUSE_FILTER_STOP if back.is_valid() else MOUSE_FILTER_IGNORE
	b.pressed.connect(take_back)
	toast_box = b
	b.z_index = 50
	b.size = Vector2(w, 72)
	b.position = Vector2((size.x - w) / 2, size.y - 180)
	b.modulate.a = 0
	add_child(b)
	if sort != "busy" and cfg.sounds and active:
		players[sort].play()
	var tw := b.create_tween()
	tw.tween_property(b, "modulate:a", 1.0, 0.15)
	tw.tween_interval(7.0 if back.is_valid() else 3.5)
	tw.tween_property(b, "modulate:a", 0.0, 0.3)
	tw.tween_callback(b.queue_free)
	tw.finished.connect(func():
		if toast_box == b:
			toast_box = null
			undo = Callable())

func take_back() -> void:
	var f := undo
	undo = Callable()
	if f.is_valid():
		f.call()

func ask(t: String, value: String, done: Callable, same := false) -> void:
	# A dialog with one text field; Enter confirms.
	var e := LineEdit.new()
	var ok := func():
		var v := e.text.strip_edges()
		close_overlay()
		if v != "" and (same or v != value):
			done.call(v)
	dialog(t, [["", Callable(), false], [L.t("決定"), func(): pass, false], [L.t("やめる"), Callable(), false]])
	var p: Control = overlay.get_meta("panel")
	var slots := p.get_children().filter(func(c): return c is Item)
	e.position = slots[0].position
	e.size = slots[0].size
	slots[0].free()
	for c in slots[1].pressed.get_connections():
		slots[1].pressed.disconnect(c.callable)
	slots[1].pressed.connect(ok)
	e.text = value
	Forms.style(self, e)
	e.text_submitted.connect(func(_t): ok.call())
	p.add_child(e)
	e.grab_focus()
	var dot := value.rfind(".")
	e.select(0, dot if dot > 0 else -1)
	e.caret_column = dot if dot > 0 else value.length()

func want_thumb(it: Item, path: String) -> void:
	thumb_queue.append([it, path])

func pump_thumbs() -> void:
	# Two helpers at a time, a few files each, so the first ones show up quickly.
	while thumb_jobs < 2 and thumb_queue.size():
		var batch := []
		while batch.size() < 6 and thumb_queue.size():
			var q: Array = thumb_queue.pop_front()
			if is_instance_valid(q[0]):
				batch.append(q)
		if batch.is_empty():
			return
		thumb_jobs += 1
		api(["scaled", 480, 360] + batch.map(func(q): return q[1]), func(d):
			thumb_jobs -= 1
			for q in batch:
				var pic: String = d.get("files", {}).get(q[1], "")
				if pic.begins_with("3d:"):
					if not model:
						model = Model.new()
						add_child(model)
					var at := pic.find(".jpg:")
					model.ask(pic.substr(at + 5), pic.substr(3, at + 1), func(done): icon_queue.append([q[0], {thumb = done}]))
				else:
					icon_queue.append([q[0], {thumb = pic}]))

func load_pic(path: String) -> Texture2D:
	# Not kept in tex_cache: there can be thousands.
	var t := load_tex(path)
	tex_cache.erase(path)
	return t

func open(target: String) -> void:
	api(["open", target])

func welcome() -> void:
	# Shown once. The Super key changing hands is the one thing nobody may be left to find out alone.
	var rows_ := [["Super", L.t("ホームとアプリを行き来。2回で、すべてのアプリ")], ["Super + F", L.t("アプリやファイルをさがす")], ["Super + S", L.t("音量や明るさ")], ["Alt + Tab", L.t("アプリの切り替え")]]
	var p := Forms.panel(self, L.t("Tile Homeへようこそ"), Vector2(1160, 640))
	for i in rows_.size():
		p.add_child(Forms.words(self, rows_[i][0], Rect2(80, 122 + i * 62, 260, 44), 28))
		p.add_child(Forms.words(self, rows_[i][1], Rect2(350, 122 + i * 62, 760, 44), 28))
	p.add_child(Forms.words(self, L.t("Superキーは、Tile Homeを使っている間だけ借りています。"), Rect2(80, 392, 1020, 40), 24))
	p.add_child(Forms.words(self, L.t("終わるとき: 設定 → Tile Home →「Tile Homeを終了する」。KDEは元どおりになります。"), Rect2(80, 436, 1020, 40), 24))
	Forms.button(self, p, Rect2(280, 520, 600, 84), L.t("はじめる"), func(): close_overlay()).grab_focus()

func power_menu() -> void:
	dialog(L.t("電源"), [[L.t("スリープ"), func(): api(["power", "suspend"]), false], [L.t("再起動"), func(): api(["power", "reboot"]), false], [L.t("電源を切る"), func(): api(["power", "shutdown"]), true], [L.t("ログアウト"), func(): api(["power", "logout"]), false], [L.t("やめる"), Callable(), false]])

func tile_menu(a: Dictionary) -> void:
	var i: int = cfg.pins.find(a.id)
	var b := []
	var ids := windows_of(a.id)
	if ids.size():
		b.append([L.t("アプリを閉じる"), close_windows.bind(ids), false])
		if a.kind == "app":
			b.append([L.t("もう一つ開く"), func(): launch(a, true), false])
	if i < 0:
		b.append([L.t("ホームに追加"), func():
			cfg.pins.append(a.id)
			pins_changed(a.id), false])
	else:
		if page == "home":
			if i > 0:
				b.append([L.t("左へ動かす"), swap_pin.bind(i, i - 1), false])
			if i < cfg.pins.size() - 1:
				b.append([L.t("右へ動かす"), swap_pin.bind(i, i + 1), false])
		b.append([L.t("ホームから外す"), func():
			cfg.pins.remove_at(i)
			pins_changed(""), true])
	b.append([L.t("やめる"), Callable(), false])
	dialog(a.name, b)

func swap_pin(i: int, j: int) -> void:
	var t = cfg.pins[i]
	cfg.pins[i] = cfg.pins[j]
	cfg.pins[j] = t
	pins_changed(t)

func reload_apps() -> void:
	# Something was installed or removed. Only what really changed is built again.
	api(["apps"], func(d):
		if not d.has("apps"):
			return
		while overlay:                  # a menu may belong to a tile
			await get_tree().create_timer(0.5).timeout
		browser = d.get("browser", browser)
		var now: Array = d.get("steam", []) + d.apps
		if JSON.stringify(now) == JSON.stringify(apps):
			return
		var pinned := func(): return JSON.stringify(cfg.pins.map(func(i): return by_id.get(i, {})))
		var was: String = pinned.call()
		apps = now
		by_id.clear()
		for a in apps:
			by_id[a.id] = a
		for w in windows:
			w.app = app_for(w.raw.cls)
		var f := get_viewport().gui_get_focus_owner()
		var id: String = f.data.get("id", "") if f is Item and f.kind in ["tile", "cell"] else ""
		var nav := navs.find(f)
		if pinned.call() != was:
			build_home()
			if page == "home":
				var to: Item = navs[nav] if nav >= 0 else tiles[0]
				for t in tiles:
					if id != "" and t.data.get("id", "") == id:
						to = t
				quiet = true
				to.grab_focus()
		else:
			mark_running()
		fill_grid()
		if page == "apps":
			await get_tree().process_frame     # the places are known one frame later
			if page == "apps" and not overlay and grid.get_child_count():
				var to: Item = grid.get_child(0)
				for c in grid.get_children():
					if c.data.id == id:
						to = c
				quiet = true
				to.grab_focus()
		elif page == "tasks":
			fill_tasks()
		elif page == "stage":
			fill_dock())

func pins_changed(id: String) -> void:
	save()
	build_home()
	for c in grid.get_children():
		c.selected = c.data.id in cfg.pins
		c.queue_redraw()
	if page == "home":
		for t in tiles:
			if t.data.get("id", "") == id:
				t.grab_focus()
				return
		tiles[0].grab_focus()

func show_overlay(n: String) -> void:
	if overlay:
		close_overlay()
	overlay_back = get_viewport().gui_get_focus_owner()
	if toast_box:
		toast_box.queue_free()
		toast_box = null
		undo = Callable()
	pages[page].focus_behavior_recursive = FOCUS_BEHAVIOR_DISABLED
	overlay = ColorRect.new()
	overlay.name = n
	overlay.color = Color(0, 0, 0, 0.6)
	overlay.set_anchors_preset(PRESET_FULL_RECT)
	add_child(overlay)
	if n == "Dialog":
		var o := overlay
		var o_id := o.get_instance_id()
		var fields := func(): return (o.find_children("*", "LineEdit", true, false) + o.find_children("*", "TextEdit", true, false)).map(func(f): return f.text)
		var was := []
		get_tree().process_frame.connect(func(): if is_instance_id_valid(o_id): was.append_array(fields.call()), CONNECT_ONE_SHOT)
		o.gui_input.connect(func(e):
			# A click beside it closes it, unless something typed would be lost.
			if e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT] and overlay == o and fields.call() == was:
				back())

func close_overlay() -> void:
	var o := overlay
	overlay = null
	remove_child(o)
	o.queue_free()
	pages[page].focus_behavior_recursive = FOCUS_BEHAVIOR_INHERITED
	quiet = true
	if is_instance_valid(overlay_back) and overlay_back.is_inside_tree():
		overlay_back.grab_focus()

func dialog(t: String, buttons: Array) -> void:
	show_overlay("Dialog")
	var wide := buttons.size() > 6
	var h := 150.0 + (ceilf(buttons.size() / 2.0) if wide else float(buttons.size())) * 104
	var p := Panel.new()
	var s := StyleBoxFlat.new()
	s.bg_color = col.bg
	s.set_corner_radius_all(32)
	p.add_theme_stylebox_override("panel", s)
	p.size = Vector2(1160 if wide else 720, h)
	p.position = (size - p.size) / 2
	overlay.add_child(p)
	var o := overlay
	o.resized.connect(func(): p.position = (o.size - p.size) / 2)
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", Item.BOLD)
	l.add_theme_font_size_override("font_size", 32)
	l.add_theme_color_override("font_color", col.text)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.position = Vector2(40, 40)
	l.size = Vector2(p.size.x - 80, 50)
	overlay.set_meta("label", l)
	overlay.set_meta("panel", p)
	p.add_child(l)
	var y := 120.0
	var first: Item
	for b in buttons:
		var i := Item.new(self, "button", b[0])
		i.danger = b[2]
		i.position = Vector2(60, y)
		i.size = Vector2(600, 84)
		if wide:
			var n := p.get_child_count() - 1
			i.position = Vector2(60 + (n % 2) * 530, 120 + n / 2 * 104)
			i.size.x = 510
		i.pressed.connect(func():
			close_overlay()
			if b[1].is_valid():
				b[1].call())
		p.add_child(i)
		if not first:
			first = i
		y += 104
	quiet = true
	first.grab_focus()

# ------------------------------------------------------------ images

func load_tex(path: String) -> Texture2D:
	if path == "":
		return null
	if tex_cache.has(path):
		return tex_cache[path]
	var im := Image.new()
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return null
	if path.ends_with(".svg"):
		if im.load_svg_from_buffer(bytes, 1.0) != OK or im.is_empty():
			return null
		var k := 256.0 / maxf(im.get_width(), im.get_height())
		im.load_svg_from_buffer(bytes, k)
	else:
		# Extensions lie sometimes, so go by the file signature.
		var err := im.load_png_from_buffer(bytes) if bytes[0] == 0x89 else (im.load_jpg_from_buffer(bytes) if bytes[0] == 0xFF else im.load_webp_from_buffer(bytes))
		if err != OK:
			return null
	im.generate_mipmaps()
	tex_cache[path] = ImageTexture.create_from_image(im)
	return tex_cache[path]

func set_icon(it: Item, a: Dictionary) -> void:
	if a.has("thumb"):
		var pic := load_pic(a.thumb)
		if pic:
			it.set_thumb(pic, it.data.kind == "video")
		return
	if a.kind == "steam":
		var im: Dictionary = a.images
		if it.kind in ["tile", "card"]:
			for k in (["library_hero"] if it.kind == "card" else []) + ["library_600x900", "library_hero", "library_header", "header", "other"]:
				var t := load_tex(im.get(k, ""))
				if t:
					it.set_cover(t)
					if k == "library_hero":
						it.logo = load_tex(im.get("logo", ""))
					break
		else:
			it.tex = load_tex(im.get("logo", im.get("header", im.get("other", ""))))
	else:
		it.tex = load_tex(a.icon)
		if it.tex and it.kind in ["tile", "card"]:
			var s: Image = it.tex.get_image()
			s.clear_mipmaps()
			s.convert(Image.FORMAT_RGBA8)
			s.resize(16, 16)
			var sum := Vector3.ZERO
			var w := 0.0
			for y in 16:
				for x in 16:
					var c := s.get_pixel(x, y)
					var k := c.a * (0.05 + c.s)
					sum += Vector3(c.r, c.g, c.b) * k
					w += k
			if w > 0:
				sum /= w
				it.tint = Color(sum.x, sum.y, sum.z)
	it.queue_redraw()

# ------------------------------------------------------------ chrome

func say(c: Control, f: Font, s: String, pos: Vector2, fs: int, k: Color) -> float:
	c.draw_string(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, k)
	return f.get_string_size(s, 0, -1, fs).x

func draw_top() -> void:
	if page == "home":
		top.draw_circle(Vector2(MARGIN + 36, 84), 38, col.accent, true, -1, true)
		var i := user.left(1).to_upper()
		var w := Item.BOLD.get_string_size(i, 0, -1, 36).x
		say(top, Item.BOLD, i, Vector2(MARGIN + 36 - w / 2, 97), 36, Color.WHITE)
		say(top, Item.REG, user, Vector2(MARGIN + 94, 94), 28, col.text)
	else:
		say(top, Item.BOLD, {settings = L.t("設定"), apps = L.t("すべてのアプリ"), tasks = L.t("開いているアプリ")}.get(page, lib[page].title() if lib.has(page) else ""), Vector2(MARGIN, 98), 40, col.text)
		top.draw_line(Vector2(MARGIN - 40, 134), Vector2(size.x - MARGIN + 40, 134), col.line, 2)
	var n := Time.get_datetime_dict_from_system()
	var clock := "%d:%02d" % [n.hour, n.minute]
	var date := L.date(n)
	var x := size.x - MARGIN - Item.BOLD.get_string_size(clock, 0, -1, 40).x
	say(top, Item.BOLD, clock, Vector2(x, 98), 40, col.text)
	x -= Item.REG.get_string_size(date, 0, -1, 24).x + 24
	say(top, Item.REG, date, Vector2(x, 94), 24, col.sub)
	if stat.is_empty():
		return
	var con: Array = stat.net.connected
	var ni := "offline" if con.is_empty() else ("wifi" if con[0].type == "wifi" else "net")
	x -= 62
	top.draw_texture_rect(Icons.tex(ni), Rect2(x, 66, 38, 38), false, col.text)
	x -= 54
	top.draw_texture_rect(Icons.tex("mute" if stat.muted else "sound"), Rect2(x, 66, 38, 38), false, col.text)
	quick_hit = Rect2(x - 14, 50, 118, 70)
	x -= 54
	top.draw_texture_rect(Icons.tex("find"), Rect2(x, 66, 38, 38), false, col.text)
	find_hit = Rect2(x - 14, 50, 58, 70)
	if cursor_on:
		x -= 72
		top.draw_circle(Vector2(x + 19, 85), 30, col.accent, true, -1, true)
		top.draw_texture_rect(Icons.tex("gamepad"), Rect2(x, 66, 38, 38), false, Color.WHITE)

func draw_hints() -> void:
	var y := size.y - 74
	hints.draw_line(Vector2(MARGIN - 40, y), Vector2(size.x - MARGIN + 40, y), col.line, 2)
	var pad := has_pad()
	var h := [[("B" if cfg.swap else "A") if pad else "Enter", L.t("決定"), act.bind("ui_accept")]]
	if page != "home":
		h.append([("A" if cfg.swap else "B") if pad else "Esc", L.t("もどる"), back])
	var f := get_viewport().gui_get_focus_owner()
	if f is Item and f.data.has("id"):
		h.append(["X", L.t("メニュー"), options])
		if windows.size() and not pad and not lib.has(page) and not (page == "tasks" and tasks_tab):
			h.append(["Ctrl + Enter", L.t("並べて開く"), func():
				ctrl_next = true
				act("ui_accept")])
	if pad and page == "home":
		h.append(["L3", L.t("カーソル"), func(): pass])
	if pad and page in ["home", "tasks"]:
		h.append(["SELECT", L.t("開いているアプリ") if page == "home" else L.t("もとの画面"), func(): cmd("tasks")])
	if page == "clips" and lib.clips.back_to != "":
		h[0][1] = L.t("貼り付け")
	elif lib.has(page) and page != "clips":
		h.append(["R3" if pad else "R", L.t("スマホに送る"), share])
		if lib[page].marks.size():
			h[1][1] = L.t("選択を外す")
		if can_peek() and not overlay:
			h.append(["START" if pad else "Space", L.t("中を見る"), peek])
	if page == "files":
		h.append(["Y" if pad else "S", L.t("名前順にする") if lib.files.newest else L.t("新しい順にする"), sort_files])
	if page in ["photos", "clips"]:
		h.append(["Y" if pad else "S", L.t("さがす"), sort_files])
	if page in ["apps", "tasks"] or lib.has(page):
		h.append(["LR" if pad else "Q / E", L.t("種類を切りかえ"), switch_tab.bind(1)])
	var x := size.x - MARGIN
	h.reverse()
	hint_hits.clear()
	for k in h:
		var right := x
		x -= Item.REG.get_string_size(k[1], 0, -1, 24).x
		say(hints, Item.REG, k[1], Vector2(x, y + 47), 24, col.text)
		var w := Item.BOLD.get_string_size(k[0], 0, -1, 20).x
		var bw := maxf(36, w + 22)
		x -= bw + 10
		var s := StyleBoxFlat.new()
		s.bg_color = col.text
		s.set_corner_radius_all(18)
		hints.draw_style_box(s, Rect2(x, y + 20, bw, 36))
		say(hints, Item.BOLD, k[0], Vector2(x + (bw - w) / 2, y + 45), 20, col.bg)
		hint_hits.append([Rect2(x - 12, y + 4, right - x + 24, 70), k[2]])
		x -= 36

func pad_ok(j: int) -> bool:
	if sandbox != "" or cursor_on or not Input.is_joy_known(j):
		return false
	# Steam mirrors every pad as a virtual one; listening to both would act twice.
	if steam_mirror(j):
		for o in Input.get_connected_joypads():
			if o != j and Input.is_joy_known(o) and not steam_mirror(o):
				return false
	return true

func steam_mirror(j: int) -> bool:
	var i := Input.get_joy_info(j)
	return int(i.get("vendor_id", 0)) == 0x28de and int(i.get("product_id", 0)) == 0x11ff

func send_pad() -> void:
	cmd("pad:%d:%d" % [int(cfg.rumble), 1 if cfg.swap else 0])

func has_pad() -> bool:
	for j in Input.get_connected_joypads():
		if sandbox == "" and Input.is_joy_known(j):
			return true
	return false

func make_sounds() -> void:
	for s in [["move", 1250.0, 0.035, 0.10], ["ok", 880.0, 0.11, 0.18], ["back", 520.0, 0.09, 0.16],
			["done", 1046.0, 0.16, 0.13], ["note", 660.0, 0.2, 0.15], ["error", 262.0, 0.24, 0.2]]:
		var data := PackedByteArray()
		var n := int(44100 * s[2])
		data.resize(n * 2)
		for i in n:
			var t := i / 44100.0
			var env := exp(-t / s[2] * 5.0) * minf(1.0, i / 60.0)
			data.encode_s16(i * 2, int(sin(TAU * s[1] * t) * env * s[3] * 32767))
		var w := AudioStreamWAV.new()
		w.format = AudioStreamWAV.FORMAT_16_BITS
		w.mix_rate = 44100
		w.data = data
		var p := AudioStreamPlayer.new()
		p.stream = w
		add_child(p)
		players[s[0]] = p

func sound(n: String) -> void:
	if active:
		cmd("buzz:" + (("push" if pad_push else "move") + pad_side if n == "move" else n))
	if cfg.sounds and active:
		players[n].play()

# ------------------------------------------------------------ self test

func shot(dir: String, n: String) -> void:
	await get_tree().create_timer(0.9).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir + "/" + n + ".png")

func foc() -> String:
	var f := get_viewport().gui_get_focus_owner()
	return "%s:%s" % [f.kind, f.title] if f is Item else str(f)

func selftest(dir: String) -> void:
	# Drives the real input path; never launches apps or touches power.
	active = true
	await shot(dir, "home")
	print("start ", foc())
	act("ui_right"); print("right ", foc())
	act("ui_down"); print("down ", foc())
	act("ui_up"); print("up ", foc())
	for i in 12: act("ui_right")
	print("end ", foc())
	await shot(dir, "home_end")
	for i in 12: act("ui_left")
	options(); print("menu ", foc())
	await shot(dir, "menu")
	act("ui_up"); act("ui_down"); print("menu-down ", foc())
	back(); print("closed ", foc())
	go("apps"); print("apps ", foc())
	await shot(dir, "apps")
	act("ui_down"); act("ui_down"); act("ui_down"); act("ui_down"); print("apps-down ", foc())
	await shot(dir, "apps_down")
	switch_tab(1); print("tab ", foc())
	await shot(dir, "hint")
	for h in hint_hits:
		if h[1] == back:
			var m := InputEventMouseButton.new()
			m.button_index = MOUSE_BUTTON_LEFT
			m.pressed = true
			m.position = h[0].get_center()
			get_viewport().push_input(m, true)
			break
	print("hint-click page=", page)
	go("settings"); print("settings ", foc())
	await shot(dir, "set0")
	for i in 5:
		act("ui_down")
		await shot(dir, "set%d" % (i + 1))
		print("cat ", foc())
	act("ui_right"); print("row ", foc())
	act("ui_down"); print("row-down ", foc())
	back(); print("back ", foc())
	back(); print("back ", foc())
	go("settings")
	for c in [[0, L.t("解像度")], [1, L.t("マイクとアプリごとの音量")], [3, L.t("新しい機器を登録する")]]:
		cats[c[0]].grab_focus()
		await get_tree().create_timer(1.5).timeout
		await shot(dir, "cat%d" % c[0])
		for r in rows.get_children():
			if r is Item and r.title == c[1]:
				r.grab_focus()
				act("ui_accept")
				break
		await get_tree().create_timer(11.0 if c[0] == 3 else 1.5).timeout
		print("sub ", subs.size(), " ", foc())
		await shot(dir, "sub%d" % c[0])
		back(); print("sub-back ", subs.size(), " ", foc())
	cats[0].grab_focus()
	await get_tree().create_timer(1.5).timeout
	if OS.get_environment("TILE_HOME_SCALE") != "":
		for keep in [false, true]:
			for r in rows.get_children():
				if r is Item and r.title == L.t("文字やボタンの大きさ"):
					print("scale now ", r.value)
					r.grab_focus()
					act("ui_accept")
					break
			for r in rows.get_children():
				if r is Item and r.title == "125%":
					r.grab_focus()
					act("ui_accept")
			await get_tree().create_timer(2.5).timeout
			print("confirm ", foc(), " ", overlay.get_meta("label").text if overlay else "none")
			await shot(dir, "confirm")
			if keep:
				act("ui_down")
				act("ui_accept")
			else:
				back()
			await get_tree().create_timer(3.0).timeout
		for r in rows.get_children():
			if r is Item and r.title == L.t("文字やボタンの大きさ"):
				print("scale kept ", r.value)
	go("home")
	navs.back().grab_focus()
	act("ui_accept"); print("power ", foc())
	await shot(dir, "power")
	back()
	cfg.dark = true
	col = Look.colors(cfg)
	redraw_all(self)
	await shot(dir, "dark")
	get_tree().quit()
