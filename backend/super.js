// Actions for the Super key. supers.py assigns the keys, so that KDE's own are out of the way first.
function add(name, text, command) {
    registerShortcut("TileHome" + name, "Tile Home: " + text, "", () =>
        callDBus("org.tilehome.Shell", "/Shell", "org.tilehome.Shell", "Send", command));
}
add("Super", "ホーム / 直前のアプリ（2回: すべてのアプリ）", "toggle");
add("Tasks", "開いているアプリ", "tasks");
add("Close", "アプリを閉じる", "closecur");
add("Find", "さがす", "find");
add("Files", "ファイル", "page:files");
add("Photos", "ギャラリー", "page:photos");
add("Clips", "クリップボード", "page:clips");
add("Apps", "すべてのアプリ", "page:apps");
add("Settings", "設定", "page:settings");
add("Pair", "2つ並べる / やめる", "pair");
add("Left", "左に並べる", "side:0");
add("Right", "右に並べる", "side:1");
add("Narrow", "境目を左へ", "nudge:-1");
add("Wide", "境目を右へ", "nudge:1");
add("Max", "最大化 / 戻す", "max");
add("Down", "小さくする / ホーム", "down");
for (let n = 1; n <= 9; n++) add("Tile" + n, "タイル" + " " + n, "tile:" + n);
