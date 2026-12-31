class_name Settings
extends RefCounted
# The settings page: categories on the left, their rows on the right, and detail pages one level deeper.

var m: Main
const CATS := [["画面", "display"], ["音", "sound"], ["ネットワーク", "net"], ["Bluetooth", "bluetooth"], ["見た目", "look"], ["コントローラー", "gamepad"], ["キーボード", "keyboard"], ["Tile Home", "home"], ["本体の情報", "info"]]
const KEYS := [["Super", "ホーム（ホームではさっきのアプリにもどる）"], ["Super を2回", "すべてのアプリ"], ["Super + F", "アプリ・ファイル・ウェブをさがす、Hermesに聞く"], ["Super + Tab", "開いているアプリ"], ["Super + 1〜9", "その番目のタイルを開く"], 
	["Super + E", "ファイル"], ["Super + P", "ギャラリー"], ["Super + V", "クリップボード（選ぶとその場に貼り付け）"], ["Alt + 1〜3", "入力中に出た候補を貼り付け"], ["Super + I", "設定"], ["Super + S", "クイック設定"], 
	["Super + Space", "拡大 / 元に戻す"], ["Super + W", "2つ並べる / 1つに戻す"], ["Super + ← →", "その側に並べる"], ["Super + Shift + ← →", "2つの幅を変える"], ["Super + ↑", "最大化 / 元に戻す"], ["Super + ↓", "小さくする / ホーム"],
	["Alt + W", "ホームにもどる"], ["Alt + Q", "使っているアプリを閉じる"], ["Alt + Tab", "アプリの切り替え（そのままQで閉じる）"], ["Super + L", "画面ロック"], ["Super + Shift + S", "スクリーンショット"]]
const ROT := {none = "標準", right = "右に回転", inverted = "上下逆", left = "左に回転"}
const NIGHT := "19:00-06:00"
const TUNED := ["dark", "night", "theme", "accent", "blur", "sounds", "rumble", "swap"]      # OURS in backend/tune.py
var health_cb := Callable()
var health_n := 0
var cats: Array[Item] = []
var cat := 0
var rows: VBoxContainer
var rows_scroll: Glide
var pending := {}
var subs := []                # open detail pages: [title, builder]
var gen := 0                  # bumps when the rows are rebuilt; stale replies are dropped

func _init(main: Main) -> void:
	m = main

func build_settings() -> void:
	var v := VBoxContainer.new()
	v.position = Vector2(m.MARGIN - 20, 170)
	v.add_theme_constant_override("separation", 4)
	m.pages.settings.add_child(v)
	for i in CATS.size():
		var c := Item.new(m, "cat", L.t(CATS[i][0]), CATS[i][1])
		c.custom_minimum_size = Vector2(420, 82)
		c.pressed.connect(enter_rows)
		v.add_child(c)
		cats.append(c)
	rows_scroll = m.make_scroll(m.pages.settings, 580, 146, m.MARGIN - 40, 100)
	rows = VBoxContainer.new()
	rows.add_theme_constant_override("separation", 18)
	m.pad_box(rows_scroll, rows)

func new_rows() -> int:
	gen += 1
	m.clear(rows)
	rows_scroll.scroll_vertical = 0
	return gen

# Detail pages replace the right-hand rows; "back" returns one level.
func open_sub(t: String, build: Callable) -> void:
	subs.append([t, build])
	show_sub()

func show_sub() -> void:
	m.quiet = true
	cats[cat].grab_focus()
	new_rows()
	head(subs.back()[0])
	subs.back()[1].call()
	enter_rows()

func close_sub() -> void:
	subs.pop_back()
	if subs.is_empty():
		show_cat(cat)
		m.quiet = true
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
			m.api(["brightness"], func(d): upd(b, d.get("brightness")))
			display_rows()
		1:
			var v := add_row(L.t("音量"), "slider", m.stat.get("volume", 0))
			v.adjusted.connect(func(x): later("vol", ["set-volume", x]))
			var mute := add_row(L.t("音を消す"), "toggle", m.stat.get("muted", false))
			mute.pressed.connect(func():
				upd(mute, not mute.value)
				m.api(["toggle-mute"], func(_d): m.poll()))
			head(L.t("音の出力先"))
			var g1 := gen
			m.api(["audio"], func(d):
				if g1 != gen: return
				upd(v, d.get("volume"))
				upd(mute, d.get("muted"))
				var sinks := []
				for s in d.get("sinks", []):
					var r := add_row(s.description, "radio")
					r.selected = s["default"]
					sinks.append(r)
					r.pressed.connect(func():
						m.api(["set-sink", s.name])
						for q in sinks:
							q.selected = q == r
							q.queue_redraw())
				add_row(L.t("マイクとアプリごとの音量"), "link").pressed.connect(open_sub.bind(L.t("マイクとアプリごとの音量"), sound_detail)))
		2:
			var g := gen
			m.api(["net-detail"], func(d):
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
						m.api(["wifi", "on" if w.value else "off"])))
		3:
			var g := gen
			m.api(["bluetooth"], func(d):
				if g != gen: return
				if not d.get("available"):
					add_row("Bluetooth", "value", L.t("使えません"))
					return
				var p := add_row("Bluetooth", "toggle", d.powered)
				p.pressed.connect(func():
					upd(p, not p.value)
					m.api(["bt-power", "on" if p.value else "off"]))
				head(L.t("登録済みの機器"))
				for x in d.devices:
					var r := add_row(x.name, "toggle", x.connected)
					r.data = {id = x.mac}
					r.options.connect(func(): m.dialog(x.name, [[L.t("登録を消す"), func():
						m.api(["bt-remove", x.mac], func(_d): if m.page == "settings" and cat == 3 and subs.is_empty(): show_cat(3)), true], [L.t("やめる"), Callable(), false]]))
					r.pressed.connect(func():
						upd(r, not r.value)
						m.api(["bt-connect" if r.value else "bt-disconnect", x.mac]))
				if d.devices.is_empty():
					add_row(L.t("まだありません"), "")
				add_row(L.t("新しい機器を登録する"), "link").pressed.connect(open_sub.bind(L.t("新しい機器を登録する"), bt_detail)))
		4:
			dark_row()
			night_row()
			look_rows()
			var mb := add_row(L.t("動きのぼかし"), "slider", m.cfg.blur, L.t("アプリを開いたり戻ったりするときの残像。0%で使いません"))
			mb.adjusted.connect(func(v):
				m.cfg.blur = v
				m.save())
		5:
			var s := add_row(L.t("右のボタンで決定する"), "toggle", m.cfg.swap, L.t("任天堂のコントローラーと同じ配置にします"))
			s.pressed.connect(func():
				m.cfg.swap = not m.cfg.swap
				upd(s, m.cfg.swap)
				m.save()
				m.send_pad()
				m.hints.queue_redraw())
			var b := add_row(L.t("コントローラーの振動"), "slider", m.cfg.rumble, L.t("0%にすると振動しません"))
			b.adjusted.connect(func(v):
				m.cfg.rumble = v
				m.save()
				m.send_pad()
				m.link.cmd("buzz:ok"))
			add_row(L.t("カーソル操作"), "value", L.t("左スティックを押し込むと切り替え"))
		6:
			for r in KEYS:
				add_row(L.t(r[0]), "value", L.t(r[1]))
		7:
			sound_row()
			var u := add_row(L.t("SuperキーをTile Homeで使う"), "toggle", m.cfg.superkey, L.t("オフにするとKDEのショートカットに戻ります"))
			u.pressed.connect(func():
				m.cfg.superkey = not m.cfg.superkey
				upd(u, m.cfg.superkey)
				m.save()
				m.link.cmd("super:%d" % int(m.cfg.superkey)))
			var path := OS.get_environment("HOME") + "/.config/autostart/tile-home.desktop"
			var a := add_row(L.t("ログインしたら自動で開く"), "toggle", FileAccess.file_exists(path)) if not m.own_session else null
			if a: a.pressed.connect(func():
				if a.value:
					DirAccess.remove_absolute(path)
				else:
					DirAccess.make_dir_recursive_absolute(path.get_base_dir())
					DirAccess.copy_absolute(OS.get_environment("HOME") + "/.local/share/applications/tile-home.desktop", path)
				upd(a, FileAccess.file_exists(path)))
			var r := add_row(L.t("タイルを最初の並びに戻す"), "link")
			r.pressed.connect(func(): m.dialog(L.t("タイルを最初の並びに戻します"), [[L.t("やめる"), Callable(), false], [L.t("戻す"), func():
				m.home.reset_pins()
				m.home.build_home()
				m.fill_grid(), true]]))
			add_row("Language / 言語", "choice", {ja = "日本語", en = "English"}.get(m.cfg.lang, L.t("パソコンの設定に合わせる"))).pressed.connect(open_sub.bind("Language / 言語", func():
				for k in [["", L.t("パソコンの設定に合わせる")], ["ja", "日本語"], ["en", "English"]]:
					var o := add_row(k[1], "radio")
					o.selected = k[0] == m.cfg.lang
					o.pressed.connect(func():
						if k[0] == m.cfg.lang:
							return
						m.cfg.lang = k[0]
						m.save()
						# Starting again is the simple way to say everything anew. Open apps stay.
						if OS.get_environment("TILE_HOME_GUARD") != "":
							m.get_tree().quit(75)      # bin/tile-home opens it again
							return
						OS.set_restart_on_exit(true, OS.get_cmdline_args())
						m.get_tree().quit())))
			var q := add_row(L.t("Plasmaの画面に切り替える"), "link", "", L.t("次のログインでは、またTile Homeが開きます")) if m.own_session else add_row(L.t("Tile Homeを終了する"), "link")
			q.pressed.connect(func(): m.get_tree().quit())
		8:
			add_row(L.t("調子を確かめる"), "link", "", L.t("部品がどれも動いているか調べて、止まっていれば直します")).pressed.connect(open_sub.bind(L.t("調子を確かめる"), show_health))
			var g5 := gen
			m.api(["sysinfo"], func(d):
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
			m.link.restart_shell()
			m.toast(L.t("起動し直しました")))
		for r in rows.get_children():
			if r is Item:
				m.quiet = true
				r.grab_focus()
				break
	health_cb = show
	m.link.cmd("health")
	await m.get_tree().create_timer(12.0).timeout
	show.call({parts = [{name = L.t("Tile Homeの土台"), ok = false}], mended = []})

func add_row(t: String, control := "", value: Variant = "", sub := "") -> Item:
	var r := Item.new(m, "row", t)
	r.control = control
	r.value = value if value != null else 0
	r.sub = sub
	r.custom_minimum_size = Vector2(0, 100)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.mouse_filter = Control.MOUSE_FILTER_PASS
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
	l.add_theme_color_override("font_color", m.col.sub)
	rows.add_child(l)

func display_rows() -> void:
	var g := gen
	m.api(["displays"], func(d):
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
	m.api(["display-set", out, key, v], func(d):
		if not d.get("ok"):
			return
		m.dialog(L.t("この画面で使いますか？"), [[L.t("元に戻す"), display_done.bind("display-revert"), false], [L.t("このまま使う"), display_done.bind("display-keep"), false]])
		m.overlay.set_meta("cancel", display_done.bind("display-revert"))
		count(m.overlay, 15))

func count(o: Control, n: int) -> void:
	# The backend has its own timer too, so a hidden dialog still reverts.
	while n > 0:
		if not is_instance_valid(o) or m.overlay != o:
			return
		o.get_meta("label").text = L.t("この画面で使いますか？（%d秒）") % n
		await m.get_tree().create_timer(1.0).timeout
		n -= 1
	if is_instance_valid(o) and m.overlay == o:
		m.close_overlay()
		display_done("display-revert")

func display_done(cmd: String) -> void:
	m.api([cmd], func(_d):
		if m.page == "settings" and cat == 0:
			show_cat(0)
			cats[0].grab_focus())

func sound_detail() -> void:
	var g := gen
	m.api(["audio-detail"], func(d):
		if g != gen: return
		var src: Array = d.get("sources", [])
		for s in src:
			if s["default"]:
				var v := add_row(L.t("マイクの音量"), "slider", s.volume)
				v.adjusted.connect(func(x): later("mic", ["set-mic", x]))
				var mute := add_row(L.t("マイクを切る"), "toggle", s.muted)
				mute.pressed.connect(func():
					upd(mute, not mute.value)
					m.api(["mute-mic", "1" if mute.value else "0"]))
		if src.size():
			head(L.t("使うマイク"))
		for s in src:
			var r := add_row(s.description, "radio")
			r.selected = s["default"]
			r.pressed.connect(func():
				m.api(["set-source", s.name], func(_d): if g == gen: show_sub()))
		head(L.t("アプリごとの音量"))
		for s in d.get("streams", []):
			var r := add_row(s.name, "slider", s.volume, s.media)
			r.adjusted.connect(func(x): later("stream%d" % int(s.index), ["set-stream", int(s.index), x]))
		if d.get("streams", []).is_empty():
			add_row(L.t("いま音を出しているアプリはありません"))
		enter_rows())

func bt_detail() -> void:
	var g := gen
	var wait := add_row(L.t("探しています…"), "", "", L.t("機器をペアリングモードにしてください"))
	m.api(["bt-scan"], func(d):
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
				m.api(["bt-pair", x.mac], func(q):
					if g != gen: return
					if q.get("ok"):
						close_sub()
					else:
						r.sub = L.t("登録できませんでした。ペアリングモードか確認してください")
						r.queue_redraw())))

func dark_row() -> void:
	var r := add_row(L.t("暗い画面にする"), "toggle", m.cfg.dark)
	r.pressed.connect(func():
		m.cfg.dark = not m.cfg.dark
		upd(r, m.cfg.dark)
		repaint())

func night_row() -> void:
	var on: bool = m.cfg.night != ""
	var hours: PackedStringArray = (m.cfg.night if on else NIGHT).split("-")
	var r := add_row(L.t("夜は自動で暗くする"), "toggle", on, L.t("%sから%sまで暗い画面にします") % [hours[0], hours[1]])
	r.pressed.connect(func():
		apply({night = "" if m.cfg.night != "" else NIGHT})
		upd(r, m.cfg.night != ""))

func is_night() -> bool:
	var hours: PackedStringArray = m.cfg.night.split("-")
	if hours.size() != 2:
		return false
	var now := Time.get_time_string_from_system().left(5)
	return now >= hours[0] and now < hours[1] if hours[0] < hours[1] else now >= hours[0] or now < hours[1]

func night_tick() -> void:
	# Only when evening or morning comes: in between it stays as the user has it.
	if m.cfg.night != "" and is_night() != m.cfg.night_on:
		m.cfg.night_on = not m.cfg.night_on
		m.cfg.dark = m.cfg.night_on
		repaint()

func apply(changes: Dictionary) -> void:
	# From tune.py, which has checked the values, or from a row above.
	for k in changes:
		if k in TUNED:
			m.cfg[k] = changes[k]
	if changes.has("night"):
		m.cfg.night_on = is_night()
		if not changes.has("dark") and m.cfg.night != "":
			m.cfg.dark = m.cfg.night_on
	if changes.has("swap") or changes.has("rumble"):
		m.send_pad()
		m.hints.queue_redraw()
	repaint()

func show_again() -> void:
	# Changed from outside while its page is open.
	if m.page == "settings" and not m.overlay and subs.is_empty() and cat in [4, 5, 7]:
		show_cat(cat)
		m.quiet = true
		cats[cat].grab_focus()

func repaint() -> void:
	m.col = Look.colors(m.cfg)
	m.save()
	redraw_all(m)
	m.link.cmd("look")                   # the panels inside KWin

func look_rows() -> void:
	# Theme and colours. Each list stays open, so that the choice can be seen at once.
	for k in [["theme", "themes", L.t("テーマ")], ["accent", "accents", L.t("目立たせる色")]]:
		var all: Dictionary = Look.load_table()[k[1]]
		var now: Dictionary = all.get(m.cfg[k[0]], all.values()[0])
		add_row(k[2], "choice", L.t(now.name)).pressed.connect(open_sub.bind(k[2], func():
			var made := []
			for id in all:
				var r := add_row(L.t(all[id].name), "radio")
				r.selected = id == m.cfg[k[0]]
				if k[1] != "themes":
					r.swatch = [all, id, k[1]]
				made.append(r)
				r.pressed.connect(func():
					m.cfg[k[0]] = id
					for o in made:
						o.selected = o == r
					repaint())))

func sound_row() -> void:
	var r := add_row(L.t("操作音を鳴らす"), "toggle", m.cfg.sounds)
	r.pressed.connect(func():
		m.cfg.sounds = not m.cfg.sounds
		upd(r, m.cfg.sounds)
		m.save())

func redraw_all(n: Node) -> void:
	if n is CanvasItem:
		n.queue_redraw()
	if n is Label:
		n.add_theme_color_override("font_color", m.col.sub)
	if n is LineEdit:
		Forms.style(m, n)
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
		await m.get_tree().create_timer(0.12).timeout
		var a: Array = pending[key]
		pending.erase(key)
		m.api(a, func(_d): m.poll())
