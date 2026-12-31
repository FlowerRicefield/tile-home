class_name ShellLink
extends RefCounted
# The line to backend/shell.py, which sits between Tile Home, KWin, the keys and the pads: starts it, watches it, and does what it reports.

var m: Main
var unanswered := 0           # pings that shell.py has not answered
var pipe: FileAccess
var pipe_thread: Thread
var shell_pid := 0
var shell_falls: Array = []    # when shell.py ended by itself

func _init(main: Main) -> void:
	m = main

func start_shell() -> void:
	var d := OS.execute_with_pipe("/usr/bin/python3", [m.backend.get_base_dir() + "/shell.py"])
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
	m.send_pad()
	if m.cfg.superkey:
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
	if m.closing or not pipe_thread:
		return
	pipe_thread.wait_to_finish()
	pipe_thread = null
	pipe = null
	OS.is_process_running(shell_pid)    # clears the finished process away
	m.cursor_on = false
	m.hints.queue_redraw()
	m.top.queue_redraw()
	var now := Time.get_ticks_msec()
	shell_falls = shell_falls.filter(func(t): return now - t < 60000)
	shell_falls.append(now)
	unanswered = 0
	var hopeless := shell_falls.size() > 5
	if shell_falls.size() == 6:
		push_error("shell.py keeps ending; see ~/.cache/tile-home/shell.log")
		m.api(["super-back"])           # better KDE's Super key than none
		m.toast(L.t("ショートカットが使えません。直し続けています"), "error")
	await m.get_tree().create_timer(20.0 if hopeless else 0.5).timeout
	if m.closing or pipe:
		return
	start_shell()
	cmd("open:" + m.opened)
	cmd("where:" + m.page)

func cmd(c: String) -> void:
	if pipe:
		pipe.store_line(c)

func on_shell(e: Dictionary) -> void:
	if OS.get_environment("TILE_HOME_LOG") != "":
		print(JSON.stringify(e), " page=", m.page)
	match e.ev:
		"pong":
			unanswered = 0
		"ping":
			cmd("pong")
		"health":
			if m.settings.health_cb.is_valid():
				m.settings.health_cb.call(e)
		"apps":
			m.reload_apps()
		"status":
			e.erase("ev")
			var was = m.stat.get("muted")
			m.stat.merge(e, true)
			if e.has("windows"):
				m.set_windows(e.windows)
			m.top.queue_redraw()
			if m.page == "stage" and was != m.stat.get("muted"):
				m.stage.fill_dock()          # only then: an app name in the bar may be being dragged
		"all":
			# Super twice: all apps, wherever that was.
			m.all_at = Time.get_ticks_msec()
			if m.page == "stage":
				m.stage.leave_stage(false)
			if m.page != "apps" or m.overlay:
				m.go("apps")
		"stage":
			# The first of two presses may have started an app on its way back.
			if m.page == "apps" and Time.get_ticks_msec() - m.all_at < 800:
				return
			m.last_page = ""
			var a := m.app_for(e.cls)
			if m.page != "stage":
				if m.overlay:
					m.close_overlay()
				m.stage.set_card(a, e.title)
				m.go("stage")
				m.stage.card_rect(m.stage.stage_rect())
			elif m.stage.stage_app != a or m.stage.stage_app.is_empty():
				m.stage.set_card(a, e.title)
				m.stage.card_rect(m.stage.stage_rect())
			m.stage.stage_id = e.id
			m.stage.stage_title = e.title
			m.recent.erase(e.id)
			m.recent.push_front(e.id)
			m.bigs[e.id] = e.big
			if m.stage.want_split:
				m.stage.want_split = false
				if m.stage.split.is_empty():
					cmd("split")
			m.stage.card.sub = ""
			m.stage.card.queue_redraw()
			m.stage.sync_split()
			m.stage.stage_full = e.full
			if not m.active:
				m.idle_rate()
			m.stage.tell("<", m.stage.now_rect(), m.stage.FLY)
			m.stage.fill_dock()
			m.refresh_windows()
		"layout":
			var was := m.stage.split
			m.stage.split = e if e.ids.size() else {}
			if bool(e.get("dividing", false)) != m.stage.dividing:
				# The line between two apps (osd.qml) is being dragged: the effect must not animate each step.
				m.stage.dividing = not m.stage.dividing
				if m.stage.dividing:
					m.stage.caption(" |")
				else:
					m.get_tree().create_timer(0.3).timeout.connect(func():
						if m.page == "stage" and not m.stage.dividing:
							m.stage.tell("<", m.stage.now_rect(), m.stage.FLY))
			if m.page == "stage":
				m.stage.sync_split(was)
				m.stage.fill_dock()
			elif m.stage.split.is_empty():
				m.stage.drop_pair()
		"cursor":
			m.cursor_on = e.on
			m.hints.queue_redraw()
			m.top.queue_redraw()
			if m.page == "stage":
				m.stage.fill_dock()
		"tasks":
			# Select: the open apps; pressed again, back to where it was pressed.
			var here: Array = m.windows.map(func(w): return w.id)
			if m.page == "tasks":
				if m.task_back in here:
					m.switch_to(m.task_back)
				else:
					m.go("home")
			else:
				var last := m.recent.filter(func(r): return r in here)
				var in_app := m.page == "stage" and m.stage.stage_id != ""
				m.task_back = m.stage.stage_id if in_app else ""
				m.task_focus = last[1] if in_app and last.size() > 1 else (last[0] if last.size() else "")
				if m.page == "stage":
					m.stage.leave_stage(false)
				m.go("tasks")
				m.task_focus = ""
		"page":
			if m.page == e.page and m.active:
				if m.page == "clips" and m.lib.clips.back_to != "":
					m.lib.clips.set_words("")
					m.back()
				else:
					m.close_page()
					m.go("home")
			else:
				if e.page == "clips" and m.lib.has("clips"):
					m.lib.clips.back_to = m.stage.stage_id if m.page == "stage" else ""
				if m.page == "stage":
					m.stage.leave_stage(false)
				m.go(e.page)
		"tile":
			m.home.open_tile(int(e.n) - 1)
		"settings":
			if m.page == "stage":
				m.stage.leave_stage(false)
			m.settings.cat = 1
			m.go("settings")
		"home":
			if m.page == "stage":
				m.stage.leave_stage(e.get("closed", false))
			m.take_in()
		"chosen":
			# Tile Home got the focus while an app shows: Alt+Tab, or only a click on the bar.
			if m.page == "stage" and m.opened != "" and Time.get_ticks_msec() - m.clicked_at > 500:
				m.chosen_from = {id = m.stage.stage_id, at = Time.get_ticks_msec()}
				cmd("page:" + m.opened)
		"again":
			m.home_key()
		"found":
			m.found(e)
		"cfg":
			if e.set.size():
				m.settings.apply(e.set)
				m.settings.show_again()
			cmd("cfg:%d:%s" % [int(e.n), JSON.stringify(m.cfg)])
		"drive":
			m.lib.files.on_drive(e)
		"toast":
			m.toast(e.text, "error")
		"list":
			m.refresh_windows()
		"desktop":
			m.go("home")
