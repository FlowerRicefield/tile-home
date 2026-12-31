import QtQuick

// The same as library.gd (and grab.gd): the files page and the gallery ("photos" inside), tabs on top, big thumbnails below.
QtObject {
    id: s
    property var m
    property Item root
    property bool isPhotos: false
    readonly property int chunk: 60
    readonly property string nothing: "まだ空です。ファイルのメニューから「ポケットに入れる」を選んでください"
    readonly property string pockets: "pocket:"     // the page with all of them; "pocket:<id>" is one (backend/files.py)
    readonly property var pictured: ["image", "video", "pdf", "note", "doc", "sheet", "slides", "audio", "model"]
    readonly property int cols: isPhotos ? 5 : 6
    property Item scroll: null
    property Item empty: null
    property Item finder: null
    property var places: []                 // all of them, also those there was no room for
    property var tabs: []                   // [{name, path}] or [{name, album}]
    property int tab: 0
    property var tabItems: []
    property var icons: ({})
    property string path
    property var pocket: ({})               // the open one
    property bool looking: false            // other drives are being searched for the open pocket
    property var inside: null               // a real folder opened from a pocket: {at, back}
    property var entries: []                // everything on this page, in display order
    property var all: []                    // everything the gallery knows
    property var want: ({})                 // gallery: {text, project, tag, album}, only those that are set
    property bool newest: false
    property var clip: null                 // {op, paths, name} waiting to be pasted
    property var marks: ({})                // chosen entries: id -> true
    property int markFrom: 0                // where Shift+click counts from
    property Item band: null                // the rectangle being drawn with the mouse
    property var bandAt: null               // where it began, in the list
    property var bandKept: ({})             // chosen before it began
    property var grabAt: null               // where a file was pressed
    property var grabItem: null
    property var guest: null                // {back, saved}: files came from this app window, which is shown again afterwards; saved: from the web
    property int ticket: 0                  // stale listings are dropped
    property string keep                    // entry to focus after the next listing
    property Item viewer: null
    property int viewAt: 0
    property var viewPics: []
    property bool peeking: false            // every sort of file, not just pictures
    // A file held with the mouse (grab.gd)
    property var hand: []                   // the entries in hand; empty while nothing is held
    property Item ghost: null
    property Item shelf: null
    property var chips: []                  // [thing, pocket]; no pocket is "a new one"

    property Component scrollC: Component { Glide { x: 96; y: 222; width: s.m.width - 176; height: s.m.height - 300; more: s.more } }
    property Component bandC: Component { Rectangle { property bool dead: false; z: 3; radius: 8; color: Qt.alpha(s.m.col.accent, 0.18); border.width: 2; border.color: s.m.col.accent } }
    property Component picC: Component { Item {
        id: pc
        property bool dead: false
        property string path
        readonly property bool ready: im.status === Image.Ready
        readonly property bool failed: im.status === Image.Error
        readonly property real pw: im.implicitWidth
        readonly property real ph: im.implicitHeight
        clip: true
        Image { id: im; anchors.fill: parent; fillMode: Image.PreserveAspectCrop; mipmap: true; source: pc.path ? "image://pic/t/" + encodeURIComponent(pc.path) : "" }
    } }
    property Component cardC: Component { Rectangle {
        property bool dead: false
        property string text
        property bool big: false
        radius: 28; color: s.m.col.card
        Text { x: 48; y: 40; width: parent.width - 96; height: parent.height - 80; clip: true; wrapMode: Text.Wrap; textFormat: Text.PlainText; text: parent.text; color: s.m.col.text
            verticalAlignment: parent.big ? Text.AlignTop : Text.AlignVCenter; horizontalAlignment: parent.big ? Text.AlignLeft : Text.AlignHCenter
            font.family: regFont.family; font.pixelSize: 24; font.hintingPreference: Font.PreferNoHinting; renderType: Text.NativeRendering }
    } }
    property Component shelfC: Component { Item {
        property bool dead: false
        z: 40
        Repeater { model: 12; Rectangle { required property int index; anchors.fill: parent; anchors.margins: -2 * index; radius: 28 + 2 * index; color: "transparent"; border.width: 2; border.color: Qt.rgba(0, 0, 0, 0.25 * (1 - index / 12)) } }
        Rectangle { anchors.fill: parent; radius: 28; color: s.m.col.bg; border.width: 2; border.color: s.m.col.line }
    } }
    property Component countC: Component { Rectangle { property int number; x: 164; y: -18; width: 58; height: 48; radius: 24; color: s.m.col.accent
        Words { box: [0, 0, 58, 48]; horizontalAlignment: Text.AlignHCenter; strong: true; size: 24; text: parent.number; color: s.m.col.on } } }

    function onPage() { return m.lib[m.page] === s; }
    function cells() { return scroll ? m.things(scroll.inner) : []; }
    function build() {
        const w = L.wide(L.t("スマホに送る"), 150, 90), send_ = m.thing(root, "tab", L.t("スマホに送る"), "share", { focusable: false, y: 150, width: w, height: 56 });
        send_.pressed = shareCurrent;
        send_.x = Qt.binding(() => root.width - m.margin - w);
        if (isPhotos) {
            finder = m.thing(root, "tab", L.t("さがす"), "find", { focusable: false, y: 150, width: 170, height: 56 });
            finder.pressed = askFilter;
            finder.x = Qt.binding(() => root.width - m.margin - w - 182);
        }
        scroll = scrollC.createObject(root, { m: m });
        empty = m.words(root, "", null, 32, false, { horizontalAlignment: Text.AlignHCenter });
        empty.box = Qt.binding(() => [0, 0, m.width, m.height]);
        empty.visible = false;
    }
    function enter() {
        // Coming back keeps the place; the listing is refreshed behind it.
        const f = m.lastFocus[m.page];
        if (!keep && m.alive(f)) keep = f.info.id ?? "";
        if (isPhotos) {
            if (Object.keys(m.files.icons).length) loadPhotos();
            else m.api(["places"], d => { if (!Object.keys(m.files.icons).length) m.files.icons = d.icons ?? {}; loadPhotos(); });
        } else if (!tabs.length) {
            m.api(["places"], d => { icons = d.icons ?? {}; setTabs(d.places ?? []); if (tabs.length) showDir(tabs[0].path); });
        } else {
            showDir(path);
            // A drive may have been connected or taken away.
            m.api(["places"], d => {
                const now = d.places ?? [];
                if (!now.length || JSON.stringify(now) === JSON.stringify(places)) return;
                const at = tab < tabs.length ? tabs[tab].path : "";
                tab = Math.max(0, now.findIndex(p => p.path === at));
                setTabs(now);
            });
        }
    }
    function setTabs(list) {
        places = list;
        for (const t of tabItems) m.free(t);
        const made = [];
        let width = 0;
        for (const [i, t] of list.entries()) {
            const w = Math.min(320, Host.width(true, t.name, 24) + 56);
            if (width + w + 8 > root.width - 2 * m.margin - (isPhotos ? 340 : 170)) break;
            const o = m.thing(root, "tab", t.name, "", { focusable: false, x: m.margin + width, y: 150, width: w, height: 56 });
            o.pressed = () => pickTab(i);
            width += w + 8;
            made.push(o);
        }
        tabs = list.slice(0, made.length);
        tabItems = made;
        markTab();
    }
    function markTab() { tabItems.forEach((t, i) => t.selected = i === tab); }
    function switchTab(d) { if (tabs.length) { m.sound("move"); pickTab((tab + d + tabs.length) % tabs.length); } }
    function pickTab(i) {
        tab = i;
        markTab();
        keep = "";
        marks = {};
        if (isPhotos) { showAlbum(); return; }
        newest = ["ダウンロード", "Downloads"].includes(tabs[i].path.split("/").pop());
        showDir(tabs[i].path);
    }

    // --- listings
    function showDir(p) {
        const n = ++ticket;
        stopLooking();
        if (inside && p !== inside.at && !p.startsWith(inside.at + "/")) inside = null;
        // A pocket looks through the whole home folder: say so if that takes a moment.
        if (inPocket(p) && p !== path) m.after(0.25, () => { if (n === ticket && path !== p) { m.clear(scroll.inner); empty.text = L.t("集めています…"); empty.visible = true; } });
        m.api(["ls", p], d => {
            if (n !== ticket) return;
            ticket++;
            pocket = d.pocket ?? {};
            if (path !== p) { scroll.jump(0); marks = {}; }
            path = p;
            entries = d.entries ?? [];
            order();
            looking = !!d.drives && m.link.up;
            if (looking) m.link.cmd("gather:" + p);
            fill(d.error !== undefined ? L.t("このフォルダーは開けません") : inPocket(p) ? looking ? L.t("ドライブの中をさがしています…") : L.t(nothing) : L.t("このフォルダーは空です"));
        });
    }
    function stopLooking() { if (looking) { looking = false; m.link.cmd("gather:"); } }
    function onDrive(e) {
        // Found on another drive. Added at the end: what is there already must not move under the pointer.
        if (!looking || e.pocket !== path) return;
        const have = new Set(entries.map(x => x.id)), more_ = e.entries.filter(x => !have.has(x.id)), shown = cells().length === entries.length, first = !entries.length;
        entries = entries.concat(more_);
        if (e.done) { looking = false; empty.text = L.t(nothing); }
        empty.visible = !entries.length;
        if (more_.length && shown) addChunk();
        if (more_.length && first && onPage() && !m.overlay) { m.quiet = true; m.grab(cells()[0]); }
        m.redrawTop();
    }
    function inPocket(p) { return p.startsWith(pockets) && p !== pockets; }
    function order() { if (newest && path !== pockets) entries = entries.slice().sort((a, b) => b.mtime - a.mtime); }
    function loadPhotos() {
        const n = ++ticket;
        m.api(["photos"], d => {
            if (n !== ticket) return;
            all = d.entries ?? [];
            const t = [{ name: L.t("すべて"), album: "" }];
            for (const g of [["image", L.t("写真")], ["video", L.t("動画")], ["audio", L.t("音楽")], ["model", "3D"], ["paper", L.t("ドキュメント")]]) if (all.some(e => e.group === g[0])) t.push({ name: g[1], album: g[0] });
            const was = tab < tabs.length ? tabs[tab].album : "";
            tab = Math.max(0, t.findIndex(x => x.album === was));
            setTabs(t);
            showAlbum();
        });
    }
    function showAlbum() {
        const a = tab < tabs.length ? tabs[tab].album : "";
        entries = all.filter(e => (!a || e.group === a) && wanted(e));
        fill(Object.keys(want).length ? L.t("見つかりませんでした") : L.t("まだ何もありません"));
    }
    function wanted(e) {
        for (const [k, l] of [["project", "projects"], ["tag", "tags"], ["more", "more"]]) if (want[k] !== undefined && !(e[l] ?? []).includes(want[k])) return false;
        if (want.album !== undefined && e.album !== want.album) return false;
        // Every word has to turn up somewhere: name, folder, project or a tag.
        const hay = [e.name, e.album].concat(e.projects ?? [], e.tags ?? [], e.more ?? []).join(" ").toLowerCase();
        return (want.text ?? "").toLowerCase().split(/[ 　]+/).every(w => hay.includes(w));
    }
    function askFilter() {
        m.forms.filter(all, want, w => { want = w; keep = ""; marks = {}; finder.selected = Object.keys(w).length > 0; showAlbum(); });
    }
    function fill(none) {
        if (m.overlay) m.closeOverlay();
        m.clear(scroll.inner);
        made = 0; rowY = 0;
        empty.text = none;
        empty.visible = !entries.length;
        marks = m.dict(entries.filter(e => marks[e.id]).map(e => [e.id, true]));
        m.redrawTop();
        const at = keep ? Math.max(0, entries.findIndex(e => e.id === keep)) : 0;
        keep = "";
        while (made < entries.length && made <= at + chunk / 2) addChunk();
        if (!entries.length) scroll.long_ = 48;
        if (at === 0) scroll.jump(0);
        if (onPage()) { m.quiet = true; if (made) m.grab(cells()[at]); else m.release(); }
        m.redrawHints();
    }
    function more() { if (scroll && scroll.scroll + scroll.height > scroll.long_ - 500) addChunk(); }
    property int made: 0                    // how many are on the page
    property real rowY: 0
    property bool adding: false
    function addChunk() {
        if (adding || made >= entries.length) return;
        adding = true;
        const w = Math.floor((root.width - 2 * m.margin - (cols - 1) * 24) / cols), h = isPhotos ? 220 : 236, to = Math.min(made + chunk, entries.length);
        for (let i = made; i < to; i++) {
            const e = entries[i], bare = isPhotos && (e.kind === "image" || e.kind === "video"), n = i;
            const o = m.thing(scroll.inner, "file", bare ? "" : e.name, "", { x: i % cols * (w + 24), y: Math.floor(i / cols) * (h + 24), width: w, height: h, info: e, selected: !!marks[e.id] });
            o.pressed = () => press(n);
            o.options = () => menu(e);
            if (pictured.includes(e.kind)) m.wantThumb(o, e.id);
            if (!bare) o.tex = m.files.icons[e.kind] ?? "";
        }
        made = to;
        scroll.long_ = Math.ceil(made / cols) * (h + 24) - 24 + 48;
        adding = false;
    }
    function focused(it) { m.ensure(scroll, it); if (Math.round(it.y / (it.height + 24)) >= Math.ceil(made / cols) - 2) addChunk(); }

    // --- actions
    function press(i) {
        const e = entries[i];
        if (path === pockets && !isPhotos) {
            if (e.kind === "new") editPocket(null, d => showDir(d.path)); else { keep = ""; showDir(e.id); }
            return;
        }
        const some = Object.keys(marks).length > 0;
        if (m.shift && some) {
            const n = Object.assign({}, marks);
            for (let k = Math.min(i, markFrom); k <= Math.max(i, markFrom); k++) n[entries[k].id] = true;
            showMarks(n);
            return;
        }
        if (m.ctrl || some) { mark(i); return; }
        if (e.kind === "folder") { keep = ""; if (inPocket(path)) inside = { at: e.id, back: path }; showDir(e.id); }
        else if (e.kind === "image") openViewer(i, false);
        else m.openFile(e);
    }
    function dirOf(p) { return p.slice(0, p.lastIndexOf("/")) || "/"; }
    function up() {
        // Back lets go of the chosen ones first, then goes to the folder above until the top of this place.
        if (Object.keys(marks).length) { showMarks({}); return true; }
        if (isPhotos && Object.keys(want).length) { want = {}; finder.selected = false; showAlbum(); return true; }
        if (isPhotos || tab >= tabs.length || path === tabs[tab].path || path === "/" || path === "") return false;
        keep = path;
        showDir(inPocket(path) ? pockets : inside && inside.at === path ? inside.back : dirOf(path));
        return true;
    }
    function title_() {
        const n = Object.keys(marks).length, sep = "  ›  ";
        if (n) return L.f(L.t("%d個を選択中"), n);
        if (isPhotos) return [L.t("ギャラリー")].concat(["project", "tag", "more", "album", "text"].filter(k => want[k] !== undefined).map(k => (k === "tag" ? "#" : "") + want[k])).join(sep);
        if (inPocket(path)) return L.t("ポケット") + sep + (pocket.name ?? "") + (looking && entries.length ? "   " + L.t("ドライブの中をさがしています…") : "");
        if (inside) return [L.t("ポケット")].concat(path.slice(dirOf(inside.at).length + 1).split("/").slice(-2)).join(sep);
        if (tab < tabs.length && path !== tabs[tab].path && path !== pockets) return [L.t("ファイル")].concat((path.startsWith(tabs[tab].path) ? path.slice(tabs[tab].path.length) : path).replace(/^\//, "").split("/").slice(-2)).join(sep);
        return L.t("ファイル");
    }
    function toggleOrder() { newest = !newest; m.sound("ok"); const f = m.focusItem; keep = m.alive(f) ? f.info.id ?? "" : ""; showDir(path); }

    // --- choosing several
    function mark(i) {
        if (path === pockets && !isPhotos) return;
        const id = entries[i].id, n = Object.assign({}, marks);
        if (n[id]) delete n[id]; else n[id] = true;
        markFrom = i;
        showMarks(n);
    }
    function markAll() { if (path !== pockets || isPhotos) showMarks(m.dict(entries.map(e => [e.id, true]))); }
    function showMarks(n) {
        marks = n;
        for (const o of cells()) { const on = !!marks[o.info.id]; if (o.selected !== on) o.selected = on; }
        m.redrawTop(); m.redrawHints();
    }
    function chosen(e) { return marks[e.id] ? entries.filter(x => marks[x.id]) : [e]; }        // a menu on one of the chosen is about all of them
    function inList(p) { return { x: p.x - scroll.x, y: p.y - scroll.y + scroll.scroll }; }
    function inView(p) { return p.x >= scroll.x && p.x < scroll.x + scroll.width && p.y >= scroll.y && p.y < scroll.y + scroll.height; }
    function fileAt(p) {
        if (!inView(p)) return null;
        const q = inList(p), x = q.x - 24, y = q.y - 24;
        return cells().find(o => x >= o.x && y >= o.y && x < o.x + o.width && y < o.y + o.height) ?? null;
    }
    function key(e) {
        if (!onPage() || m.overlay) return false;
        if (hand.length) { if (e.key === Qt.Key_Escape) letGo(); return true; }        // one thing at a time
        if (e.key === Qt.Key_A && e.ctrl && entries.length) { markAll(); return true; }
        return false;
    }
    function input(e) {
        if (!scroll) return;
        if (!onPage() || m.overlay) { dropBand(); letGo(); return; }
        const left = (e.buttons & 1) !== 0;
        if (e.t === "move") {
            if (grabAt) {
                if (!left || !m.alive(grabItem)) letGo();
                else if (hand.length) handMove(e);
                else if (Math.hypot(e.x - grabAt.x, e.y - grabAt.y) > 14) handStart(grabItem.info, grabItem, e);
            } else if (bandAt) {
                if (!left) dropBand();
                else { const q = inList(e); if (band || Math.hypot(q.x - bandAt.x, q.y - bandAt.y) > 14) pullBand(e); }
            }
            return;
        }
        if (e.button !== 1) return;
        if (e.t === "up") { dropBand(); if (hand.length) handRelease(e); letGo(); return; }
        const list = path === pockets && !isPhotos;
        if (m.hovered && m.hovered.x === scroll.width - 8) return;                      // the scroll bar
        const on = list ? null : fileAt(e);
        if (on && !e.ctrl && !e.shift) { grabAt = { x: e.x, y: e.y }; grabItem = on; }      // on a file: it is picked up. Beside one: a rectangle.
        else if (!list && Math.abs(e.y - scroll.y - scroll.height / 2) < scroll.height / 2 && e.x < scroll.x + scroll.width - 24) {
            bandAt = inList(e);             // from the margins beside the list as well
            bandKept = e.ctrl || e.shift ? Object.assign({}, marks) : {};
        }
    }
    function letGo() { grabAt = null; grabItem = null; handStop(); }
    function pullBand(p) {
        if (!band) { band = bandC.createObject(root); m.banding = true; }
        const q = inList(p), a = { x: Math.min(q.x, bandAt.x), y: Math.min(q.y, bandAt.y), x2: Math.max(q.x, bandAt.x), y2: Math.max(q.y, bandAt.y) };
        const top = Math.max(0, a.y - scroll.scroll), left = Math.max(0, a.x);
        band.x = scroll.x + left; band.y = scroll.y + top;
        band.width = Math.max(0, Math.min(scroll.width, a.x2) - left); band.height = Math.max(0, Math.min(scroll.height, a.y2 - scroll.scroll) - top);
        const n = Object.assign({}, bandKept);
        cells().forEach((o, i) => { const x = o.x + 24, y = o.y + 24; if (x < a.x2 && y < a.y2 && x + o.width > a.x && y + o.height > a.y) { n[entries[i].id] = true; markFrom = i; } });
        if (JSON.stringify(n) !== JSON.stringify(marks)) showMarks(n);
    }
    function process(dt) {
        // Held at the edge, the list moves on under the rectangle.
        if (!band || !m.pointer) return;
        const y = m.pointer.y - scroll.y, push = Math.min(y - 50, 0) + Math.max(y - scroll.height + 50, 0);
        if (push) { scroll.send(scroll.goal + push * 14 * dt); pullBand(m.pointer); }
    }
    function dropBand() {
        bandAt = null;
        if (!band) return;
        m.free(band); band = null;
        m.after(0, () => m.banding = false);        // the release still reaches the file under the pointer, and must not open it
    }

    // --- a file held with the mouse: a small copy follows the pointer, and the pockets line up at the bottom to drop it on.
    // Nothing is moved by this. Let go anywhere else, or press Esc, and nothing has happened.
    function handStart(e, from, p) {
        hand = chosen(e);
        m.banding = true;
        ghost = m.thing(m, "file", e.name, "", { width: 200, height: 170, focusable: false, mouse: false, info: { kind: e.kind }, tex: from.tex });
        ghost.z = 60;
        ghost.thumb = from.thumb;
        if (hand.length > 1) countC.createObject(ghost, { number: hand.length });
        handMove(p);
        const mine = ghost;
        m.api(["ls", pockets], d => { if (ghost === mine && m.alive(mine)) showShelf(d.entries ?? []); });
    }
    function showShelf(list) {
        // Two rows at most, so that the files stay in sight; "a new one" always has its place.
        const width = m.width - 2 * m.margin, made_ = [], last = L.wide(L.t("新しいポケット"), 180, 100);
        let x = 24, row = 0;
        for (const p of list) {
            if (p.kind !== "pocket" || p.id === path) continue;
            const w = Math.min(L.wide(p.name, 160, 64), 340);
            if (x + w + (row === 1 ? last + 14 : 0) > width - 24) { if (row === 1) break; row = 1; x = 24; }
            made_.push([p.name, p, x, 58 + row * 88, w]);
            x += w + 14;
        }
        if (x + last > width - 24) { row++; x = 24; }
        made_.push(["+  " + L.t("新しいポケット"), null, x, 58 + row * 88, last]);
        const h = 156 + row * 88, y = m.height - 90 - h, o = shelfC.createObject(m, { x: m.margin, y: y + 40, width: width, height: h, opacity: 0 });
        shelf = o;
        m.words(o, L.t("ポケットに落とすと入ります。ファイルは元の場所のままです"), [28, 14, width - 56, 34], 22);
        chips = made_.map(c => [m.thing(o, "tab", c[0], "", { focusable: false, mouse: false, x: c[2], y: c[3], width: c[4], height: 74 }), c[1]]);
        m.tween(0.16, m.cubic, k => { if (m.alive(o)) { o.y = y + 40 * (1 - k); o.opacity = Math.min(1, k * 1.2); } });
    }
    function handMove(p) {
        ghost.x = p.x + 18; ghost.y = p.y + 14;
        for (const c of chips) {
            const r = m.rect(c[0]), on = p.x >= r.x - 7 && p.y >= r.y - 7 && p.x < r.x + r.w + 7 && p.y < r.y + r.h + 7;
            if (c[0].selected !== on) { c[0].selected = on; if (on) m.sound("move"); }
        }
    }
    function handRelease(p) {
        handMove(p);
        const ids = hand.map(e => e.id), hit = chips.find(c => c[0].selected), to = hit ? hit[1] : null;
        handStop();
        if (!hit) return;
        m.sound("ok");
        guest = null;
        if (to) put(to, ids); else newPocket(ids);
    }
    function handStop() {
        if (!hand.length) return;
        hand = []; chips = [];
        m.free(ghost); ghost = null;
        if (shelf) { m.free(shelf); shelf = null; }
        m.after(0, () => m.banding = false);
    }

    // --- the menu
    function menu(e) {
        if (e.kind === "new") press(entries.indexOf(e));
        else if (e.kind === "pocket") m.dialog(e.name, [[L.t("開く"), () => showDir(e.id), false], [L.t("ポケットの設定"), () => editPocket(e), false], [L.t("ポケットを消す"), () => dropPocket(e), false], [L.t("閉じる"), null, false]]);
        else fileMenu(e);
    }
    function files(list) { return list.every(x => x.kind !== "folder"); }
    function fileMenu(e) {
        // What is done often, and one way to all the rest.
        const held = inPocket(path) && !isPhotos, list = chosen(e), ids = list.map(x => x.id), b = [];
        if (clip && !isPhotos) b.push([L.f(held ? L.t("ここに入れる（%s）") : L.t("ここに貼り付ける（%s）"), short_(clip.name)), paste, false]);
        if (files(list)) b.push([L.t("スマホに送る"), () => share(list), false]);
        b.push([L.t("コピー"), () => take("copy", list), false]);
        if (held) b.push([L.t("ポケットから外す"), () => takeOut(list), false]);       // only taken out here, never deleted
        else {
            if (!isPhotos) b.push([L.t("移動する"), () => take("move", list), false]);
            b.push([L.t("ポケットに入れる"), () => choosePocket(ids), false]);
            const next = beside(list);
            b.push([L.t("ごみ箱に入れる"), () => work(ids, "trash", {}, next), true]);
        }
        b.push([L.t("そのほか…"), () => moreMenu(e), false]);
        m.dialog(nameOf(list), b);
    }
    function nameOf(list) { return list.length === 1 ? list[0].name : L.f(L.t("%d個を選択中"), list.length); }
    function moreMenu(e) {
        const held = inPocket(path) && !isPhotos, list = chosen(e), one = list.length === 1, ids = list.map(x => x.id), b = [];
        if (one && e.kind !== "folder") b.push([L.t("アプリで開く"), () => m.openFile(e), false]);
        if (one && (isPhotos || held)) b.push([L.t("入っているフォルダーを見る"), () => m.files.reveal(e.id), false]);
        if (one) b.push([L.t("名前を変える"), () => m.ask(L.t("新しい名前"), e.name, t => work([e.id], "rename", { pairs: [[e.id, t]] })), false]);
        else b.push([L.t("まとめて名前を変える"), () => m.forms.rename(list, p => work(ids, "rename", { pairs: p })), false]);
        b.push([L.t("タグとプロジェクト"), () => tag(list), false]);
        if (!held && targets(list).length) b.push([L.t("ほかの形式に変換"), () => chooseFormat(list), false]);
        if (!isPhotos && !held) b.push([L.t("ZIPで圧縮"), () => { m.toast(L.t("圧縮しています…"), "busy"); work(ids, "zip"); }, false]);
        if (m.cfg.phone !== "" && m.cfg.phones > 1 && files(list)) b.push([L.t("ほかのスマホに送る"), () => share(list, true), false]);
        b.push([L.t("プロパティ"), () => m.api(["files", "details", JSON.stringify({ paths: ids })], d => { if (d.ok && !m.overlay) m.forms.details(list, d, () => tag(list)); }), false]);
        if (Host.pad) {
            // With a mouse and keyboard: Ctrl+click or a rectangle, and Ctrl+Shift+N.
            b.push([marks[e.id] ? L.t("選択を外す") : L.t("選択する"), () => mark(entries.indexOf(e)), false]);
            if (!isPhotos && !held) b.push([L.t("新しいフォルダーを作る"), newFolder, false]);
        }
        m.dialog(L.f(L.t("ほかの操作（%s）"), short_(nameOf(list))), b);
    }
    readonly property string failed: L.t("うまくいきませんでした。もう一度試してください")
    function editPocket(e, done) {
        m.api(["files", "known", "{}"], k => {
            if (m.overlay) return;
            m.forms.pocket(e, k, d => m.api(["files", "pocket-save", JSON.stringify(d)], r => {
                if (!r.ok) m.toast(r.error ?? failed, "error");
                else if (done) done(r);
                else { keep = r.path; showDir(path); }
            }));
        });
    }
    function dropPocket(e) {
        m.dialog(L.t("ポケットを消します（中のファイルは残ります）"), [[L.t("やめる"), null, false], [L.t("ポケットを消す"), () => m.api(["files", "pocket-drop", JSON.stringify({ id: e.id })], r => {
            m.toast(r.ok ? L.t("ポケットを消しました。ファイルはそのままです") : r.error ?? failed, r.ok ? "done" : "error");
            showDir(pockets);
        }), false]]);
    }
    function choosePocket(ids, from) {
        guest = from ?? null;
        m.api(["ls", pockets], d => {
            if (m.overlay) return;
            // As many as the window has room for; the rest are on their own page.
            const b = (d.entries ?? []).filter(p => p.kind === "pocket").slice(0, 10).map(p => [short_(p.name), () => put(p, ids), false]);
            b.push([L.t("新しいポケット"), () => newPocket(ids), false]);
            b.push([L.t("やめる"), () => seeOff(""), false]);
            m.dialog(L.t("どのポケットに入れますか？"), b);
            m.overlay.cancel = () => seeOff("");
        });
    }
    function newPocket(ids) { editPocket(null, r => m.api(["ls", r.path], n => put(n.pocket, ids))); }
    function put(p, ids) {
        if (!p || !p.id) return;
        if (p.all || p.rules.length === 1) { work(ids, "put", { id: p.id }); return; }
        // Any of several will do, so only the user knows which one this is.
        const b = p.rules.slice(0, 11).map(r => [r[0] === "more" ? short_(r[1]) : (r[0] === "project" ? L.t("プロジェクト") : L.t("タグ")) + ": " + short_(r[1]), () => work(ids, "put", { id: p.id, rule: r }), false]);
        b.push([L.t("やめる"), () => seeOff(""), false]);
        m.dialog(L.t("どれを付けますか？"), b);
        m.overlay.cancel = () => seeOff("");
    }
    function seeOff(told) {
        // Files dropped by an app: back to that app, which the message has to lie above.
        if (!guest) return;
        const id = guest.back ?? "";
        if (!told && guest.saved) told = L.t("「ダウンロード」に保存しました");
        guest = null;
        if (!id) { if (told) m.toast(told); return; }
        if (told) m.link.cmd("tell:" + told);
        m.switchTo(id);
    }
    function takeOut(list) { work(list.map(x => x.id), "take", { id: path }, beside(list)); }
    function tag(list) { m.api(["files", "known", "{}"], k => { if (!m.overlay) m.forms.label(list, k, d => work(list.map(x => x.id), "label", d)); }); }
    function targets(list) {
        // [extension, name] that at least one of them can become.
        const to = [["png", "PNG", ["image"]], ["jpg", "JPG", ["image"]], ["webp", "WebP", ["image"]], ["mp4", L.t("MP4（動画）"), ["video"]], ["mp3", L.t("MP3（音だけ）"), ["video", "audio"]], ["wav", L.t("WAV（音だけ）"), ["video", "audio"]]];
        const ext = n => n.includes(".") ? n.split(".").pop().toLowerCase() : "";
        return to.filter(t => list.some(x => t[2].includes(x.kind) && ext(x.name) !== t[0]));
    }
    function chooseFormat(list) {
        const b = targets(list).map(t => [t[1], () => { m.toast(L.f(L.t("%sに変換しています…"), t[0].toUpperCase()), "busy"); work(list.map(x => x.id), "convert", { to: t[0] }); }, false]);
        b.push([L.t("やめる"), null, false]);
        m.dialog(L.t("どの形式に変換しますか？"), b);
    }

    // --- sending to a phone (KDE Connect)
    function shareCurrent() {
        const f = m.focusItem;
        if (m.overlay) share([entries[viewAt]]);
        else if (Object.keys(marks).length) share(entries.filter(x => marks[x.id]));
        else if (m.alive(f) && f.kind === "file") share([f.info]);
        else m.toast(L.t("送るファイルを選んでください"), "note");
    }
    function share(e, ask) {
        if (e.some(x => ["folder", "pocket", "new"].includes(x.kind))) { m.toast(L.t("フォルダーは送れません。中のファイルを選んでください"), "note"); return; }
        if (m.cfg.phone !== "" && !ask) {
            // Always the same phone: one press is enough.
            m.toast(L.t("スマホを探しています…"), "busy");
            m.api(["phones"], d => {
                const list = d.devices ?? [], p = list.find(p => p.id === m.cfg.phone && p.paired && p.share);
                if (p) send(e, p, 0); else if (!m.overlay) choosePhone(e, list);
            });
            return;
        }
        m.dialog(L.t("スマホを探しています…"), [[L.t("やめる"), null, false]]);
        const o = m.overlay;
        m.api(["phones"], d => { if (m.overlay !== o) return; m.closeOverlay(); choosePhone(e, d.devices ?? []); });       // or given up meanwhile
    }
    function choosePhone(e, list) {
        const b = list.filter(p => p.paired && p.share).map(p => [L.f(L.t("%s に送る"), short_(p.name)), () => { m.cfg.phone = p.id; m.save(); send(e, p, 0); }, false]), ready = b.length;
        if (ready) { m.cfg.phones = ready; m.save(); }
        for (const p of list) if (!p.paired) b.push([L.f(L.t("%s を登録する"), short_(p.name)), () => pair(e, p), false]);
        if (!ready) b.push([L.t("もう一度探す"), () => share(e), false]);
        b.push([L.t("やめる"), null, false]);
        if (ready) m.dialog(e.length === 1 ? L.f(L.t("「%s」を送る"), short_(e[0].name)) : L.f(L.t("%d個を送る"), e.length), b);
        else if (list.length) m.dialog(L.t("登録するスマホを選んでください"), b);
        else { m.dialog(L.t("スマホが見つかりません"), b); m.toast(L.t("スマホでKDE Connectを開き、同じWi-Fiにつないでください"), "note"); }
    }
    function send(e, p, at) {
        m.toast(L.f(L.t("%s に送っています…%s"), p.name, e.length > 1 ? L.f(L.t("（%d / %d）"), at + 1, e.length) : ""), "busy");
        m.api(["share", p.id, e[at].id], d => {
            if (d.ok && at + 1 < e.length) { send(e, p, at + 1); return; }
            m.toast(d.ok ? L.f(L.t("%s へ送信しました。スマホの通知を確認してください"), p.name) : L.t("送れませんでした。スマホの接続を確かめてください"), d.ok ? "done" : "error");
        });
    }
    function pair(e, p) {
        m.dialog(L.t("スマホの画面で許可してください"), [[L.t("やめる"), null, false]]);
        const o = m.overlay;
        m.api(["pair", p.id], d => {
            if (m.overlay !== o) return;
            m.closeOverlay();
            if (d.ok) { p.paired = p.share = true; choosePhone(e, [p]); }
            else m.toast(L.t("登録できませんでした。スマホの画面を確かめてください"), "error");
        });
        m.after(1.2, () => m.api(["pair-code", p.id], d => { if (m.overlay === o && d.code) o.label.text = L.f(L.t("スマホで許可（番号 %s）"), d.code); }));
    }
    function pageMenu() {
        // For an empty folder, where there is nothing to open a menu on.
        if (path === pockets) return;
        const b = [], held = inPocket(path);
        if (clip) b.push([L.f(held ? L.t("ここに入れる（%s）") : L.t("ここに貼り付ける（%s）"), short_(clip.name)), paste, false]);
        if (held) b.push([L.t("ポケットの設定"), () => editPocket(pocket), false]); else b.push([L.t("新しいフォルダーを作る"), newFolder, false]);
        b.push([L.t("閉じる"), null, false]);
        m.dialog(held ? pocket.name ?? "" : path.split("/").pop(), b);
    }
    function short_(t) { return t.length < 16 ? t : t.slice(0, 14) + "…"; }
    function beside(list) {
        // Which one to stand on when these are gone.
        const ids = list.map(x => x.id);
        let last = "", passed = false;
        for (const e of entries) { if (ids.includes(e.id)) passed = true; else if (passed) return e.id; else last = e.id; }
        return last;
    }
    function take(op, list) {
        clip = { op, paths: list.map(x => x.id), name: list.length === 1 ? list[0].name : L.f(L.t("%d個"), list.length) };
        showMarks({});
        if (op === "move") { m.toast(L.t("入れたいフォルダーを開いて、メニューから「ここに貼り付ける」を選んでください"), "note"); return; }
        // On the real clipboard too, for other apps and the suggestions while typing.
        m.api(["clips", "files", JSON.stringify({ paths: clip.paths })], d => m.toast(d.ok ? L.t("コピーしました。ほかのアプリでは Ctrl+V、フォルダーではメニューの「ここに貼り付ける」") : L.t("コピーしました。フォルダーのメニューから「ここに貼り付ける」を選んでください")));
    }
    function paste() {
        const c = clip;
        if (c.op === "move") clip = null;
        if (inPocket(path)) { put(pocket, c.paths); return; }
        m.toast(L.t("貼り付けています…"), "busy");
        work(c.paths, c.op, { to: path });
    }
    function copyCurrent() { const f = m.focusItem; if (m.alive(f) && f.kind === "file" && !["pocket", "new"].includes(f.info.kind)) take("copy", chosen(f.info)); }
    function pasteOutside() {
        // Ctrl+V: files copied in any app. In a pocket they get its attribute and stay where they are.
        if (path === pockets) return;
        const at = path;
        m.api(["clips", "files-now"], d => {
            const found = d.files ?? [];
            if (at !== path || m.overlay) return;
            if (clip && (!found.length || JSON.stringify(found) === JSON.stringify(clip.paths))) paste();      // our own, which may also be a move
            else if (!found.length) m.toast(L.t("コピーしたファイルがありません"), "note");
            else arrive(found);
        });
    }
    function arrive(found) {
        // From another app, onto the open page.
        guest = null;
        if (inPocket(path)) { put(pocket, found); return; }
        m.toast(L.t("貼り付けています…"), "busy");
        work(found, "copy", { to: path });
    }
    function newFolder() { m.ask(L.t("フォルダーの名前"), L.t("新しいフォルダー"), t => callFiles(["file", "mkdir", path, t], "mkdir", ""), true); }
    function work(ids, op, more_, focus_) { callFiles(["files", op, JSON.stringify(Object.assign({ paths: ids }, more_ ?? {}))], op, focus_ || ids[0]); }
    function callFiles(args, op, focus_) {
        const here = path;
        m.api(args, d => {
            if (!d.ok) { m.toast(d.error ?? failed, "error"); return; }
            let t = ({unmove: L.t("元に戻しました"), restore: L.t("元に戻しました"), relabel: L.t("元に戻しました"), trash: L.t("ごみ箱に入れました"), rename: L.t("名前を変えました"), mkdir: L.t("フォルダーを作りました"), copy: L.t("コピーしました"), move: L.t("移動しました"), zip: L.t("ZIPにまとめました"), convert: L.t("変換しました"), label: L.t("タグを保存しました"), put: L.t("ポケットに入れました"), take: L.t("ポケットから外しました。ファイルは元の場所にあります")})[op];
            if ((d.count ?? 1) > 1) t = L.f(({unmove: L.t("%d個を元に戻しました"), restore: L.t("%d個を元に戻しました"), relabel: L.t("%d個を元に戻しました"), trash: L.t("%d個をごみ箱に入れました"), rename: L.t("%d個の名前を変えました"), mkdir: L.t("%d個のフォルダーを作りました"), copy: L.t("%d個をコピーしました"), move: L.t("%d個を移動しました"), zip: L.t("%d個をZIPにまとめました"), convert: L.t("%d個を変換しました"), label: L.t("%d個のタグを保存しました"), put: L.t("%d個をポケットに入れました"), take: L.t("%d個をポケットから外しました。ファイルは元の場所にあります")})[op], d.count);
            const bad = (d.failed ?? 0) > 0, lost = (d.lost ?? 0) > 0, way = d.undo ?? [];
            if (bad) t += L.f(L.t("（%d個はできませんでした）"), d.failed);
            if (lost) t += L.t("。このドライブではタグなどが消えます");
            let back = null;
            if ((d.backs ?? []).length) back = () => callFiles(["files", "unmove", JSON.stringify({ backs: d.backs })], "unmove", "");
            if (way.length && op === "trash") back = () => callFiles(["files", "restore", JSON.stringify({ pairs: way })], "restore", "");
            else if (way.length && (op === "take" || op === "put")) back = () => callFiles(["files", "relabel", JSON.stringify({ was: way })], "relabel", way[0][0]);
            if (op === "put" && guest && guest.back) { seeOff(t); return; }
            m.toast(t, lost || bad ? "note" : "done", back);
            if (op !== "label") marks = {};
            if (m.overlay && onPage()) return;                  // busy with something else by now; it is listed afresh later
            if (isPhotos) { keep = focus_; loadPhotos(); }
            else if (path === here && onPage()) { keep = d.path || focus_; showDir(path); }
        });
    }
    function reveal(p) {
        const goThere = () => {
            let best = -1;
            tab = 0;
            tabs.forEach((t, i) => { if (p.startsWith(t.path + "/") && t.path.length > best) { best = t.path.length; tab = i; } });
            markTab();
            path = dirOf(p);
            inside = null;
            m.go("files");
            keep = p;
        };
        if (tabs.length) { goThere(); return; }
        m.api(["places"], d => { icons = d.icons ?? {}; setTabs(d.places ?? []); goThere(); });
    }

    // --- one picture, full screen
    function fitRect(w, h) {
        const k = Math.min(w > 480 ? 1 : 4, m.width / w, (m.height - 96) / h);
        return { x: (m.width - w * k) / 2, y: (m.height - 96 - h * k) / 2, w: w * k, h: h * k };
    }
    function put_(p, r) { p.x = r.x; p.y = r.y; p.width = r.w; p.height = r.h; }
    function addPic(path_) { const p = picC.createObject(viewer, { path: path_ }); viewPics = viewPics.concat([p]); return p; }
    function dropPics() { for (const o of viewPics) m.free(o); viewPics = []; }
    function whenReady(p, f) { if (!m.alive(p)) return; if (p.ready || p.failed) f(p.ready); else m.settled(() => whenReady(p, f)); }
    function peek() { const i = entries.indexOf(m.focusItem.info); if (i >= 0) openViewer(i, true); }
    function note(t, big) {
        // Words where a picture would be: the start of a text, or that there is nothing to show.
        dropPics();
        const w = Math.min(1200, m.width - 200), h = big ? m.height - 260 : 160;
        viewPics = [cardC.createObject(viewer, { width: w, height: h, x: (m.width - w) / 2, y: big ? 130 : (m.height - 160) / 2, text: t, big: big })];
    }
    function showOther(i, pic) {
        if (pic.startsWith("3d:")) pic = pic.slice(3, pic.indexOf(".jpg:") + 4);
        const words_ = () => { const w = Host.beginning(entries[i].id); note(w || L.t("中を見られない種類です。Enterでアプリを開きます"), w !== ""); };
        if (!Host.readable(pic)) { words_(); return; }
        const old = viewPics;
        viewPics = [];
        const p = addPic(pic);
        whenReady(p, ok => { for (const o of old) m.free(o); if (!ok) { words_(); return; } put_(p, fitRect(p.pw * 100, p.ph * 100)); });
    }
    function openViewer(i, every) {
        peeking = every;
        const cell = cells()[i];
        m.showOverlay("Viewer");
        const o = m.overlay;
        o.color = "transparent";
        m.tween(0.2, m.line, k => { if (m.alive(o)) o.color = Qt.rgba(0.06 * k, 0.06 * k, 0.07 * k, 0.98 * k); });
        viewer = m.thing(o, "viewer", "", "");
        viewer.width = Qt.binding(() => m.width); viewer.height = Qt.binding(() => m.height);
        viewer.moved = step;
        viewer.options = () => menu(entries[viewAt]);
        viewer.pressed = () => { const e = entries[viewAt]; m.closeOverlay(); m.openFile(e); };
        viewPics = [];
        m.quiet = true;
        m.grab(viewer);
        if (cell.thumb && cell.art && cell.art.ready) {
            const p = addPic(cell.thumb), from = m.rect(cell), to = fitRect(cell.art.pw * 100, cell.art.ph * 100);
            put_(p, from);
            m.tween(0.24, m.cubic, k => { if (m.alive(p)) put_(p, m.stage.lerp(from, to, k)); });
        }
        o.cancel = shrink;
        showPicture(i, 0);
    }
    function shows(e) { return e.kind === "image" || peeking && !["folder", "pocket", "new"].includes(e.kind); }
    function step(d) {
        if (d === 0) { m.back(); return; }
        let i = viewAt + d;
        while (i >= 0 && i < entries.length && !shows(entries[i])) i += d;
        if (i < 0 || i >= entries.length) return;
        m.sound("move");
        showPicture(i, d);
    }
    function showPicture(i, d) {
        viewAt = i;
        const e = entries[i], v = viewer, w = win.width, h = win.height, here = () => m.alive(v) && viewer === v && viewAt === i;
        v.title = e.name;
        m.api(["scaled", w, h, e.id], r => {
            if (!here()) return;
            const pic = (r.files ?? {})[e.id] ?? "";
            if (e.kind !== "image") { showOther(i, pic); return; }
            if (!Host.readable(pic)) { m.toast(L.t("この画像は表示できません"), "error"); return; }
            m.after(d === 0 ? 0.25 : 0, () => {
                if (!here()) return;
                const old = viewPics;
                viewPics = [];
                const p = addPic(pic);
                p.opacity = 0;
                whenReady(p, ok => {
                    if (!ok) { m.toast(L.t("この画像は表示できません"), "error"); return; }
                    const to = fitRect(p.pw, p.ph), was = old.map(o => m.alive(o) ? o.x : 0);
                    put_(p, to);
                    m.tween(0.2, m.cubic, k => {
                        if (m.alive(p)) p.x = to.x + d * 160 * (1 - k);
                        if (d) old.forEach((o, n) => { if (m.alive(o)) o.x = was[n] - d * 160 * k; });
                    }, () => { for (const o of old) m.free(o); });
                    m.tween(0.14, m.cubic, k => { if (m.alive(p)) p.opacity = k; for (const o of old) if (m.alive(o)) o.opacity = 1 - k; });
                });
                // Have the neighbour ready before it is asked for.
                const next = entries[i + (d || 1)];
                if (next && next.kind === "image") m.api(["scaled", w, h, next.id]);
            });
        });
    }
    function shrink() {
        // The picture goes back into its place in the grid.
        while (made <= viewAt) addChunk();
        const cell = cells()[viewAt];
        m.quiet = true;
        m.grab(cell);
        if (!cell.thumb || !cell.art || !cell.art.ready) return;
        const from = fitRect(cell.art.pw * 100, cell.art.ph * 100), p = picC.createObject(m, { path: cell.thumb });
        p.z = 6;
        put_(p, from);
        m.settled(() => m.settled(() => {
            if (!m.alive(cell)) { m.free(p); return; }
            const to = m.rect(cell);
            m.tween(0.2, m.cubic, k => put_(p, m.stage.lerp(from, to, k)), () => m.tween(0.08, m.line, k => p.opacity = 1 - k, () => m.free(p)));
        }));
    }
}
