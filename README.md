# Tile Home

大きなタイルと下部ナビのホーム画面（Godot 4.7 + Python）。KDE Plasma (Wayland) 用。

- 起動・復帰: `Meta+H`、または `tile-home`（ホーム表示中にもう一度押すと「開いているアプリ」）
- 土台（KWin）に依存するウィンドウ操作: `backend/wm.py`
- インストール/更新: `./install.sh`　削除: `./uninstall.sh`
- 設定: `~/.config/tile-home/config.json`
- 自己テスト: `TILE_HOME_SHOT=/出力先 tile-home`（起動中のものは先に終了）
