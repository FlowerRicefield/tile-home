import QtQuick

// The same as shell_link.gd: the line to backend/shell.py. Starts it, watches it, and does what it reports.
QtObject {
    id: k
    property var m
    property bool up: false
    property int unanswered: 0              // pings that shell.py has not answered
    property var falls: []                  // when shell.py ended by itself

    property Connections ears: Connections {
        target: Host
        function onShellLine(l) { let e; try { e = JSON.parse(l); } catch (x) { return; } if (e && typeof e === "object" && !Array.isArray(e)) k.on(e); }
        function onShellEnded() { k.ended(); }
    }
    function start() {
        Host.startShell();
        up = true;
        m.settings.sendPad();
        if (m.cfg.superkey) cmd("super:1");
    }
    function cmd(c) { if (up) Host.cmd(c); }
    function watch() {
        // It may also hang instead of ending. Six answers missing is half a minute.
        if (!up) return;
        if (unanswered >= 6) { unanswered = 0; Host.killShell(); return; }      // ended() starts the next one
        unanswered++;
        cmd("ping");
    }
    function restart() { falls = []; if (up) Host.killShell(); else start(); }
    // Without shell.py neither the Super key nor pads work, so it is started again. Its errors are in ~/.cache/tile-home/shell.log.
    function ended() {
        up = false;
        m.cursorOn = false;
        m.redrawHints(); m.redrawTop();
        const now = Date.now();
        falls = falls.filter(t => now - t < 60000).concat([now]);
        unanswered = 0;
        if (falls.length === 6) {
            console.error("shell.py keeps ending; see ~/.cache/tile-home/shell.log");
            m.api(["super-back"]);          // better KDE's Super key than none
            m.toast(L.t("ショートカットが使えません。直し続けています"), "error");
        }
        m.after(falls.length > 5 ? 20 : 0.5, () => {
            if (up) return;
            start();
            cmd("open:" + m.opened);
            cmd("where:" + m.page);
        });
    }
    function on(e) {
        m.log(JSON.stringify(e) + " page=" + m.page);
        const st = m.stage;
        switch (e.ev) {
        case "pong": unanswered = 0; break;
        case "ping": cmd("pong"); break;
        case "health": if (m.settings.healthCb) m.settings.healthCb(e); break;
        case "apps": m.reloadApps(); break;
        case "status": {
            delete e.ev;
            const was = m.stat.muted;
            m.stat = Object.assign({}, m.stat, e);
            if (e.windows) m.setWindows(e.windows);
            m.redrawTop();
            if (m.page === "stage" && was !== m.stat.muted) st.fillDock();      // only then: an app name in the bar may be being dragged
            break;
        }
        case "all":
            // Super twice: all apps, wherever that was.
            m.allAt = Date.now();
            if (m.page === "stage") st.leave(false);
            if (m.page !== "apps" || m.overlay) m.go("apps");
            break;
        case "stage": {
            // The first of two presses may have started an app on its way back.
            if (m.page === "apps" && Date.now() - m.allAt < 800) return;
            m.lastPage = "";
            const a = m.appFor(e.cls);
            if (m.page !== "stage") {
                if (m.overlay) m.closeOverlay();
                st.setCard(a, e.title);
                m.go("stage");
                st.place(st.card, st.area());
            } else if (st.app !== a || a.id === undefined) { st.setCard(a, e.title); st.place(st.card, st.area()); }
            st.id_ = e.id;
            st.title_ = e.title;
            m.recent = [e.id].concat(m.recent.filter(r => r !== e.id));
            m.bigs[e.id] = e.big;
            if (st.wantSplit) { st.wantSplit = false; if (!st.split) cmd("split"); }
            st.card.sub = "";
            st.syncSplit(null);
            st.full = e.full;
            st.tell("<", st.nowRect(), st.fly_);
            st.fillDock();
            m.refreshWindows();
            break;
        }
        case "layout": {
            const was = st.split;
            st.split = e.ids.length ? e : null;
            if (!!e.dividing !== st.dividing) {
                // The line between two apps (osd.qml) is being dragged: the effect must not animate each step.
                st.dividing = !st.dividing;
                if (st.dividing) st.caption(" |");
                else m.after(0.3, () => { if (m.page === "stage" && !st.dividing) st.tell("<", st.nowRect(), st.fly_); });
            }
            if (m.page === "stage") { st.syncSplit(was); st.fillDock(); }
            else if (!st.split) st.dropPair();
            break;
        }
        case "cursor":
            m.cursorOn = e.on;
            m.redrawHints(); m.redrawTop();
            if (m.page === "stage") st.fillDock();
            break;
        case "tasks": {
            // Select: the open apps; pressed again, back to where it was pressed.
            const here = id => m.windows.some(w => w.id === id);
            if (m.page === "tasks") { if (here(m.taskBack)) m.switchTo(m.taskBack); else m.go("home"); break; }
            const last = m.recent.filter(here), inApp = m.page === "stage" && st.id_ !== "";
            m.taskBack = inApp ? st.id_ : "";
            m.taskFocus = inApp && last.length > 1 ? last[1] : last[0] ?? "";
            if (m.page === "stage") st.leave(false);
            m.go("tasks");
            m.taskFocus = "";
            break;
        }
        case "page":
            if (m.page === e.page && m.active) {
                if (m.page === "clips" && m.clips.backTo) { m.clips.setWords(""); m.back(); }
                else { m.closePage(); m.go("home"); }
            } else {
                if (e.page === "clips") m.clips.backTo = m.page === "stage" ? st.id_ : "";
                if (m.page === "stage") st.leave(false);
                m.go(e.page);
            }
            break;
        case "tile": m.home.openTile(Math.trunc(e.n) - 1); break;
        case "settings":
            if (m.page === "stage") st.leave(false);
            m.settings.cat = 1;
            m.go("settings");
            break;
        case "home":
            if (m.page === "stage") st.leave(e.closed === true);
            m.takeIn();
            break;
        case "chosen":
            // Tile Home got the focus while an app shows: Alt+Tab, or only a click on the bar.
            if (m.page === "stage" && m.opened && Date.now() - m.clickedAt > 500) { m.chosenFrom = { id: st.id_, at: Date.now() }; cmd("page:" + m.opened); }
            break;
        case "again": m.homeKey(); break;
        case "found": m.found(e); break;
        case "cfg":
            if (Object.keys(e.set).length) { m.settings.apply(e.set); m.settings.showAgain(); }
            cmd("cfg:" + Math.trunc(e.n) + ":" + JSON.stringify(m.cfg));
            break;
        case "drive": m.files.onDrive(e); break;
        case "toast": m.toast(e.text, "error"); break;
        case "list": m.refreshWindows(); break;
        case "desktop": m.go("home"); break;
        }
    }
}
