pragma Singleton
import QtQuick

// The same as lang.gd: written in Japanese, with the English for each sentence in lang/en.json.
QtObject {
    property string now: "ja"
    property var table: ({})
    readonly property var days: ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    readonly property var months: ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    function use(chosen) {
        const where = Host.env("LC_ALL") || Host.env("LC_MESSAGES") || Host.env("LANG");
        now = chosen === "ja" || chosen === "en" ? chosen : where.startsWith("ja") ? "ja" : "en";
        table = now === "ja" ? {} : JSON.parse(english);
    }
    function t(s) { return table[s] ?? s; }
    // Fills in %s, %d and %.1f, and %% for the sign itself.
    function f(s, ...a) {
        let i = 0;
        return s.replace(/%(?:\.(\d))?([sdf%])/g, (_, n, k) => k === "%" ? "%" : k === "d" ? String(Math.trunc(a[i++])) : k === "f" ? Number(a[i++]).toFixed(n ?? 6) : String(a[i++]));
    }
    function date(d, year) {
        if (now === "ja")
            return (year ? d.getFullYear() + "年" : "") + (d.getMonth() + 1) + "月" + d.getDate() + "日" + (year ? "" : "（" + "日月火水木金土"[d.getDay()] + "）");
        return (year ? "" : days[d.getDay()] + ", ") + months[d.getMonth()] + " " + d.getDate() + (year ? ", " + d.getFullYear() : "");
    }
    // Buttons grow with their text where English needs the room.
    function wide(s, least, extra) { return Math.max(least, Host.width(true, s, 24) + extra); }
}
