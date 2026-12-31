import QtQuick

// The same as clips.gd: what was copied, and templates. Choosing one puts it on the clipboard; opened with Super+V
// from an app, it goes back there and pastes.
QtObject {
    id: c
    property var m
    property Item root
    property Item scroll: null
    property var tabs: []
    property int tab: 0
    property var all: []
    property bool history: true
    property bool suggest: true
    property string words
    property Item finder: null
    property Item empty: null
    readonly property var marks: ({})       // none here; every page of this sort is asked
    property string backTo                  // window it was opened from
    property string keep
    property Component scrollC: Component { Glide { x: 96; y: 222; width: c.m.width - 176; height: c.m.height - 300 } }

    function build() {
        let left = m.margin, right = 0;
        tabs = [L.t("履歴"), L.t("テンプレート")].map((t, i) => {
            const w = L.wide(t, i ? 220 : 150, 56), o = m.thing(root, "tab", t, "", { focusable: false, x: left, y: 150, width: w, height: 56 });
            left += w + 8;
            o.pressed = () => pick(i);
            return o;
        });
        for (const b of [[L.t("テンプレートを作る"), "plus", 306, () => edit(null)], [L.t("さがす"), "find", 170, search]]) {
            const w = L.wide(b[0], b[2], 96), o = m.thing(root, "tab", b[0], b[1], { focusable: false, y: 150, width: w, height: 56 });
            right += w + 12;
            const x = right - 12;
            o.x = Qt.binding(() => root.width - m.margin - x);
            o.pressed = b[3];
            finder = o;
        }
        scroll = scrollC.createObject(root, { m: m });
        empty = m.words(root, "", null, 32, false, { horizontalAlignment: Text.AlignHCenter });
        empty.box = Qt.binding(() => [0, 0, m.width, m.height]);
    }
    function enter() { setWords(""); loadAll(); }
    function loadAll() { m.api(["clips", "list"], d => { all = d.clips ?? []; history = d.history ?? true; suggest = d.suggest ?? true; fill(); }); }
    function setWords(t) { words = t; finder.selected = t !== ""; }
    function fill() {
        tabs.forEach((t, i) => t.selected = i === tab);
        m.clear(scroll.inner);
        const low = words.toLowerCase(), list = all.filter(e => e.template === (tab === 1) && (!low || (e.name + " " + e.reading + " " + e.text).toLowerCase().includes(low)));
        empty.visible = !list.length;
        empty.text = words ? L.t("見つかりませんでした") : tab ? L.t("よく使う文章を「テンプレートを作る」で登録できます") : history ? L.t("まだ何もコピーしていません") : L.t("履歴は止めてあります");
        const w = Math.floor((root.width - 2 * m.margin - 72) / 4);
        let target = null;
        for (const e of list) {
            const o = m.thing(scroll.inner, "file", e.template || e.what === "files" || e.what === "image" ? e.name : e.when, "", { width: w, height: 250, info: e });
            o.pressed = () => use(e);
            o.options = () => menu(e);
            if (e.picture) m.wantThumb(o, e.picture);
            else if (e.what === "files") o.tex = m.files.icons.other ?? "";
            if (e.id === keep) target = o;
        }
        m.flow(scroll.inner, scroll, 4, 24);
        keep = "";
        m.redrawTop();
        if (m.page !== "clips" || m.overlay) return;
        m.quiet = true;
        target = target ?? m.things(scroll.inner)[0];
        if (target) m.grab(target); else m.release();
        m.redrawHints();
    }
    function focused(it) { m.ensure(scroll, it); }
    function pick(i) { tab = i; scroll.jump(0); fill(); }
    function switchTab() { m.sound("move"); pick(1 - tab); }
    function up() {
        if (words) { setWords(""); fill(); return true; }
        if (backTo && m.windows.some(w => w.id === backTo)) { m.switchTo(backTo); return true; }
        return false;
    }
    function title_() { return L.t("クリップボード") + (words ? "  ›  " + words : ""); }
    function shareCurrent() {}
    function use(e) {
        if (e.gone) { m.toast(L.t("元のファイルが見つかりません"), "error"); return; }
        m.api(["clips", "copy", JSON.stringify({ id: e.id })], d => {
            if (!d.ok) m.toast(L.t("コピーできませんでした。もう一度試してください"), "error");
            else if (backTo && m.page === "clips" && m.windows.some(w => w.id === backTo)) { const id = backTo; m.switchTo(id); m.link.cmd("paste:" + id); }
            else m.toast(L.t("コピーしました。貼りたいところで Ctrl+V を押してください"));
        });
    }
    function menu(e) {
        m.dialog(e.name.slice(0, 30), [[backTo ? L.t("貼り付ける") : L.t("コピーする"), () => use(e), false], [e.template ? L.t("編集する") : L.t("テンプレートにする"), () => edit(e), false],
            [L.t("消す"), () => change("delete", { ids: [e.id] }, L.t("消しました")), true]].concat(pageButtons()));
    }
    function pageMenu() { m.dialog(L.t("クリップボード"), pageButtons()); }
    function pageButtons() {
        return [[suggest ? L.t("入力中の候補を止める") : L.t("入力中の候補を出す"), () => change("set", { name: "suggest", on: !suggest }, suggest ? L.t("入力中の候補を止めました") : L.t("入力中の候補を出します")), false],
            [history ? L.t("履歴を残すのを止める") : L.t("履歴を残すのを再開する"), () => change("set", { name: "history", on: !history }, history ? L.t("履歴を止めました") : L.t("履歴を残します")), false],
            [L.t("履歴を全部消す"), () => m.dialog(L.t("履歴を全部消します（テンプレートは残ります）"), [[L.t("やめる"), null, false], [L.t("全部消す"), () => change("clear", {}, L.t("履歴を消しました")), true]]), true],
            [L.t("閉じる"), null, false]];
    }
    function change(op, a, done) {
        m.api(["clips", op, JSON.stringify(a)], d => {
            if (d.ok) { keep = d.id ?? ""; m.toast(done); loadAll(); }
            else m.toast(d.error ?? L.t("うまくいきませんでした。もう一度試してください"), "error");
        });
    }
    function search() { m.ask(L.t("さがす"), words, t => { setWords(t); fill(); }); }
    function edit(e) {
        if (!e || e.what !== "text") { m.forms.template(e, "", a => save(a, e)); return; }
        m.api(["clips", "full", JSON.stringify({ id: e.id })], d => { if (d.ok && !m.overlay) m.forms.template(e, d.text, a => save(a, e)); });
    }
    function save(a, e) { a.id = e ? e.id : ""; tab = 1; change("save", a, L.t("テンプレートを保存しました")); }
}
