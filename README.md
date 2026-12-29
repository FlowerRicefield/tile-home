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

- 下部バーの「2つ並べる」で相手を選ぶ。マウスを乗せた側が選択され、`Super+Space`で拡大 / 元に戻す（1画面では最大化 / 戻す）。
- `backend/keys.js`: `Super+Space`、`Alt+W`（ホームに戻る）、`Alt+Q`（使っているアプリを終了）。ゲーム中とKDEのデスクトップでは外す。
- Alt+Tabの途中で`Q`を押すと、選んでいるアプリを終了して選び続けられる（`tabbox/`）。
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

## 音量表示・通知・コントローラー

- `backend/osd.qml`: 音量などの表示と通知カード。`shell.py` の `Show` を待ち受ける。通知サービス自体はPlasmaのままで、その写しを受け取る（`backend/notes.py`）。KDE純正の表示は `shell.js` の `hush` で隠し、「デスクトップ」では元に戻す。
- ゲーム中と「通知を出さない」では重要な通知だけを出す。履歴はクイック設定。
- `backend/pad.py`: コントローラーを直接読む。セレクト=開いているアプリ、L3=カーソル操作、振動。ゲーム中は反応しない（セレクト長押しだけ有効）。カーソル操作中は `EVIOCGRAB` で他のアプリに入力を渡さない。
- 振動: 強いモーター=左手、弱いモーター=右手。`<` は左、`>` は右。カーソルの移動と画面の端は左、ABXYとスクロールは右。登録枠はゲームと共用なので左右1つずつしか使わない。
- テスト: `TILE_HOME_PAD=<fifo>` に `k 番号 値` / `a 番号 値` を書くと偽のコントローラーになり、出力は `<fifo>.log`。

## アプリの出入りの動き

- `effect/` のKWinエフェクトがアプリの画面を動かし、`main.gd` のカード (`fly`) と同じ曲線・同じ時間 (`FLY`) で重ねる。
- 位置はTile Homeのウィンドウ名で渡す: `Tile Home >x,y,w,h,ms`（開くとき: カードの今の位置と残り時間）、`Tile Home <…`（戻り先のタイル）。値は画面に対する割合。
- 動きのぼかし: `effect/contents/shaders/motion*.frag`（アプリの画面）、`motion.gdshader`（カード）、`row.gdshader`（タイルの列）、`glide.gdshader`（縦スクロール。`glide.gd` が毎コマの速さから長さを決める）。ぼけの長さ = 速さ × シャッターの時間。時間はウィンドウ名の最後の値（ミリ秒）で渡す（設定 → ホーム画面、`blur`）。幅をドラッグしている間はかけない。
- 新しいアプリは、枠の大きさで描き直すまで（最長0.6秒）見せない。

## 幅の調整・トレイ・共有

- 2画面の境目のつまみは `osd.qml`（最前面でないと、アプリの見えない縁にマウスを取られる）。`ratio:値,終了` を `shell.js` に送る。ダブルクリックで半分、`Super+Shift+←/→` で5%ずつ。
- `backend/tray.py` + `tray.qml`: トレイ（StatusNotifierItem）とそのメニュー（dbusmenu）。`Super+T` か時計の左の矢印。
- 「開いているアプリ」の2つ目のタブは、画面のないアプリ（`tray.background`。systemdのユニットとトレイから判定）。
- ファイルと写真の「共有」（`R` / R3）はKDE Connect。未登録のスマホはその場で登録できる。

## Superキー

- 起動中だけKDEのSuper系ショートカットを外し、Tile Homeのものを割り当てる（`backend/supers.py`、動作は `backend/super.js`）。一覧は「設定 → キーボード」。
- KDEの元の割り当ては `~/.config/tile-home/kde-shortcuts.json` に控え、終了時に戻す。強制終了で戻らなかったときは `/usr/bin/python3 ~/.local/share/tile-home/supers.py`。
- 画面ロック、スクリーンショット、Super+Tab、ウィンドウの強制終了はKDEのまま。

## 縦スクロール

- 縦に動くページは全部 `glide.gd`（`make_scroll`）。ホイール、タッチパッド、選択の移動は目的地を変えるだけで、位置は毎コマ追いかける。1目盛りの量は `NOTCH`、追いつく速さは `PULL`。
- ホイールで動いている間は、マウスの下を通った項目が選ばれても位置を引っ張らない（`by_pointer`）。
