class_name Clips extends Node
# The clipboard page: what was copied, and templates. Choosing one puts it on the clipboard;
# opened with Super+V from an app, it goes back there and pastes.

var m                         # Main
var root: Control
var scroll: Glide
var grid: GridContainer
var empty: Label
var tabs: Array[Item] = []
var tab := 0
var all := []
var history := true
var suggest := true
var words := ""
var finder: Item
var marks := {}               # none here; main.gd asks every page of this sort
var back_to := ""             # window it was opened from
var keep := ""

func _init(main, page: Control) -> void:
	m = main
	root = page
	var left := 0.0
	for i in 2:
		var t := Item.new(m, "tab", [L.t("履歴"), L.t("テンプレート")][i])
		t.focus_mode = Control.FOCUS_NONE
		var w := L.wide(t.title, 150 if i == 0 else 220, 56)
		t.position = Vector2(m.MARGIN + left, 150)
		t.size = Vector2(w, 56)
		left += w + 8
		t.pressed.connect(func(): pick(i))
		root.add_child(t)
		tabs.append(t)
	var right := 0.0
	for b in [[L.t("テンプレートを作る"), "plus", 306, edit.bind({})], [L.t("さがす"), "find", 170, search]]:
		var i := Item.new(m, "tab", b[0])
		i.icon = b[1]
		i.focus_mode = Control.FOCUS_NONE
		var w := L.wide(b[0], b[2], 96)
		i.size = Vector2(w, 56)
		i.pressed.connect(b[3])
		root.add_child(i)
		right += w + 12
		var x := right - 12
		var place := func(): i.position = Vector2(root.size.x - m.MARGIN - x, 150)
		root.resized.connect(place)
		place.call()
		finder = i
	scroll = m.make_scroll(root, m.MARGIN - 24, 222, m.MARGIN - 40, 78)
	grid = GridContainer.new()
	grid.columns = 4
	for k in ["h_separation", "v_separation"]:
		grid.add_theme_constant_override(k, 24)
	m.pad_box(scroll, grid)
	empty = Label.new()
	empty.add_theme_font_size_override("font_size", 32)
	empty.add_theme_color_override("font_color", m.col.sub)
	empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	empty.set_anchors_preset(Control.PRESET_FULL_RECT)
	empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(empty)

func enter() -> void:
	set_words("")
	load_all()

func load_all() -> void:
	m.api(["clips", "list"], func(d):
		all = d.get("clips", [])
		history = d.get("history", true)
		suggest = d.get("suggest", true)
		fill())

func set_words(t: String) -> void:
	words = t
	finder.selected = t != ""
	finder.queue_redraw()

func fill() -> void:
	for i in 2:
		tabs[i].selected = i == tab
		tabs[i].queue_redraw()
	m.clear(grid)
	var low := words.to_lower()
	var list := all.filter(func(e): return e.template == (tab == 1) and (low == "" or low in (e.name + " " + e.reading + " " + e.text).to_lower()))
	empty.visible = list.is_empty()
	empty.text = L.t("見つかりませんでした") if words != "" else ([L.t("まだ何もコピーしていません") if history else L.t("履歴は止めてあります"), L.t("よく使う文章を「テンプレートを作る」で登録できます")][tab])
	var w := floorf((root.size.x - 2 * m.MARGIN - (grid.columns - 1) * 24) / grid.columns)
	var target: Item
	for e in list:
		var it := Item.new(m, "file", e.name if e.template or e.what in ["files", "image"] else e.when)
		it.custom_minimum_size = Vector2(w, 250)
		it.data = e
		it.mouse_filter = Control.MOUSE_FILTER_PASS
		it.pressed.connect(use.bind(e))
		it.options.connect(menu.bind(e))
		grid.add_child(it)
		if e.picture != "":
			m.want_thumb(it, e.picture)
		elif e.what == "files":
			it.tex = m.load_tex(m.lib.files.icons.get("other", ""))
		if e.id == keep:
			target = it
	keep = ""
	m.top.queue_redraw()
	if m.page != "clips" or m.overlay:
		return
	m.quiet = true
	if not target and grid.get_child_count():
		target = grid.get_child(0)
	if target:
		target.grab_focus()
	else:
		root.get_viewport().gui_release_focus()
	m.hints.queue_redraw()

func focused(it: Item) -> void:
	m.ensure(scroll, it)

func pick(i: int) -> void:
	tab = i
	scroll.scroll_vertical = 0
	fill()

func switch_tab(_d: int) -> void:
	m.sound("move")
	pick(1 - tab)

func up() -> bool:
	if words != "":
		set_words("")
		fill()
		return true
	if back_to != "" and m.windows.any(func(w): return w.id == back_to):
		m.switch_to(back_to)
		return true
	return false

func title() -> String:
	return L.t("クリップボード") + ("  ›  " + words if words != "" else "")

func share_current() -> void:
	pass

func use(e: Dictionary) -> void:
	if e.get("gone", false):
		m.toast(L.t("元のファイルが見つかりません"), "error")
		return
	m.api(["clips", "copy", JSON.stringify({id = e.id})], func(d):
		if not d.get("ok", false):
			m.toast(L.t("コピーできませんでした。もう一度試してください"), "error")
		elif back_to != "" and m.page == "clips" and m.windows.any(func(w): return w.id == back_to):
			var id := back_to
			m.switch_to(id)
			m.link.cmd("paste:" + id)
		else:
			m.toast(L.t("コピーしました。貼りたいところで Ctrl+V を押してください")))

func menu(e: Dictionary) -> void:
	var b := [[L.t("貼り付ける") if back_to != "" else L.t("コピーする"), use.bind(e), false]]
	b.append([L.t("編集する") if e.template else L.t("テンプレートにする"), edit.bind(e), false])
	b.append([L.t("消す"), func(): change("delete", {ids = [e.id]}, L.t("消しました")), true])
	b.append_array(page_buttons())
	m.dialog(e.name.left(30), b)

func page_menu() -> void:
	m.dialog(L.t("クリップボード"), page_buttons())

func page_buttons() -> Array:
	return [[L.t("入力中の候補を止める") if suggest else L.t("入力中の候補を出す"), func(): change("set", {name = "suggest", on = not suggest}, L.t("入力中の候補を止めました") if suggest else L.t("入力中の候補を出します")), false],
		[L.t("履歴を残すのを止める") if history else L.t("履歴を残すのを再開する"), func(): change("set", {name = "history", on = not history}, L.t("履歴を止めました") if history else L.t("履歴を残します")), false],
		[L.t("履歴を全部消す"), func(): m.dialog(L.t("履歴を全部消します（テンプレートは残ります）"), [[L.t("やめる"), Callable(), false], [L.t("全部消す"), func(): change("clear", {}, L.t("履歴を消しました")), true]]), true],
		[L.t("閉じる"), Callable(), false]]

func change(op: String, a: Dictionary, done: String) -> void:
	m.api(["clips", op, JSON.stringify(a)], func(d):
		if d.get("ok", false):
			keep = d.get("id", "")
			m.toast(done)
			load_all()
		else:
			m.toast(d.get("error", L.t("うまくいきませんでした。もう一度試してください")), "error"))

func search() -> void:
	m.ask(L.t("さがす"), words, func(t):
		set_words(t)
		fill())

func edit(e: Dictionary) -> void:
	if e.is_empty() or e.what != "text":
		Forms.template(m, e, "", save.bind(e))
		return
	m.api(["clips", "full", JSON.stringify({id = e.id})], func(d):
		if d.get("ok", false) and not m.overlay:
			Forms.template(m, e, d.text, save.bind(e)))

func save(a: Dictionary, e: Dictionary) -> void:
	a.id = e.get("id", "")
	tab = 1
	change("save", a, L.t("テンプレートを保存しました"))
