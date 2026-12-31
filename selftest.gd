extends RefCounted
# Walks through the pages by itself and saves pictures:  TILE_HOME_SHOT=/folder tile-home. Not part of the installed version.

var m: Main

func _init(main: Main) -> void:
	m = main

func shot(dir: String, n: String) -> void:
	await m.get_tree().create_timer(0.9).timeout
	await RenderingServer.frame_post_draw
	m.get_viewport().get_texture().get_image().save_png(dir + "/" + n + ".png")

func foc() -> String:
	var f := m.get_viewport().gui_get_focus_owner()
	return "%s:%s" % [f.kind, f.title] if f is Item else str(f)

func selftest(dir: String) -> void:
	# Drives the real input path; never launches apps or touches power.
	m.active = true
	await shot(dir, "home")
	print("start ", foc())
	m.act("ui_right"); print("right ", foc())
	m.act("ui_down"); print("down ", foc())
	m.act("ui_up"); print("up ", foc())
	for i in 12: m.act("ui_right")
	print("end ", foc())
	await shot(dir, "home_end")
	for i in 12: m.act("ui_left")
	m.options(); print("menu ", foc())
	await shot(dir, "menu")
	m.act("ui_up"); m.act("ui_down"); print("menu-down ", foc())
	m.back(); print("closed ", foc())
	m.go("apps"); print("apps ", foc())
	await shot(dir, "apps")
	m.act("ui_down"); m.act("ui_down"); m.act("ui_down"); m.act("ui_down"); print("apps-down ", foc())
	await shot(dir, "apps_down")
	m.switch_tab(1); print("tab ", foc())
	await shot(dir, "hint")
	for h in m.hint_hits:
		if h[1] == m.back:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = true
			click.position = h[0].get_center()
			m.get_viewport().push_input(click, true)
			break
	print("hint-click page=", m.page)
	m.go("settings"); print("settings ", foc())
	await shot(dir, "set0")
	for i in 5:
		m.act("ui_down")
		await shot(dir, "set%d" % (i + 1))
		print("cat ", foc())
	m.act("ui_right"); print("row ", foc())
	m.act("ui_down"); print("row-down ", foc())
	m.back(); print("back ", foc())
	m.back(); print("back ", foc())
	m.go("settings")
	for c in [[0, L.t("解像度")], [1, L.t("マイクとアプリごとの音量")], [3, L.t("新しい機器を登録する")]]:
		m.settings.cats[c[0]].grab_focus()
		await m.get_tree().create_timer(1.5).timeout
		await shot(dir, "cat%d" % c[0])
		for r in m.settings.rows.get_children():
			if r is Item and r.title == c[1]:
				r.grab_focus()
				m.act("ui_accept")
				break
		await m.get_tree().create_timer(11.0 if c[0] == 3 else 1.5).timeout
		print("sub ", m.settings.subs.size(), " ", foc())
		await shot(dir, "sub%d" % c[0])
		m.back(); print("sub-back ", m.settings.subs.size(), " ", foc())
	m.settings.cats[0].grab_focus()
	await m.get_tree().create_timer(1.5).timeout
	if OS.get_environment("TILE_HOME_SCALE") != "":
		for keep in [false, true]:
			for r in m.settings.rows.get_children():
				if r is Item and r.title == L.t("文字やボタンの大きさ"):
					print("scale now ", r.value)
					r.grab_focus()
					m.act("ui_accept")
					break
			for r in m.settings.rows.get_children():
				if r is Item and r.title == "125%":
					r.grab_focus()
					m.act("ui_accept")
			await m.get_tree().create_timer(2.5).timeout
			print("confirm ", foc(), " ", m.overlay.get_meta("label").text if m.overlay else "none")
			await shot(dir, "confirm")
			if keep:
				m.act("ui_down")
				m.act("ui_accept")
			else:
				m.back()
			await m.get_tree().create_timer(3.0).timeout
		for r in m.settings.rows.get_children():
			if r is Item and r.title == L.t("文字やボタンの大きさ"):
				print("scale kept ", r.value)
	m.go("home")
	m.home.navs.back().grab_focus()
	m.act("ui_accept"); print("power ", foc())
	await shot(dir, "power")
	m.back()
	m.cfg.dark = true
	m.col = Look.colors(m.cfg)
	m.settings.redraw_all(m)
	await shot(dir, "dark")
	m.get_tree().quit()
