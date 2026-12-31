class_name L
# The interface is written in Japanese; lang/en.json has the English for each sentence.
# backend/lang.py does the same for the helpers. tests/lang.py finds what has no translation yet.
const DAYS := ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
const MONTHS := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
static var now := "ja"
static var table := {}

static func use(chosen: String) -> void:
	var where := ""
	for k in ["LC_ALL", "LC_MESSAGES", "LANG"]:      # the same order as backend/lang.py
		if where == "":
			where = OS.get_environment(k)
	now = chosen if chosen in ["ja", "en"] else ("ja" if where.begins_with("ja") else "en")
	table = {} if now == "ja" else load("res://lang/en.json").data

static func t(s: String) -> String:
	return table.get(s, s)

static func date(d: Dictionary, year := false) -> String:
	if now == "ja":
		return ("%d年" % d.year if year else "") + "%d月%d日" % [d.month, d.day] + ("" if year else "（%s）" % "日月火水木金土"[d.weekday])
	return ("" if year else DAYS[d.weekday] + ", ") + "%s %d" % [MONTHS[d.month - 1], d.day] + (", %d" % d.year if year else "")

# Buttons grow with their text where English needs the room.
static func wide(s: String, least: float, extra: float) -> float:
	return maxf(least, Item.BOLD.get_string_size(s, 0, -1, 24).x + extra)
