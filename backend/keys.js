// Keys for the app in use. shell.py unloads them during games and on the plain KDE desktop.
function add(name, text, key, command) {
    registerShortcut("TileHome" + name, "Tile Home: " + text, key, () =>
        callDBus("org.tilehome.Shell", "/Shell", "org.tilehome.Shell", "Send", command));
}
add("Enlarge", "拡大 / 元に戻す", "Meta+Space", "enlarge");
add("Back", "ホームにもどる", "Alt+W", "home");
add("Quit", "使っているアプリを閉じる", "Alt+Q", "closecur");
