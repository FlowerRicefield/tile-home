# Tile Home

大きなタイルと下部ナビのホーム画面（Godot 4.7 + Python）。KDE Plasma (Wayland) 用。

- 起動・復帰: `Meta+H`、または `tile-home`（ホーム表示中にもう一度押すと「開いているアプリ」）
- 土台（KWin）に依存するウィンドウ操作: `backend/wm.py`
- インストール/更新: `./install.sh`　削除: `./uninstall.sh`
- 設定: `~/.config/tile-home/config.json`
- 自己テスト: `TILE_HOME_SHOT=/出力先 tile-home`（起動中のものは先に終了）

## アプリの一体表示

- `backend/shell.js`: Tile Homeの起動中だけKWinに常駐し、アプリの枠を外して下部バーの上に収める。全画面アプリは対象外。
- `backend/shell.py`: 画面（Godot）とKWinの橋渡し。Tile Homeが終了・異常終了すると、ウィンドウを元の位置と枠に戻す。
- `tabbox/`: Alt+Tabの見た目（KWinのウィンドウスイッチャー）。
- `tests/vinput.py`: 仮想KWinの中で実際のキー・クリックを送るテスト用ツール。
