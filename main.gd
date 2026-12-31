class_name Main
extends Control
# Tile Home: a console-style home screen for the Linux desktop.

const BALL := 15.0          # radius of the frame as a ball in flight
const ROLL_SHRINK := 0.03   # seconds to become a ball, in the step by step style
const ROLL_TIME := 0.06     # seconds to cross over
const TABS := [["すべて", []], ["ゲーム", ["Game"]], ["インターネット", ["Network"]], ["音楽・映像・画像", ["AudioVideo", "Audio", "Video", "Graphics"]], ["仕事・文書", ["Office", "Education", "TextEditor"]], ["開発", ["Development"]], ["ツール・設定", ["Utility", "System", "Settings"]]]
const MARGIN := 120.0

var col := {}                 # Look.colors
var active := true
var cfg := {dark = false, night = "", night_on = false, sounds = true, swap = false, rumble = 60, superkey = true, blur = 40, theme = "standard", accent = "blue", lang = "", phone = "", phones = 0, pins = []}
var cfg_path := ""
var first_run := false
var polling := false
var chosen_from := {id = "", at = -100000}     # the app that Alt+Tab, as it seemed, went to a page from
var arrived := {}             # {files, back}: dropped by an app that is just making room
var backend := ""
var apps := []
var by_id := {}
var user := ""
var stat := {}
var page := "home"
var pages := {}
var overlay: Control
var overlay_back: Control
var last_focus := {}
var top: Control
var hints: Control
var tab := 0
var tab_items: Array[Item] = []
var grid: GridContainer
var grid_scroll: Glide
var icon_queue := []
var tex_cache := {}
var ctrl := false            # Ctrl was held for the current press
var ctrl_next := false
var recent := []             # window ids, last used first
var bigs := {}               # windows covering the whole screen
var opened := ""              # "files" or "photos" once visited: listed in Alt+Tab until left with "back"
var last_page := ""           # the same, while it was used after any app
var all_at := -10000          # Super pressed twice, ms
var clicked_at := -10000      # last mouse press on Tile Home itself, ms
var shift := false             # the last press was with Shift
var banding := false           # files are being chosen with a rectangle
var own_session := OS.get_environment("TILE_HOME_SESSION") != ""     # chosen on the login screen: no Plasma desktop behind (session/)
var browser := ""              # desktop file of the default browser
var closing := false
var pad_dir := Vector2i.ZERO
var pad_t := 0.0
var players := {}
var quiet := true
var pad_side := ""          # "<" or ">": the hand that should feel the current move
var idle_n := 0
var halo_last := {}         # where the selection frame was last seen (item.gd)
var by_pointer := false      # the focus is moving because the mouse passed over something
var tasks_tab := 0           # 0: apps with a window, 1: apps without one
var task_tabs: Array[Item] = []
var behind := []             # apps running without a window
var pad_push := false       # the move comes from a button (d-pad, LB/RB), not the stick
var cursor_on := false       # the pad is driving the mouse pointer (backend/pad.py)
var task_focus := ""         # window to select when the open-apps page appears
var task_back := ""          # app to return to when Select is pressed again
var sandbox := ""
var test: RefCounted          # selftest.gd, kept while it runs
var settings := Settings.new(self)
var link := ShellLink.new(self)
var home := Home.new(self)
var stage := Stage.new(self)
var lib := {}                # page name -> Library
var thumb_queue := []        # [item, path] waiting for a thumbnail
var thumb_jobs := 0
var model: Model              # draws the thumbnails of 3D files
var came_from := ""          # page to return to when a file's app is closed
var toast_box: Control
var quick_hit := Rect2()
var find_hit := Rect2()
var hint_hits := []
var windows := []             # open windows, each with its matching app
var tasks: GridContainer
var tasks_scroll: Glide
var tasks_empty: Label
var active_at := 0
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
	get_window().files_dropped.connect(dropped)
	api(["apps"], func(d):
		apps = d.get("steam", []) + d.get("apps", [])
		user = d.get("user", "")
		browser = d.get("browser", "")
		for a in apps:
			by_id[a.id] = a
		for w in windows:                # after a crash apps are open already, and may be listed first
			w.app = app_for(w.raw.cls)
		if cfg.pins.is_empty():
			home.reset_pins()
		home.build_home()
		build_apps()
		build_tasks()
		for k in ["files", "photos"]:
			lib[k] = Library.new(self, k == "photos", pages[k])
			add_child(lib[k])
		lib.clips = Clips.new(self, pages.clips)
		add_child(lib.clips)
		stage.build_stage()
		link.start_shell()
		settings.build_settings()
		home.tiles[0].grab_focus()
		top.queue_redraw()
		var shot := OS.get_environment("TILE_HOME_SHOT")
		if shot != "":
			# Not in the installed version (export_presets.cfg).
			if ResourceLoader.exists("res://selftest.gd"):
				test = load("res://selftest.gd").new(self)
				test.selftest(shot)
		var run := OS.get_environment("TILE_HOME_RUN")
		if by_id.has(run):
			launch(by_id[run])
		elif first_run and shot == "":
			welcome())
	poll()
	var t := Timer.new()
	t.wait_time = 5
	t.timeout.connect(func():
		if not link.pipe:
			poll()
		if active:
			top.queue_redraw()          # the clock
		settings.night_tick()
		link.watch_shell()
		if page == "stage" and stage.dock:
			stage.dock.queue_redraw())
	add_child(t)
	t.start()

func _exit_tree() -> void:
	closing = true
	if link.pipe_thread:
		link.cmd("quit")
		link.pipe_thread.wait_to_finish()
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
	if link.pipe:
		link.cmd("status")            # answered by a "status" event, which also comes whenever something changes
	elif active and not polling:     # without shell.py: one that takes long must not pile up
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
			if link.pipe:
				link.cmd("guide")         # shell.py counts the presses and knows what is in front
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
	elif e is InputEventMouseButton and not e.pressed and e.button_index == MOUSE_BUTTON_LEFT and stage.pill_drag.size():
		var dx: float = e.position.x - stage.pill_drag[1]
		if not stage.split.is_empty() and absf(dx) > 70 and (dx > 0) == (stage.split.ids.find(stage.pill_drag[0]) == 0):
			link.cmd("swap")
		stage.pill_drag = []
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_XBUTTON1:
		back()
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and not overlay and hint_at(e.position).is_valid():
		get_viewport().set_input_as_handled()
		hint_at(e.position).call()
	elif e is InputEventMouseButton and e.pressed and page == "home" and not overlay:
		if e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT] and home.last_tile:
			home.wheel_tiles((1.0 if e.button_index in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_RIGHT] else -1.0) * (e.factor if e.factor > 0 else 1.0))
			get_viewport().set_input_as_handled()
	elif e is InputEventPanGesture and page == "home" and not overlay and home.last_tile:
		home.wheel_tiles(e.delta.x if absf(e.delta.x) > absf(e.delta.y) else e.delta.y)
		get_viewport().set_input_as_handled()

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
		return link.cmd.bind("quick")
	if top.visible and find_hit.has_point(p):
		return link.cmd.bind("find")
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
		link.cmd("buzz:edge" + pad_side)
	pad_side = ""

func back() -> void:
	if page == "stage":
		stage.leave_stage()
	elif overlay:
		sound("back")
		var cancel: Callable = overlay.get_meta("cancel", Callable())
		close_overlay()
		if cancel.is_valid():
			cancel.call()
	elif page == "settings" and settings.subs.size():
		sound("back")
		settings.close_sub()
	elif page == "settings" and not get_viewport().gui_get_focus_owner() in settings.cats:
		sound("back")
		settings.cats[settings.cat].grab_focus()
	elif lib.has(page) and lib[page].up():
		sound("back")
	elif page != "home":
		sound("back")
		close_page()
		go("home")

func dropped(files: PackedStringArray) -> void:
	# Dragged here from an app: onto the bar below it, or onto an open folder or pocket.
	var found := Array(files).filter(func(f): return FileAccess.file_exists(f) or DirAccess.dir_exists_absolute(f))
	var urls := Array(files).filter(func(f): return f.contains(":") and not f in found and not f.begins_with("/"))
	if not lib.has("files") or found.is_empty() and urls.is_empty():
		return
	var from := ""
	if lib.has(page) and not overlay and chosen_from.id != "" and Time.get_ticks_msec() - chosen_from.at < 10000 and clicked_at < chosen_from.at:
		from = chosen_from.id         # it was no Alt+Tab but the start of this
	elif page == "stage":
		from = stage.stage_id
	if urls.is_empty():
		take_drop(found, from, false)
		return
	# A browser hands over only the address of a picture.
	var here := page
	report(L.t("保存しています…"), "busy")
	api(["files", "fetch", JSON.stringify({urls = urls})], func(d):
		found.append_array(d.get("paths", []))
		if found.is_empty():
			report(d.get("error", L.t("うまくいきませんでした。もう一度試してください")), "error")
		elif page != here or overlay or here == "stage" and stage.stage_id != from:
			report(L.t("「ダウンロード」に保存しました"))      # busy with something else by now
		else:
			if int(d.get("failed", 0)) > 0:
				report(L.t("（%d個はできませんでした）") % d.failed, "note")
			take_drop(found, from, true))

func take_drop(found: Array, from: String, saved: bool) -> void:
	if page == "stage" and from != "":
		arrived = {files = found, from = {back = from, saved = saved}}
		link.cmd("home")              # answered by "home", and then:
	elif overlay:
		return
	elif from == "" and page == "files" and lib.files.path != Library.POCKETS and (not saved or lib.files.in_pocket(lib.files.path)):
		lib.files.arrive(found)
	else:
		# Never copy into whatever folder happens to be open.
		lib.files.choose_pocket(found, {back = from, saved = saved})

func report(t: String, sort := "done") -> void:
	# Where it can be seen: above the app in front, or on the page.
	if page == "stage":
		link.cmd("tell:" + t)
	else:
		toast(t, sort)

func take_in() -> void:
	if arrived.size():
		var a := arrived
		arrived = {}
		lib.files.choose_pocket(a.files, a.from)

func close_page() -> void:
	if page == opened:
		opened = ""
		link.cmd("open:")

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
		home.last_tile = it
		for n in home.navs:
			n.focus_neighbor_top = n.get_path_to(it)
		home.scroll_row(it)
	elif it.kind == "nav":
		home.last_nav = it
		for t in home.tiles:
			t.focus_neighbor_bottom = t.get_path_to(it)
	elif it.kind == "task":
		ensure(tasks_scroll, it)
	elif it.kind == "file":
		lib[page].focused(it)
	elif it.kind == "cell":
		ensure(grid_scroll, it)
	elif it.kind == "cat":
		if settings.cats.find(it) != settings.cat:
			settings.show_cat(settings.cats.find(it))
	elif it.kind == "row":
		ensure(settings.rows_scroll, it)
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

# ------------------------------------------------------------ pages

func go(p: String) -> void:
	if overlay:
		close_overlay()
	if stage.stage_tween:
		stage.stage_tween.kill()
	if page == "files" and p != "files":
		lib.files.stop_looking()          # listed anew on coming back
	if page == "clips" and p != "clips":
		lib.clips.back_to = ""
	page = p
	if OS.get_environment("TILE_HOME_LOG") != "":
		print("PAGE ", p)
	if p in ["files", "photos"]:
		opened = p
		last_page = p
		link.cmd("open:" + p)
	if p != "stage":
		stage.caption("")
	link.cmd("where:" + p)
	if p == "home":
		home.show_now()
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
		settings.show_cat(settings.cat)
		settings.cats[settings.cat].grab_focus()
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
	elif home.tiles.size():
		home.tiles[0].grab_focus()

func clear(c: Node) -> void:
	for x in c.get_children():
		c.remove_child(x)
		x.queue_free()

func layout() -> void:
	queue_redraw()
	if page == "stage" and stage.card:
		stage.card_rect(stage.stage_rect())
		stage.fill_dock()
	if home.row:
		home.row.position.y = size.y * 0.29
		var w := 200.0
		var x := (size.x - w * home.navs.size()) / 2
		for n in home.navs:
			n.size = Vector2(w, 156)
			n.position = Vector2(x, size.y * 0.735)
			x += w

func make_scroll(parent: Control, l: float, t: float, r: float, b: float) -> Glide:
	var s := Glide.new()
	s.shutter = stage.shutter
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
		it.options.connect(home.tile_menu.bind(a))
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
	if link.pipe:
		link.cmd("status")
	else:
		api(["windows"], func(d): set_windows(d.get("windows", [])))

func set_windows(list: Array) -> void:
	var changed := JSON.stringify(list) != JSON.stringify(windows.map(func(w): return w.raw))
	if not changed:
		return
	windows = []
	for w in list:
		windows.append({raw = w, id = w.id, title = w.title, app = app_for(w.cls)})
	if page == "home":
		home.show_now()
	home.mark_running()
	if page == "tasks" and not overlay:
		fill_tasks()
	elif page == "stage":
		stage.fill_dock()

func found(e: Dictionary) -> void:
	# Something was chosen in the search bar (find.qml), over an app or over one of our pages.
	if overlay:
		close_overlay()
	var a: Dictionary = by_id.get(browser if e.what == "web" else e.id, {})
	if e.what == "file":
		if e.where or e.kind == "folder":
			if e.front:
				link.cmd("home")
			if page == "stage":
				stage.leave_stage(false)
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
		if not stage.stage_id in ids:
			link.cmd("activate:" + ids[0])
		return
	if e.front or page == "stage":
		await go_home()
	launch(a, false, url)

func go_home() -> void:
	link.cmd("home")
	if page == "stage":
		stage.leave_stage(false)
	await get_tree().create_timer(stage.FLY).timeout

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
				stage.open_beside(w.app, w.title, id)
				return
			stage.open_stage(w.app, w.title, id)
			stage.stage_id = id
			# The window joins while the card is still growing; a pair waits for its places.
			var wait := 0.05 if stage.split.is_empty() else 0.2
			await get_tree().create_timer(wait).timeout
			if page == "stage" and stage.stage_id == id:
				stage.tell(">", stage.card.get_global_rect(), stage.FLY - wait)
				await get_tree().process_frame
				link.cmd("activate:" + id)
			return

func close_windows(ids: Array) -> void:
	sound("back")
	# The shell reports each window that really closes ("list" event).
	for id in ids:
		link.cmd("close:" + id)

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
		stage.open_beside(a, a.name, "")
		return
	stage.open_stage(a, a.name)
	var n := stage.stage_n
	if a.kind == "steam":
		api(["launch-steam", a.appid])
	elif url != "":
		open(url)
	else:
		api(["launch", a.path])
	await get_tree().create_timer(1.2).timeout
	if n == stage.stage_n and stage.stage_id == "" and page == "stage":
		stage.card.sub = L.t("開いています…")
		stage.card.queue_redraw()
	await get_tree().create_timer(60.0 if a.kind == "steam" else 15.0).timeout
	if n == stage.stage_n and stage.stage_id == "" and page == "stage":
		stage.leave_stage()

func home_key() -> void:
	# Super, or the home button of a pad, while Tile Home is in front: home, and from there back to
	# what was used last. Pressed twice: all apps (shell.py).
	if page == "stage":
		stage.leave_stage(false)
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

func idle_rate() -> void:
	# Behind an app there is little to draw, but let a running animation finish smoothly.
	OS.low_processor_usage_mode_sleep_usec = 6900
	idle_n += 1
	var n := idle_n
	await get_tree().create_timer(0.5).timeout
	if n == idle_n and not active and not stage.dividing:
		OS.low_processor_usage_mode_sleep_usec = 30000 if page == "stage" and not stage.stage_full else 100000

func open_file(e: Dictionary) -> void:
	var from := page
	var icon: String = lib.files.icons.get(e.kind, "")
	var f := get_viewport().gui_get_focus_owner()
	var pic: Texture2D = f.thumb if f is Item and f.kind == "file" else null
	stage.open_stage({id = "file", name = e.name, kind = "app", icon = icon}, e.name)
	if pic:
		stage.card.set_cover(pic)
	came_from = from
	var n := stage.stage_n
	var opener := []
	api(["open-file", e.id], func(d): opener.append(d.get("app", "")))
	await get_tree().create_timer(1.4).timeout
	if n != stage.stage_n or stage.stage_id != "" or page != "stage":
		return
	stage.card.sub = L.t("開いています…")
	stage.card.queue_redraw()
	# An app that was already open shows the file there without coming forward itself.
	var ids := windows_of(opener[0]) if opener.size() else []
	if ids.size():
		link.cmd("activate:" + ids[0])
	await get_tree().create_timer(12.0).timeout
	if n == stage.stage_n and stage.stage_id == "" and page == "stage":
		stage.leave_stage()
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
		var nav := home.navs.find(f)
		if pinned.call() != was:
			home.build_home()
			if page == "home":
				var to: Item = home.navs[nav] if nav >= 0 else home.tiles[0]
				for t in home.tiles:
					if id != "" and t.data.get("id", "") == id:
						to = t
				quiet = true
				to.grab_focus()
		else:
			if page == "home":
				home.show_now()
			home.mark_running()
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
			stage.fill_dock())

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
		h.append(["SELECT", L.t("開いているアプリ") if page == "home" else L.t("もとの画面"), func(): link.cmd("tasks")])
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
	link.cmd("pad:%d:%d" % [int(cfg.rumble), 1 if cfg.swap else 0])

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
		link.cmd("buzz:" + (("push" if pad_push else "move") + pad_side if n == "move" else n))
	if cfg.sounds and active:
		players[n].play()
