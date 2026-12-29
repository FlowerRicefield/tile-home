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

## 2つ並べる表示

- 下部バーの「2つ並べる」で相手を選ぶ。マウスを乗せた側が選択され、`Shift+Space`で拡大 / 元に戻す。
- `backend/keys.js`: `Shift+Space`の登録。2画面の間だけ読み込む（1画面では普通の空白のまま）。
- `effect/`: 拡大縮小のアニメーション（KWinエフェクト）。Tile Homeの起動中だけ読み込む。
- Ctrlを押しながら開く（クリック / Enter / バーのアイコン）と、直前に使っていたアプリの右に並ぶ。
- 左右の入れ替え: ウィンドウを反対側へドラッグ（`Meta`+ドラッグならどこでもつかめる）、またはバーのアプリ名を左右にドラッグ。

## 最小化・最大化・閉じる

- 最小化 = ホームへ、最大化 = バーも隠して全体表示、閉じる = アプリ終了（2画面なら残った方を1画面に）。
- `backend/float.qml`: 最大化中、マウスを右上の角へ動かすと出る共通ボタン。最大化の間だけ読み込む。
- 1画面のとき、ウィンドウを左右へドラッグするとその側に寄り、空いた側に選択画面が出る。引き返すと取り消し。
- 起動中はKWin標準の `maximize` / `squash` / `magiclamp` 効果と画面端タイリングを止め、終了時に戻す（`squash` は描画が古い大きさのまま残ることがあった）。

## クイック設定・ファイル・写真

- `Meta+S`、またはバーと画面右上のスピーカーでクイック設定。`backend/quick.qml`（KWin内のパネル）が `shell.py` の `Quick` / `Do` を呼ぶ。
- `library.gd` + `backend/files.py`: ファイルと写真の画面。上書きと完全削除はしない（同名は「(2)」、削除はごみ箱）。
- 縮小画像は `~/.cache/tile-home/thumbs`。30日使われないと消える。
- テスト時は `TILE_HOME_FILES=<仮のホーム>` を必ず付ける。設定とファイルが隔離され、コントローラー入力・Steam起動・電源操作が無効になる。
