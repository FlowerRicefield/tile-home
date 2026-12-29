// Loaded by shell.py only while two apps are side by side, so that everywhere
// else Shift+Space reaches the app or the input method as usual.
registerShortcut("TileHomeZoom", "Tile Home: 並べたアプリを拡大 / 戻す", "Shift+Space", () => {
    callDBus("org.tilehome.Shell", "/Shell", "org.tilehome.Shell", "Send", "zoom");
});
