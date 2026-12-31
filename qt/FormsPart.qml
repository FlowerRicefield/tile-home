import QtQuick

// The same as forms.gd: the panels that need more than a list of buttons.
QtObject {
    id: s
    property var m
    property Component panelC: Component { Rectangle { property bool dead: false; radius: 32; color: s.m.col.bg } }

    function panel(title, w, h) {
        m.showOverlay("Dialog");
        const o = m.overlay, p = panelC.createObject(o, { width: w, height: h, x: Qt.binding(() => Math.round((o.width - w) / 2)), y: Qt.binding(() => Math.round((o.height - h) / 2)) });
        o.panel = p;
        m.words(p, title, [60, 36, w - 120, 50], 32, true, { horizontalAlignment: Text.AlignHCenter });
        return p;
    }
    function field(p, x, y, w, h, value, hint) { const e = m.field(p, x, y, w, h, { hint: hint }); e.text = value; return e; }
    function button(p, x, y, w, h, t, done, kind) { const i = m.thing(p, kind ?? "button", t, "", { x: x, y: y, width: w, height: h }); i.pressed = done; return i; }
    function join(l) { return (l ?? []).join(L.t("、")); }

    // --- many names at once
    function ending(e) { const dot = e.name.lastIndexOf("."); return dot > 0 && e.kind !== "folder" ? e.name.slice(dot) : ""; }
    function stem(e) { const x = ending(e); return x ? e.name.slice(0, -x.length) : e.name; }
    function newNames(mode, list, a, b) {
        if (mode === 0) {
            const from = /^[+-]?\d+$/.test(b) ? parseInt(b) : 1, digits = Math.max(b.startsWith("0") ? b.length : 1, String(from + list.length - 1).length);
            return list.map((e, i) => a + String(from + i).padStart(digits, "0") + ending(e));
        }
        if (mode === 1) return list.map(e => (a ? stem(e).split(a).join(b) : stem(e)) + ending(e));
        return list.map(e => a + stem(e) + b + ending(e));
    }
    function rename(list, done) {
        const modes = [L.t("番号をつける"), L.t("文字を置きかえる"), L.t("文字を足す")], names = [[L.t("名前"), L.t("最初の番号")], [L.t("さがす文字"), L.t("置きかえる文字")], [L.t("前に足す"), L.t("後ろに足す")]];
        let pick = null;
        const p = panel(L.f(L.t("%d個の名前を変える"), list.length), 1160, 780), heads = [], boxes = [], lines = [];
        let mode = 0;
        for (let i = 0; i < 2; i++) { heads.push(m.words(p, "", [60 + i * 530, 196, 510, 34], 22)); boxes.push(field(p, 60 + i * 530, 234, 510, 76, "", "")); }
        for (let i = 0; i < 5; i++) lines.push(m.words(p, "", [80, 342 + i * 48, 1000, 44], 24));
        const now = () => newNames(mode, list, boxes[0].text, boxes[1].text);
        const show = () => {
            const n = now();
            lines.forEach((l, i) => l.text = i < list.length ? list[i].name + "   →   " + n[i] : "");
            if (list.length > 5) lines[4].text = L.f(L.t("ほか %d個"), list.length - 4);
        };
        const ok = () => { const n = now(), pairs = list.map((e, i) => [e.id, n[i], e.name]).filter(x => x[1] !== x[2]).map(x => x.slice(0, 2)); m.closeOverlay(); if (pairs.length) done(pairs); };
        button(p, 600, 640, 500, 84, L.t("名前を変える"), ok);
        button(p, 60, 640, 500, 84, L.t("やめる"), m.closeOverlay);
        const tabs = modes.map((t, i) => button(p, 60 + i * 350, 112, 340, 60, t, () => pick(i), "tab"));
        pick = i => {
            mode = i;
            tabs.forEach((t, k) => t.selected = k === i);
            heads.forEach((h, k) => h.text = names[i][k]);
            const base = stem(list[0]).replace(/\d+$/, "");
            boxes[0].text = i ? "" : base === stem(list[0]) ? base + " " : base;
            boxes[1].text = i ? "" : "1";
            show();
        };
        for (const b of boxes) { b.changed = show; b.submitted = ok; }
        pick(0);
        m.grab(boxes[0]);
        boxes[0].all();
    }

    // --- tags and project
    function splitTags(t) {
        const res = [];
        for (let x of t.replace(/[、，]/g, ",").split(",")) { x = x.trim().replace(/^#/, ""); if (x && !res.includes(x)) res.push(x); }
        return res;
    }
    function splitMore(t) {
        // "key: value"; one that is not comes back as it was typed, without ": ".
        return splitTags(t).map(x => {
            const y = x.replace(/：/g, ":"), i = y.indexOf(":"), a = y.slice(0, i).trim(), b = y.slice(i + 1).trim();
            return i >= 0 && a && b ? a + ": " + b : x.replace(/: /g, ":");
        });
    }
    function moreWrong(list) {
        for (const x of list) if (!x.includes(": ")) { m.toast(L.f(L.t("「%s」は「取引先: A社」のような形で書いてください"), x), "note"); return true; }
        return false;
    }
    function moreButton(p, y, done) { const w = L.wide(L.t("＋ ほかの属性"), 160, 48); button(p, 1100 - w, y, w, 46, L.t("＋ ほかの属性"), done, "tab"); }      // whoever does not need it only ever sees this button
    function deepShow(i, on) { i.title = (on ? "✓  " : "") + L.t("フォルダーの中身すべてにも付ける"); i.selected = on; }
    function wire(boxes, sync, ok) { for (const b of boxes) { b.changed = sync; b.submitted = ok; } }
    function label(list, known, done, typed) {
        const common = k => (list[0][k] ?? []).filter(t => list.every(e => (e[k] ?? []).includes(t)));
        const had = common("tags"), hadMore = common("more"), open = !!typed || (known.more ?? []).length > 0 || list.some(e => e.more), w = open ? 510 : 1040;
        const mixed = list.some(e => JSON.stringify(e.projects ?? []) !== JSON.stringify(list[0].projects ?? [])), project = mixed ? "" : join(list[0].projects);
        const folders = list.some(e => e.kind === "folder"), h = folders ? 836 : 760;
        const p = panel(L.f(L.t("タグとプロジェクト（%s）"), list.length === 1 ? list[0].name : L.f(L.t("%d個"), list.length)), 1160, h);
        m.words(p, L.t("タグ（「、」か「,」で区切る）"), [60, 108, w, 34], 22);
        const tags = field(p, 60, 146, w, 76, typed ? typed.tags : join(had), L.t("例: 旅行、仕事"));
        const ax = open ? 590 : 60, ay = open ? 108 : 354;
        m.words(p, L.t("プロジェクトID"), [ax, ay, w, 34], 22);
        const proj = field(p, ax, ay + 38, w, 76, typed ? typed.project : project, mixed ? L.t("ばらばらです（入力すると全部そろえます）") : L.t("例: P-001"));
        const rows = [[known.tags ?? [], 238, tags], [known.projects ?? [], ay + 130, proj]];
        let more = null;
        if (open) {
            m.words(p, L.t("ほかの属性（「項目: 値」の形で書く）"), [60, 354, 1040, 34], 22);
            more = field(p, 60, 392, 1040, 76, join(hadMore), L.t("例: 取引先: A社、状態: 確認待ち"));
            rows.push([known.more ?? [], 484, more]);
        } else moreButton(p, 94, () => { const t = { tags: tags.text, project: proj.text }; m.closeOverlay(); label(list, known, done, t); });
        const sync = used(p, rows);
        let deep = folders;
        if (folders) { const i = button(p, 60, 568, 1040, 64, "", () => { deep = !deep; deepShow(i, deep); }, "tab"); deepShow(i, deep); }
        const ok = () => {
            const nowMore = open ? splitMore(more.text) : [];
            if (moreWrong(nowMore)) return;
            const now = splitTags(tags.text);
            let to = proj.text.trim();
            // Into the folders goes all that is written here, also what the folder itself has already.
            if (to === project && !(deep && to)) to = null;
            m.closeOverlay();
            done({ deep, add: deep ? now : now.filter(t => !had.includes(t)), remove: had.filter(t => !now.includes(t)), project: to,
                more: deep ? nowMore : nowMore.filter(t => !hadMore.includes(t)), less: hadMore.filter(t => !nowMore.includes(t)) });
        };
        wire([tags, proj].concat(open ? [more] : []), sync, ok);
        button(p, 60, h - 140, 500, 84, L.t("やめる"), m.closeOverlay);
        button(p, 600, h - 140, 500, 84, L.t("決定"), ok);
        const first = typed ? more : tags;
        m.grab(first);
        first.end();
    }
    function used(p, rows) {
        // Those used before, to press instead of typing: [[words, y, box]]. Returns what to call when a box changes.
        const all = [], sync = () => { for (const f of all) f(); }, split = (t, v) => t.includes(": ") ? splitMore(v) : splitTags(v);
        for (const [list, y, box] of rows) {
            let x = box.x;
            for (const t of list) {
                const w = Math.min(Host.width(true, t, 24) + 48, 300);
                if (x + w > box.x + box.width) break;
                const i = button(p, x, y, w, 56, t, () => { const now = split(t, box.text); box.text = join(now.includes(t) ? now.filter(v => v !== t) : now.concat([t])); sync(); }, "tab");
                all.push(() => i.selected = split(t, box.text).includes(t));
                x += w + 10;
            }
        }
        sync();
        return sync;
    }

    // --- a pocket: its name and what belongs in it
    function pocket(e, known, done, typed) {
        e = e ?? {};
        const open = !!typed || (known.more ?? []).length > 0 || !!e.more, w = open ? 510 : 1040, ax = open ? 590 : 60, ay = open ? 100 : 304;
        const p = panel(Object.keys(e).length ? L.t("ポケットの設定") : L.t("新しいポケット"), 1160, 960), t = typed ?? {};
        m.words(p, L.t("プロジェクト"), [60, 100, w, 34], 22);
        const proj = field(p, 60, 138, w, 76, t.projects ?? join(e.projects), L.t("例: 夏の旅行"));
        m.words(p, L.t("タグ（「、」か「,」で区切る）"), [ax, ay, w, 34], 22);
        const tags = field(p, ax, ay + 38, w, 76, t.tags ?? join(e.tags), L.t("例: 旅行、仕事"));
        const rows = [[known.projects ?? [], 230, proj], [known.tags ?? [], ay + 130, tags]];
        let more = null;
        if (open) {
            m.words(p, L.t("ほかの属性（「項目: 値」の形で書く）"), [60, 304, 1040, 34], 22);
            more = field(p, 60, 342, 1040, 76, join(e.more), L.t("例: 取引先: A社、状態: 確認待ち"));
            rows.push([known.more ?? [], 434, more]);
        }
        const sync = used(p, rows);
        m.words(p, L.t("2つ以上あるとき"), [60, 508, 1000, 34], 22);
        let all = t.all ?? e.all ?? false;
        const both = [[false, L.t("どれかに合うものを集める"), 60], [true, L.t("全部に合うものだけ集める"), 590]].map(k => button(p, k[2], 546, 510, 64, k[1], () => { all = k[0]; both.forEach((b, n) => b.selected = all === (n === 1)); }, "tab"));
        both.forEach((b, n) => b.selected = all === (n === 1));
        m.words(p, L.t("ポケットの名前"), [60, 636, 1000, 34], 22);
        const title = field(p, 60, 674, 1040, 76, t.name ?? e.name ?? "", L.t("空のままなら、プロジェクトやタグと同じ名前になります"));
        if (!open) moreButton(p, 86, () => { const n = { projects: proj.text, tags: tags.text, all, name: title.text }; m.closeOverlay(); pocket(e, known, done, n); });
        const ok = () => {
            const nowMore = open ? splitMore(more.text) : [];
            if (moreWrong(nowMore)) return;
            if (!splitTags(proj.text).length && !splitTags(tags.text).length && !nowMore.length) { m.toast(L.t("プロジェクトかタグを1つ以上入れてください"), "note"); return; }
            const res = { id: e.id ?? "", name: title.text, projects: proj.text, tags: tags.text, more: nowMore.join(","), all };
            m.closeOverlay();
            done(res);
        };
        wire([proj, tags, title].concat(open ? [more] : []), sync, ok);
        button(p, 60, 820, 500, 84, L.t("やめる"), m.closeOverlay);
        button(p, 600, 820, 500, 84, L.t("決定"), ok);
        const first = typed ? more : proj;
        m.grab(first);
        first.end();
    }

    // --- finding things in the gallery
    function filter(all, want, done) {
        const rows = [], wants = Object.keys(want).length > 0;
        for (const k of [["project", L.t("プロジェクト"), "projects"], ["tag", L.t("タグ"), "tags"], ["more", L.t("ほかの属性"), "more"], ["album", L.t("フォルダー"), ""]]) {
            const n = new Map();
            for (const e of all) for (const v of k[2] ? e[k[2]] ?? [] : [e.album]) if (v) n.set(v, (n.get(v) ?? 0) + 1);
            const names = Array.from(n.keys()).sort((a, b) => n.get(b) - n.get(a));      // the most used come first
            if (names.length) rows.push([k[0], k[1], names]);
        }
        const h = 380 + rows.length * 118, p = panel(L.t("さがす"), 1160, h), now = Object.assign({}, want);
        const box = field(p, 60, 112, 1040, 76, want.text ?? "", L.t("名前、タグ、プロジェクトID、フォルダー"));
        const ok = () => { delete now.text; if (box.text.trim()) now.text = box.text.trim(); m.closeOverlay(); done(now); };
        let y = 210;
        for (const r of rows) {
            m.words(p, r[1], [60, y, 600, 34], 22);
            let x = 60;
            const chips = [], sync = () => { for (const c of chips) c.selected = now[r[0]] === c.title; };
            for (const v of r[2]) {
                const w = Math.min(Host.width(true, v, 24) + 48, 320);
                if (x + w > 1100) break;
                chips.push(button(p, x, y + 40, w, 56, v, () => { if (now[r[0]] === v) delete now[r[0]]; else now[r[0]] = v; sync(); }, "tab"));
                x += w + 10;
            }
            sync();
            y += 118;
        }
        box.submitted = ok;
        button(p, 60, h - 124, 500, 84, wants ? L.t("すべて表示に戻す") : L.t("やめる"), () => { m.closeOverlay(); if (wants) done({}); });
        button(p, 600, h - 124, 500, 84, L.t("さがす"), ok);
        m.grab(box);
        box.end();
    }

    // --- properties
    function bytes(n) {
        const u = ["B", "KB", "MB", "GB", "TB"];
        let i = 0;
        while (n >= 1000 && i < 4) { n /= 1000; i++; }
        return (i === 0 || n >= 100 ? Math.trunc(n) : n.toFixed(1)) + " " + u[i];
    }
    function details(list, d, change) {
        const rows = [], one = list.length === 1, none = L.t("なし"), id = list[0].id;
        if (one) rows.push([L.t("場所"), id.slice(0, id.lastIndexOf("/")) || "/"]);
        rows.push([L.t("大きさ"), bytes(d.size)]);
        if (!one || list[0].kind === "folder") { const inner = d.folders - (one ? 1 : 0); rows.push([L.t("ファイル数"), L.f(L.t("%d個"), d.files) + (inner ? L.f(L.t("（フォルダー %d個）"), inner) : "")]); }
        const t = new Date(d.mtime * 1000);
        rows.push([L.t("最終更新日"), L.date(t, true) + "  " + t.getHours() + ":" + String(t.getMinutes()).padStart(2, "0")]);
        if (d.pixels !== undefined) rows.push([L.t("画像の大きさ"), d.pixels]);
        if (d.seconds !== undefined) rows.push([L.t("長さ"), Math.floor(d.seconds / 60) + ":" + String(Math.floor(d.seconds) % 60).padStart(2, "0")]);
        if (one) {
            rows.push([L.t("タグ"), d.tags ? join(d.tags) : none]);
            rows.push([L.t("プロジェクトID"), d.projects ? join(d.projects) : none]);
            // Its own row for each; more than fit are in the form.
            for (const x of (d.more ?? []).slice(0, 5)) rows.push([x.split(": ")[0], x.slice(x.indexOf(": ") + 2)]);
        }
        const h = 250 + rows.length * 62, p = panel(one ? list[0].name : L.f(L.t("%d個のプロパティ"), list.length), 960, h);
        rows.forEach((r, i) => { m.words(p, r[0], [70, 112 + i * 62, 260, 56], 24); m.words(p, r[1], [330, 112 + i * 62, 570, 56], 26, true); });
        m.quiet = true;
        button(p, 60, h - 116, 410, 84, L.t("タグなどを変える"), () => { m.closeOverlay(); change(); });
        m.grab(button(p, 490, h - 116, 410, 84, L.t("閉じる"), m.closeOverlay));
    }

    // --- a template for the clipboard
    function template(e, text, done) {
        const wordsToo = !e || e.what === "text", h = wordsToo ? 860 : 480, p = panel(L.t("テンプレート"), 1160, h);
        m.words(p, L.t("名前"), [60, 104, 500, 34], 22);
        const title = field(p, 60, 142, 510, 76, e ? e.title ?? "" : "", L.t("例: いつもの挨拶"));
        m.words(p, L.t("よみ（入力中にこの文字で見つかります）"), [590, 104, 510, 34], 22);
        const reading = field(p, 590, 142, 510, 76, e ? e.reading ?? "" : "", L.t("例: あいさつ"));
        let body = null;
        if (wordsToo) {
            m.words(p, L.t("貼り付ける文章"), [60, 236, 500, 34], 22);
            body = m.field(p, 60, 274, 1040, 440, { many: true });
            body.text = text;
        }
        const ok = () => {
            const a = { title: title.text.trim(), reading: reading.text.trim(), text: body ? body.text : "" };
            if (body && !a.text.trim()) { m.toast(L.t("貼り付ける文章を入れてください"), "note"); return; }
            if (!a.title) a.title = body ? a.text.trim().split("\n")[0].slice(0, 30) : e.name;
            m.closeOverlay();
            done(a);
        };
        title.submitted = () => m.grab(reading);
        reading.submitted = () => { if (body) m.grab(body); else ok(); };
        button(p, 60, h - 116, 500, 84, L.t("やめる"), m.closeOverlay);
        button(p, 600, h - 116, 500, 84, L.t("保存する"), ok);
        m.grab(title);
    }
}
