import QtQuick

// The same as settings.gd: categories on the left, their rows on the right, and detail pages one level deeper.
QtObject {
    id: s
    property var m
    readonly property var catList: [["画面", "display"], ["音", "sound"], ["ネットワーク", "net"], ["Bluetooth", "bluetooth"], ["見た目", "look"], ["コントローラー", "gamepad"], ["キーボード", "keyboard"], ["Tile Home", "home"], ["本体の情報", "info"]]
    readonly property var keyList: [["Super", "ホーム（ホームではさっきのアプリにもどる）"], ["Super を2回", "すべてのアプリ"], ["Super + F", "アプリ・ファイル・ウェブをさがす、Hermesに聞く"], ["Super + Tab", "開いているアプリ"], ["Super + 1〜9", "その番目のタイルを開く"], 
	["Super + E", "ファイル"], ["Super + P", "ギャラリー"], ["Super + V", "クリップボード（選ぶとその場に貼り付け）"], ["Alt + 1〜3", "入力中に出た候補を貼り付け"], ["Super + I", "設定"], ["Super + S", "クイック設定"], 
	["Super + Space", "拡大 / 元に戻す"], ["Super + W", "2つ並べる / 1つに戻す"], ["Super + ← →", "その側に並べる"], ["Super + Shift + ← →", "2つの幅を変える"], ["Super + ↑", "最大化 / 元に戻す"], ["Super + ↓", "小さくする / ホーム"],
	["Alt + W", "ホームにもどる"], ["Alt + Q", "使っているアプリを閉じる"], ["Alt + Tab", "アプリの切り替え（そのままQで閉じる）"], ["Super + L", "画面ロック"], ["Super + Shift + S", "スクリーンショット"]]
    readonly property var turns: ({ none: "標準", right: "右に回転", inverted: "上下逆", left: "左に回転" })
    readonly property string nightHours: "19:00-06:00"
    readonly property var tuned: ["dark", "night", "theme", "accent", "blur", "sounds", "rumble", "swap"]       // OURS in backend/tune.py
    property var healthCb: null
    property int healthN: 0
    property var cats: []
    property int cat: 0
    property Item scroll: null
    property var pending: ({})
    property var subs: []                   // open detail pages: [title, builder]
    property int gen: 0                     // bumps when the rows are rebuilt; stale replies are dropped
    property Component scrollC: Component { Glide { x: 580; y: 146; width: s.m.width - 660; height: s.m.height - 246 } }

    function build() {
        const p = m.pages.settings;
        cats = catList.map((c, i) => { const o = m.thing(p, "cat", L.t(c[0]), c[1], { x: m.margin - 20, y: 170 + i * 86, width: 420, height: 82 }); o.pressed = enterRows; return o; });
        scroll = scrollC.createObject(p, { m: m });
    }
    function rows() { return m.things(scroll.inner); }
    function newRows() { gen++; m.clear(scroll.inner); at = 0; scroll.long_ = 48; scroll.jump(0); return gen; }
    property real at: 0                     // where the next row goes
    function put(o, h) { o.y = at; at += h + 18; scroll.long_ = at - 18 + 48; }
    // Detail pages replace the right-hand rows; "back" returns one level.
    function openSub(t, build) { subs = subs.concat([[t, build]]); showSub(); }
    function showSub() {
        m.quiet = true;
        m.grab(cats[cat]);
        newRows();
        const top = subs[subs.length - 1];
        head(top[0]);
        top[1]();
        enterRows();
    }
    function closeSub() {
        subs = subs.slice(0, -1);
        if (subs.length) { showSub(); return; }
        showCat(cat);
        m.quiet = true;
        m.grab(cats[cat]);
        enterRows();
    }
    function enterRows() { const r = rows(); if (r.length) m.grab(r[0]); }
    function later(key, args) {
        // Of many changes of a slider only the newest is sent.
        const first = !(key in pending);
        pending[key] = args;
        if (first) m.after(0.12, () => { const a = pending[key]; delete pending[key]; m.api(a, () => m.poll()); });
    }
    function upd(it, v) { if (m.alive(it) && v !== undefined && v !== null) it.value = v; }
    function add(t, control, value, sub) {
        const r = m.thing(scroll.inner, "row", t, "", { control: control ?? "", value: value ?? 0, sub: sub ?? "", height: 100 });
        if (value === undefined) r.value = "";
        r.width = Qt.binding(() => scroll.room);
        put(r, 100);
        r.nb = { left: cats[cat], right: r };
        if (rows().length === 1) cats[cat].nb.right = r;
        return r;
    }
    function link_(t, f, sub) { add(t, "link", "", sub).pressed = f; }
    function head(t) { const o = m.words(scroll.inner, t, null, 24, true, { color: Qt.binding(() => m.col.sub) }); o.y = at; put(o, Math.ceil(o.implicitHeight) + 1); }

    function showCat(i) {
        cat = i;
        cats.forEach((c, k) => c.selected = k === i);
        subs = [];
        const g = newRows(), here = () => g === gen;
        switch (i) {
        case 0: {
            const b = add(L.t("画面の明るさ"), "slider", 50);
            b.adjusted = v => later("bright", ["set-brightness", v]);
            m.api(["brightness"], d => upd(b, d.brightness));
            displayRows();
            break;
        }
        case 1: {
            const v = add(L.t("音量"), "slider", m.stat.volume ?? 0), mute = add(L.t("音を消す"), "toggle", m.stat.muted ?? false);
            v.adjusted = x => later("vol", ["set-volume", x]);
            mute.pressed = () => { upd(mute, !mute.value); m.api(["toggle-mute"], () => m.poll()); };
            head(L.t("音の出力先"));
            m.api(["audio"], d => {
                if (!here()) return;
                upd(v, d.volume);
                upd(mute, d.muted);
                choose(d.sinks ?? [], x => m.api(["set-sink", x.name]));
                link_(L.t("マイクとアプリごとの音量"), () => openSub(L.t("マイクとアプリごとの音量"), soundDetail));
            });
            break;
        }
        case 2:
            m.api(["net-detail"], d => {
                if (!here()) return;
                const con = d.connected ?? [];
                add(L.t("インターネット接続"), "value", !con.length ? L.t("つながっていません") : d.connectivity === "full" ? L.t("接続中") : L.t("制限あり"));
                for (const c of con) {
                    add(c.type === "ethernet" ? L.t("有線") : "Wi-Fi", "value", c.connection);
                    add(L.t("IPアドレス"), "value", c.ip);
                    add(L.t("ルーター"), "value", c.gateway);
                    add("DNS", "value", c.dns);
                    add(L.t("MACアドレス"), "value", c.mac);
                }
                if (d.has_wifi) { const w = add("Wi-Fi", "toggle", d.wifi_enabled); w.pressed = () => { upd(w, !w.value); m.api(["wifi", w.value ? "on" : "off"]); }; }
            });
            break;
        case 3:
            m.api(["bluetooth"], d => {
                if (!here()) return;
                if (!d.available) { add("Bluetooth", "value", L.t("使えません")); return; }
                const p = add("Bluetooth", "toggle", d.powered);
                p.pressed = () => { upd(p, !p.value); m.api(["bt-power", p.value ? "on" : "off"]); };
                head(L.t("登録済みの機器"));
                for (const x of d.devices) {
                    const r = add(x.name, "toggle", x.connected);
                    r.info = { id: x.mac };
                    r.options = () => m.dialog(x.name, [[L.t("登録を消す"), () => m.api(["bt-remove", x.mac], () => { if (m.page === "settings" && cat === 3 && !subs.length) showCat(3); }), true], [L.t("やめる"), null, false]]);
                    r.pressed = () => { upd(r, !r.value); m.api([r.value ? "bt-connect" : "bt-disconnect", x.mac]); };
                }
                if (!d.devices.length) add(L.t("まだありません"));
                link_(L.t("新しい機器を登録する"), () => openSub(L.t("新しい機器を登録する"), btDetail));
            });
            break;
        case 4: {
            const r = add(L.t("暗い画面にする"), "toggle", m.cfg.dark);
            r.pressed = () => { m.cfg.dark = !m.cfg.dark; upd(r, m.cfg.dark); repaint(); };
            nightRow();
            lookRows();
            const b = add(L.t("動きのぼかし"), "slider", m.cfg.blur, L.t("アプリを開いたり戻ったりするときの残像。0%で使いません"));
            b.adjusted = v => { m.cfg.blur = v; m.save(); };
            break;
        }
        case 5: {
            const r = add(L.t("右のボタンで決定する"), "toggle", m.cfg.swap, L.t("任天堂のコントローラーと同じ配置にします"));
            r.pressed = () => { m.cfg.swap = !m.cfg.swap; upd(r, m.cfg.swap); m.save(); sendPad(); m.redrawHints(); };
            const b = add(L.t("コントローラーの振動"), "slider", m.cfg.rumble, L.t("0%にすると振動しません"));
            b.adjusted = v => { m.cfg.rumble = v; m.save(); sendPad(); m.link.cmd("buzz:ok"); };
            add(L.t("カーソル操作"), "value", L.t("左スティックを押し込むと切り替え"));
            break;
        }
        case 6: for (const r of keyList) add(L.t(r[0]), "value", L.t(r[1])); break;
        case 7: homeRows(); break;
        case 8:
            link_(L.t("調子を確かめる"), () => openSub(L.t("調子を確かめる"), showHealth), L.t("部品がどれも動いているか調べて、止まっていれば直します"));
            m.api(["sysinfo"], d => {
                if (!here() || !Object.keys(d).length) return;
                const g = 1073741824;
                add(L.t("空き容量"), "value", (d.disk_free / g).toFixed(0) + " GB / " + (d.disk_total / g).toFixed(0) + " GB");
                add(L.t("メモリ"), "value", L.f(L.t("%.1f GB 使用中 / %.0f GB"), d.mem_used / g, d.mem_total / g));
                add("OS", "value", d.os); add("CPU", "value", d.cpu); add("GPU", "value", d.gpu);
                add(L.t("パソコンの名前"), "value", d.hostname);
            });
            break;
        }
    }
    function choose(list, f) {
        const made = list.map(x => { const r = add(x.description, "radio"); r.selected = x["default"]; r.pressed = () => { f(x); for (const q of made) q.selected = q === r; }; return r; });
    }
    function homeRows() {
        const r = add(L.t("操作音を鳴らす"), "toggle", m.cfg.sounds);
        r.pressed = () => { m.cfg.sounds = !m.cfg.sounds; upd(r, m.cfg.sounds); m.save(); };
        const u = add(L.t("SuperキーをTile Homeで使う"), "toggle", m.cfg.superkey, L.t("オフにするとKDEのショートカットに戻ります"));
        u.pressed = () => { m.cfg.superkey = !m.cfg.superkey; upd(u, m.cfg.superkey); m.save(); m.link.cmd("super:" + (m.cfg.superkey ? 1 : 0)); };
        if (!m.ownSession) {
            const home = Host.env("HOME"), path = home + "/.config/autostart/tile-home.desktop", a = add(L.t("ログインしたら自動で開く"), "toggle", Host.exists(path));
            a.pressed = () => {
                if (a.value) Host.remove(path);
                else { Host.folder(home + "/.config/autostart"); Host.copy(home + "/.local/share/applications/tile-home.desktop", path); }
                upd(a, Host.exists(path));
            };
        }
        link_(L.t("タイルを最初の並びに戻す"), () => m.dialog(L.t("タイルを最初の並びに戻します"), [[L.t("やめる"), null, false], [L.t("戻す"), () => { m.home.resetPins(); m.home.build(); m.fillGrid(); }, true]]));
        add("Language / 言語", "choice", { ja: "日本語", en: "English" }[m.cfg.lang] ?? L.t("パソコンの設定に合わせる")).pressed = () => openSub("Language / 言語", () => {
            for (const k of [["", L.t("パソコンの設定に合わせる")], ["ja", "日本語"], ["en", "English"]]) {
                const o = add(k[1], "radio");
                o.selected = k[0] === m.cfg.lang;
                o.pressed = () => {
                    if (k[0] === m.cfg.lang) return;
                    m.cfg.lang = k[0];
                    m.save();
                    // Starting again is the simple way to say everything anew. Open apps stay.
                    if (Host.env("TILE_HOME_GUARD")) Host.quit(75); else Host.restart();        // 75: bin/tile-home opens it again
                };
            }
        });
        if (m.ownSession) link_(L.t("Plasmaの画面に切り替える"), () => Host.quit(0), L.t("次のログインでは、またTile Homeが開きます"));
        else link_(L.t("Tile Homeを終了する"), () => Host.quit(0));
    }
    function showHealth() {
        const g = gen, n = ++healthN;
        head(L.t("調べています…"));
        const show = e => {
            if (g !== gen || n !== healthN) return;
            healthN++;                      // the first answer counts
            newRows();
            head(subs[subs.length - 1][0]);
            head(e.parts.every(p => p.ok) ? L.t("どれも大丈夫です") : L.t("使えないものがあります。直し続けています"));
            for (const p of e.parts) add(p.name, "value", p.ok ? L.t("大丈夫") : L.t("使えません"));
            if (e.mended.length) { head(L.t("最近1週間に直したもの")); for (const r of e.mended) add(r.name, "value", r.at); }
            head("");
            link_(L.t("全部を起動し直す"), () => { m.link.restart(); m.toast(L.t("起動し直しました")); }, L.t("開いているアプリはそのままです"));
            m.quiet = true;
            enterRows();
        };
        healthCb = show;
        m.link.cmd("health");
        m.after(12, () => show({ parts: [{ name: L.t("Tile Homeの土台"), ok: false }], mended: [] }));
    }
    function displayRows() {
        const g = gen;
        m.api(["displays"], d => {
            if (g !== gen) return;
            const all = d.displays ?? [];
            for (const o of all) {
                if (all.length > 1) head(L.t("モニター ") + o.name);
                const res = [], hz = [];
                for (const x of o.modes) {
                    const k = x.w + " × " + x.h, on = x.w === o.w && x.h === o.h;
                    if (!res.some(r => r[0] === k)) res.push([k, x.id, on]);
                    if (on) hz.push([Math.trunc(x.hz) + " Hz", x.id, x.hz === o.hz]);
                }
                const pct = Math.round(o.scale * 100), steps = [100, 125, 150, 175, 200];
                if (!steps.includes(pct)) { steps.push(pct); steps.sort((a, b) => a - b); }
                choice(L.t("解像度"), o.name, "mode", res);
                choice(L.t("画面のなめらかさ"), o.name, "mode", hz);
                choice(L.t("文字やボタンの大きさ"), o.name, "scale", steps.map(x => [x + "%", x / 100, x === pct]));
                choice(L.t("画面の向き"), o.name, "rotation", Object.keys(turns).map(k => [L.t(turns[k]), k, k === o.rotation]));
            }
        });
    }
    function choice(t, out, key, opts) {
        const now = opts.filter(o => o[2]).pop();
        add(t, "choice", now ? now[0] : "").pressed = () => openSub(t, () => {
            for (const o of opts) { const r = add(o[0], "radio"); r.selected = o[2]; r.pressed = () => { if (!o[2]) tryDisplay(out, key, o[1]); }; }
        });
    }
    function tryDisplay(out, key, v) {
        m.api(["display-set", out, key, v], d => {
            if (!d.ok) return;
            m.dialog(L.t("この画面で使いますか？"), [[L.t("元に戻す"), () => displayDone("display-revert"), false], [L.t("このまま使う"), () => displayDone("display-keep"), false]]);
            m.overlay.cancel = () => displayDone("display-revert");
            count(m.overlay, 15);
        });
    }
    function count(o, n) {
        // The backend has its own timer too, so a hidden dialog still reverts.
        if (!m.alive(o) || m.overlay !== o) return;
        if (n <= 0) { m.closeOverlay(); displayDone("display-revert"); return; }
        o.label.text = L.f(L.t("この画面で使いますか？（%d秒）"), n);
        m.after(1, () => count(o, n - 1));
    }
    function displayDone(c) { m.api([c], () => { if (m.page === "settings" && cat === 0) { showCat(0); m.grab(cats[0]); } }); }
    function soundDetail() {
        const g = gen;
        m.api(["audio-detail"], d => {
            if (g !== gen) return;
            const src = d.sources ?? [], streams = d.streams ?? [];
            for (const x of src) if (x["default"]) {
                add(L.t("マイクの音量"), "slider", x.volume).adjusted = v => later("mic", ["set-mic", v]);
                const mute = add(L.t("マイクを切る"), "toggle", x.muted);
                mute.pressed = () => { upd(mute, !mute.value); m.api(["mute-mic", mute.value ? "1" : "0"]); };
            }
            if (src.length) head(L.t("使うマイク"));
            for (const x of src) { const r = add(x.description, "radio"); r.selected = x["default"]; r.pressed = () => m.api(["set-source", x.name], () => { if (g === gen) showSub(); }); }
            head(L.t("アプリごとの音量"));
            for (const x of streams) add(x.name, "slider", x.volume, x.media).adjusted = v => later("stream" + x.index, ["set-stream", x.index, v]);
            if (!streams.length) add(L.t("いま音を出しているアプリはありません"));
            enterRows();
        });
    }
    function btDetail() {
        const g = gen, wait = add(L.t("探しています…"), "", "", L.t("機器をペアリングモードにしてください"));
        m.api(["bt-scan"], d => {
            if (g !== gen) return;
            const list = d.devices ?? [];
            wait.title = L.t("もう一度探す");
            wait.sub = L.f(L.t("%d台見つかりました"), list.length);
            wait.pressed = showSub;
            for (const x of list) {
                const r = add(x.name, "link");
                r.pressed = () => {
                    if (r.sub === L.t("登録しています…")) return;
                    r.sub = L.t("登録しています…");
                    m.api(["bt-pair", x.mac], q => { if (g !== gen) return; if (q.ok) closeSub(); else r.sub = L.t("登録できませんでした。ペアリングモードか確認してください"); });
                };
            }
        });
    }
    function nightRow() {
        const on = m.cfg.night !== "", h = (on ? m.cfg.night : nightHours).split("-");
        const r = add(L.t("夜は自動で暗くする"), "toggle", on, L.f(L.t("%sから%sまで暗い画面にします"), h[0], h[1]));
        r.pressed = () => { apply({ night: m.cfg.night !== "" ? "" : nightHours }); upd(r, m.cfg.night !== ""); };
    }
    function isNight() {
        const h = m.cfg.night.split("-");
        if (h.length !== 2) return false;
        const n = new Date(), now = String(n.getHours()).padStart(2, "0") + ":" + String(n.getMinutes()).padStart(2, "0");
        return h[0] < h[1] ? now >= h[0] && now < h[1] : now >= h[0] || now < h[1];
    }
    function nightTick() {
        // Only when evening or morning comes: in between it stays as the user has it.
        if (m.cfg.night !== "" && isNight() !== m.cfg.night_on) { m.cfg.night_on = !m.cfg.night_on; m.cfg.dark = m.cfg.night_on; repaint(); }
    }
    function apply(c) {
        // From tune.py, which has checked the values, or from a row above.
        for (const k in c) if (tuned.includes(k)) m.cfg[k] = c[k];
        if ("night" in c) {
            m.cfg.night_on = isNight();
            if (!("dark" in c) && m.cfg.night !== "") m.cfg.dark = m.cfg.night_on;
        }
        if ("swap" in c || "rumble" in c) { sendPad(); m.redrawHints(); }
        repaint();
    }
    function showAgain() {
        // Changed from outside while its page is open.
        if (m.page === "settings" && !m.overlay && !subs.length && [4, 5, 7].includes(cat)) { showCat(cat); m.quiet = true; m.grab(cats[cat]); }
    }
    function repaint() { m.col = m.colors(); m.save(); m.link.cmd("look"); }        // "look": the panels inside KWin
    function lookRows() {
        // Theme and colours. Each list stays open, so that the choice can be seen at once.
        const t = m.look();
        for (const k of [["theme", "themes", L.t("テーマ")], ["accent", "accents", L.t("目立たせる色")]]) {
            const all = t[k[1]], now = all[m.cfg[k[0]]] ?? Object.values(all)[0];
            add(k[2], "choice", L.t(now.name)).pressed = () => openSub(k[2], () => {
                const made = [];
                for (const id in all) {
                    const r = add(L.t(all[id].name), "radio");
                    r.selected = id === m.cfg[k[0]];
                    if (k[1] !== "themes") r.swatch = all[id];
                    made.push(r);
                    r.pressed = () => { m.cfg[k[0]] = id; for (const o of made) o.selected = o === r; repaint(); };
                }
            });
        }
    }
    function sendPad() { m.link.cmd("pad:" + Math.trunc(m.cfg.rumble) + ":" + (m.cfg.swap ? 1 : 0)); }
}
