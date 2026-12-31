# Tile Homeの作り（開発メモ）

使い方と導入は [README](../README.md) / [日本語のREADME](../README.ja.md)。

大きなタイルと下部ナビのホーム画面（Godot 4.7 + Python）。KDE Plasma (Wayland) 用。

- 起動・復帰: `Meta+H`、または `tile-home`（ホーム表示中にもう一度押すと「開いているアプリ」）
- 土台（KWin）に依存するウィンドウ操作: `backend/wm.py`
- インストール/更新: `./install.sh`　削除: `./uninstall.sh`
- 設定: `~/.config/tile-home/config.json`
- 自己テスト: `TILE_HOME_SHOT=/出力先 godot --path .`（`selftest.gd`。配布する版には入らない）

## ファイルの分け方

| ファイル | 受け持ち |
|---|---|
| `main.gd` | 起動、入力、ページの切り替え、すべてのアプリ、開いているアプリ、お知らせとメニュー、上下のバー |
| `home.gd` | ホームのタイルとピン留め |
| `stage.gd` | アプリの表示、2画面、下のバー |
| `settings.gd` | 設定 |
| `shell_link.gd` | `shell.py` とのやりとりと見張り |
| `library.gd` / `clips.gd` / `forms.gd` | ファイルとギャラリー / クリップボード / 入力画面 |

- 分けたものは `main.gd` が1つずつ持ち（`home`、`stage`、`settings`、`link`）、中からは `m` で `main.gd` を見る。その中で `m` という名前の変数を作らない。
- Godotは、別のファイルにない名前を呼んでも実行するまで気づかない。変えたら `python3 tests/members.py`。

## 音量・ネットワーク・ウィンドウの知らせ

- `backend/status.py` が、変わったときだけ `status` を送る。音量は `pactl subscribe`、ネットワークはNetworkManagerの合図、ウィンドウは `shell.js` の `list`。決まった間隔で聞きに行かない。
- `shell.py` がいない間だけ、画面が5秒おきに `th.py status` で調べる。確認は `bash tests/sandbox.sh tests/status.sh`。

## アプリの一体表示

- `backend/shell.js`: Tile Homeの起動中だけKWinに常駐し、アプリの枠を外して下部バーの上に収める。全画面アプリは対象外。
- `backend/shell.py`: 画面（Godot）とKWinの橋渡し。Tile Homeが終了・異常終了すると、ウィンドウを元の位置と枠に戻す。
- `tabbox/`: Alt+Tabの見た目（KWinのウィンドウスイッチャー）。
- `tests/vinput.py`: 仮想KWinの中で実際のキー・クリックを送るテスト用ツール。

## 2つ並べる表示

- 下部バーの「2つ並べる」で相手を選ぶ。マウスを乗せた側が選択され、`Super+Space`で拡大 / 元に戻す（1画面では最大化 / 元に戻す）。
- `backend/keys.js`: `Super+Space`、`Alt+W`（ホームにもどる）、`Alt+Q`（使っているアプリを閉じる）。ゲーム中とKDEのデスクトップでは外す。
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

- `effect/` のKWinエフェクトがアプリの画面を動かし、`stage.gd` のカード (`fly`) と同じ曲線・同じ時間 (`FLY`) で重ねる。
- 位置はTile Homeのウィンドウ名で渡す: `Tile Home >x,y,w,h,ms`（開くとき: カードの今の位置と残り時間）、`Tile Home <…`（戻り先のタイル）。値は画面に対する割合。
- 動きのぼかし: `effect/contents/shaders/motion*.frag`（アプリの画面）、`motion.gdshader`（カード）、`row.gdshader`（タイルの列）、`glide.gdshader`（縦スクロール。`glide.gd` が毎コマの速さから長さを決める）。ぼけの長さ = 速さ × シャッターの時間。時間はウィンドウ名の最後の値（ミリ秒）で渡す（設定 → 見た目、`blur`）。幅をドラッグしている間はかけない。
- 新しいアプリは、枠の大きさで描き直すまで（最長0.6秒）見せない。

## 幅の調整・裏で動くアプリ・スマホ

- 2画面の境目のつまみは `osd.qml`（最前面でないと、アプリの見えない縁にマウスを取られる）。`ratio:値,終了` を `shell.js` に送る。ダブルクリックで半分、`Super+Shift+←/→` で5%ずつ。
- トレイの表示は外した（2026-12-31、ユーザーの判断）。`backend/tray.py` は、裏で動いているアプリを見つけて画面を出すためと、スマホに送るために残っている。
- 「開いているアプリ」の2つ目のタブは、画面のないアプリ（`tray.background`。systemdのユニットとトレイから判定）。
- ファイルと写真の「共有」（`R` / R3）はKDE Connect。未登録のスマホはその場で登録できる。

## Superキー

- 起動中だけKDEのSuper系ショートカットを外し、Tile Homeのものを割り当てる（`backend/supers.py`、動作は `backend/super.js`）。一覧は「設定 → キーボード」。
- KDEの元の割り当ては `~/.config/tile-home/kde-shortcuts.json` に控え、終了時に戻す。強制終了で戻らなかったときは `/usr/bin/python3 ~/.local/share/tile-home/supers.py`。
- 画面ロック、スクリーンショット、Alt+Tab、ウィンドウの強制終了はKDEのまま。
- Super（パッドはホームボタン）: アプリやほかのページからはホームへ、ホームではさっきまで使っていたアプリ（またはファイル、ギャラリー）へ戻る（`home_key`）。0.4秒以内に2回で、どこからでもすべてのアプリ（`shell.py` の `push`）。1回目はすぐ動き、2回目で行き先が変わる。`Super+Tab`: 開いているアプリ、もう一度でもとの画面。
- メニューや確認の窓は、外側を押すと閉じる（`show_overlay`）。書きかけの入力欄があるときだけ閉じない。確認は `tests/outside.sh`。

## 検索バー（Super+F）

- `backend/find.qml` は `shell.py` が起動時に用意して待たせておく別プロセス（Qtの `qml`、layer-shell）。KWinの中に作る窓（`quick.qml` など）では日本語が打てないため。層は Top（Overlay だと変換候補が後ろに隠れる）。全画面のアプリの上だけ Overlay。
- 探すのは `backend/find.py`。アプリ（英語名とキーワードも）、ホームの下のファイルとフォルダー（`fd` があれば毎回その場で探す。隠しファイルと `node_modules` などは除く）、ウェブ、Hermes。検索サイトは `config.json` の `search_url` で変えられる。
- 選んだものは `main.gd` の `found` が開く。Enter: 開く、Shift+Enter: 入っているフォルダー、Ctrl+Enter: Hermesに聞く。
- Hermesへは `hermes/plugin.js`（Hermesデスクトップのプラグイン。`install.sh` が入れる）が受け取り、新しいチャットで送る。受け渡しのファイルは本人だけが読め、受け取ったらすぐ空にする。90秒受け取られなければ消して知らせる。
- 確認は `bash tests/sandbox.sh tests/find.sh`、`bash tests/typing.sh find`、`node tests/hermes_plugin.mjs`。

## 壊れないために

- `bin/tile-home` が画面（Godot）を見張る。落ちたら開き直し、1分以内に4回続いたらあきらめてSuperキーをKDEに返す。終了コード75は「開き直して」（言語の切り替え）。KWinごと落ちたときは、KWinが戻るのを20秒まで待つ。
- 画面と `shell.py` は互いの返事を確かめる。`shell.py` が30秒答えなければ画面が終わらせ、次を起動する（`shell_link.gd` の `watch_shell`）。画面が答えないときは、使う人がSuperを押してから6秒待って終わらせる（`ask_ui`）。画面が隠れているだけのときに誤って落とさないため、押されるまで何もしない。
- 部品は `backend/health.py` が10秒おきに見て、止まったものだけ起動し直す。黙って直し、4回目でも直らないときだけ知らせる。記録は `~/.cache/tile-home/mended`、`shell.log`、`crashes.log`。
- `shell.js` は変化のたびに今の並びと各ウィンドウの元の見た目を書き出し（`remember`）、起動し直すときは続きから始める（`comeBack`）。これがないと、部品を直すたびにホームへ戻され、終了後にアプリの枠も戻らない。別のKWinで書いたものは使わない。
- 設定は横に書いてから入れ替える。読めない設定は `.broken` に残し、最後に正しく起動したときの控え `.bak` を使う。クリップボードの履歴も同じ。
- GLibに渡した関数は、実行が終わるまで必ず持っておく（`held`）。先に捨てると `shell.py` ごと落ちる。
- 確認: `LIMIT=450 bash tests/sandbox.sh tests/health.sh`、`tests/damaged.sh`、長時間は `MINUTES=180 LIMIT=11400 bash tests/sandbox.sh tests/soak.sh`。

## 画面を作るときの物差し

[Nintendo SwitchのUIの講演記事](https://www.famitsu.com/news/201808/22162761.html)（ファミ通、CEDEC 2018）から。機能を足すとき、直すときに見返す。

- 混ぜない: 種類の違うものを1つの列やページに並べない
- 差をつける: よく使うものを大きく、上に。同じ大きさのボタンを何個も並べない
- 少なく見せる: 層に分ける。一度に見せるのは、いま要るものだけ
- 同じことは同じ見た目、同じ言葉、同じ音で。作る側が迷ったら、使う人も迷う
- 知らせは「正常・エラー・警告」の3種類だけ
- 押してから終わるまで約0.2秒。速すぎて何が起きたかわからないのもだめ
- 聞き返さない。最初（何をするか）と最後（ボタン）だけ読めばわかる文にする
- 不快を減らし、快を増やす。最後の判断は「さわりたい」と思えるか

## ログイン画面の「Tile Home」

- `sudo sh session/register.sh` で登録、`remove` を付けて取り消し。入れるのは小さな入り口2つだけで、本体はホームの `session.sh`。Tile Homeがなければ普通のPlasmaで始まる。
- 中身はPlasmaと同じ `startplasma-wayland`。plasmashellの代わりに `tile-home-shell.service` が動く。設定は `$XDG_RUNTIME_DIR` に置き、`session.sh` が動いている間だけ効く（`active` がプロセスまで確かめる）。だから「Plasma」のセッションには影響しない。
- 1分以内に4回続けて落ちるか、設定から「Plasmaの画面に切り替える」を選ぶと、plasmashellを出す（`ended`）。このセッションで再起動するときは `systemctl --user restart tile-home-shell.service`。
- KDEの起動画面を閉じるのはplasmashellの役目だったので、代わりに `splash` が閉じる。
- 確認は `bash tests/clean/login.sh`（ログインからログアウトまで、Dockerの中で）。

## Qt版

画面を描く部分は、Godot版（`*.gd`）とQt版（`qt/`）の2つがあり、裏側（`backend/`）は同じものを使う。`tile-home use qt` と `tile-home use godot` で切り替わる。選んだほうは `~/.config/tile-home/ui`。

- `qt/*.qml` は `.gd` を同じ分け方のまま移したもの（`HomePart` は `home.gd`、`StagePart` は `stage.gd`）。どちらかを変えたら、もう一方も合わせる。
- `qt/host.cpp` は、QMLだけではできないことの受け持ち。補助プログラム、`shell.py` との通信、ファイル、画像、パッド（SDL3）、音、キーとクリックの先取り。`sh qt/build.sh` で作る。
- キーで動く先は、Godotの `_get_focus_neighbor` と同じ式で決める（`Shell.qml` の `neighbor`）。
- 動きは、コマ数ではなく時計で進める。Qtのふつうの描き方は2コマ先まで描きためるので、カードが窓より遅れる。だから `QSG_RENDER_LOOP=basic` にしてある。
- 絵の部品は `qt/shaders/`。変えたら `sh qt/shaders/build.sh`（qt6-shadertoolsが必要）。
- テストは頭に `UI=qt` を付けると、Qt版で動く。同じテストを両方で走らせて `python3 tests/qt_same.py Godot側 Qt側` とすると、画素の差が出る。残る差は文字と丸の縁で、1%前後。
- Qt版が1分以内に4回落ちたら、`bin/tile-home` がGodot版に戻す。

## plasmashellがいないとき

- `backend/standin.py` が、通知の受け取りと、音量・明るさなどの表示を代わりにする。plasmashellがいる間は何もしない。
- いなくなって20秒待ってから代わる（起動の途中や、落ちて立ち直る途中かもしれないため）。戻ってきたらすぐ返す。
- `org.kde.plasmashell` の名前は取らない。取るとplasmashellが起動できず、いざというとき困る。音量などの合図はその名前あてに送られるので、`busctl monitor` で聞くだけにしている。
- 確認は `bash tests/sandbox.sh tests/standin.sh` と `bash tests/clean/session.sh`。

## 言葉で頼む設定

- 窓口は `tile-home settings`（`backend/tune.py`）。引数なしで一覧、`set 名前=値`、`undo`。変えられるのは `settings()` に並べたものだけで、値も範囲を確かめる。電源、削除、ネットワーク、Bluetooth、解像度、Superキーは入れない。
- 受けるのは `shell.py` の `Tune`。Tile Home自身の設定は画面側（`settings.gd` の `apply`）が書く。設定ファイルを書く場所を1つにするため。
- 変えたら右上に「元に戻す」つきのお知らせを出す。戻せるのは直近20回分で、Tile Homeを起動し直すと忘れる。
- Hermesには `hermes/SKILL.md` で使い方を伝える（`install.sh` が `~/.hermes/skills` に入れる）。
- これは道具の側の歯止めで、AIがほかのコマンドを使うことまでは止められない。
- 「夜は自動で暗くする」は、夜と朝の境目でだけ切り替える。間に手で変えたら、そのままにする（`night_tick`）。
- 文字やボタンの大きさは画面の倍率で、アプリに効く。Tile Home自身の画面の大きさは変わらない。変わったら `shell.js` がアプリを置き直す。
- 確認は `bash tests/sandbox.sh tests/tune.sh`。

## ホームの一番左

- 直前に使ったアプリの場所（`home.gd` の `show_now`）。ホームに登録済みでも出す。何も開いていないときは場所ごと消える。
- 開いたままホームに戻るときは、どのアプリもここへ縮む（`stage.gd` の `now_rect`）。戻る先がないアプリが画面の真ん中で消えて、ちらついていたため。閉じたときは自分のタイルへ縮み、なければその場で消える。
- 見分けるしるしは「開いています」の帯と、となりとの間の線。選択の枠と紛れないように、枠は使わない。帯はアプリが縮み終わってから出す。
- Super+1〜9の番号には数えない（`pinned`）。確認は `bash tests/sandbox.sh tests/now.sh`。

## お知らせと「元に戻す」

- お知らせは `toast(文, 種類, 元に戻す処理)`。種類は `done`（✓）、`error`（×）、`note`（!）と、途中を表す `busy`（印も音もなし）。色ではなく形で見分ける。
- ごみ箱とポケットから外すは聞き返さない。代わりに7秒間、お知らせの「元に戻す」、Ctrl+Z、パッドのYで戻せる。
- ごみ箱からは `files.py` の `in_bin` が控えた場所をもとに戻す（`restore`）。同じ名前のものが後からできていたら、上書きせず別の名前で戻す。場所がはっきりしないときは「元に戻す」を出さない。
- ファイルのメニューは、よく使うものと「そのほか…」だけ（`file_menu`、`more_menu`）。足すときは「そのほか」に入れる。

## 中を見る、1回で送る、Ctrl+V

- スペース（パッドはSTART）でファイルの中を見る（`Library.peek`）。文章は先頭だけ読む。
- 一度送ったスマホを `cfg.phone` に覚え、次からは聞かずに送る。つながらないときだけ選ぶ画面を出す。
- ファイル画面のCtrl+Vは、`clips.py` の常駐部品に「いまコピーされているファイル」を聞く（`files-now`）。Godotの `clipboard_get` は文字しか読めない。履歴を止めていても動く。

## 色とテーマ

- 色は全部 `look/look.json` にある。テーマ（面と文字の色）と、目立たせる色の2つを別々に選べる。注意の色は、目立たせる色に付いてくる（「色なし」なら注意も白黒）。
- 画面（Godot）は `look.gd`、KWinが読むQMLは `backend/look.py` の `paint` が読み込む前に差し替える。QMLには `property color 名前: dark ? "#…" : "#…"` の形で書く。そこにある値は標準の見た目。Alt+TabはKWinが直接読むので、`~/.cache/tile-home/look.ini` を通す。
- ニューモフィズム（`soft`）は、押せるものを浮かせ（`Item.plate`）、切ったスイッチと目盛りをくぼませる（`Item.groove`）。選択中は影だけで示さず、必ず枠を付ける。
- 色だけで意味を伝えない。選択は枠とチェック、タグは `#`、削除は文字でもわかるようにする。
- 色を足したら `python3 tests/look.py`（文字は4.5、形は3以上のコントラスト）。画像は `THEME=soft ACCENT=pink DARK=false bash tests/sandbox.sh tests/look.sh`。標準の青に白い文字の組み合わせなどは前からの見た目を残し、「known」と出る。

## ポケット

- `backend/files.py` の `pockets` から `pocket_take` まで。ポケットは名前と条件だけで、`~/.config/tile-home/pockets.json` にある。中身はどこにも保存しない。
- 索引は持たず、開くたびにホームの下を全部見る（`gather`。約13万件で0.6秒、起動直後は2秒ほど）。索引とのずれが起きないほうを選んだ。隠しファイル、リンク、`node_modules` は見ない。
- 条件に合うフォルダーは1つとして出し、その中身は並べない。フォルダーを入れると付くのはフォルダーだけ、外すときは中身からも外す（でないと中身がばらばらに出てくる）。
- プロジェクトは複数持てる。`user.tile-home.project` に1行に1つ。
- 画面では `pocket:` が一覧、`pocket:<id>` が中身という場所として扱う（`library.gd`）。ポケットの中に「ごみ箱に入れる」は出さない。
- ほかのドライブ（`/run/media`）: `backend/drives.py` が別プロセス（`th.py drives`）で探し、見つけた順に画面の後ろへ足す。ポケットを出たら止める。一度見つけたものは `labels.json` の `far` に場所を控え、次からすぐ出す。控えは場所だけで、出す前に必ずファイルの属性を確かめる。
- FATやexFATには属性を付けられない。Tile Home側に控えを持つ案は、別のPCで名前が変わるとずれるのでやめた。ポケットに入れようとしたら知らせる。コピーや移動で消えたときも知らせ、移動は「元に戻す」で属性ごと戻せる（`lost`、`unmove`）。
- テスト中は本物のドライブを見ない（`MEDIA`）。確認は `tests/drives.sh`。
- 好きな属性: `user.tile-home.more` に「項目: 値」を1行に1つ。プロジェクトとタグの保存のしかたは変えていない。項目名と値は分けず、「取引先: A社」全体が1つの条件になる（`FIELDS`、`split_more`）。値を変えるときは画面で書きかえる。ポケットに入れたときは、同じ項目があっても足すだけで、置きかえない。
- 欄は「＋ ほかの属性」を押すか、一度でも使うまで出さない（`forms.gd` の `open`）。確認は `tests/attrs.sh`。
- ドラッグ（`grab.gd`）: ファイルの上から引くとつかみ、すき間や余白（またはCtrl・Shiftを押しながら）から引くと囲んで選択。つかむと下にポケットが並ぶ（2行まで。入りきらない分はメニューから）。Escか、ポケット以外で離すと何も起きない。
- ほかのアプリからは、下のバーに落とす（Godotの `files_dropped` → `main.gd` の `dropped`）。ポケットを選ぶと元のアプリに戻る。フォルダーを開いた画面に直接落としたときはコピー。
- ブラウザーから届くのは画像のURLだけ。`backend/fetch.py` が「ダウンロード」に保存してから、ポケットを選ぶ。httpとhttpsだけ、300MB・90秒まで。ページ（HTML）は断る。ブラウザーのログインは使えないので、断られたらブラウザーで保存してもらう。保存中にほかのことを始めていたら、画面は変えずにお知らせだけ出す。確認は `python3 tests/fetch.py`、`bash tests/sandbox.sh tests/web.sh`（Firefoxを使う）。
- ドラッグ中はKWinが何度もTile Homeを前に出す。アプリを使っている間にホームがその前に出たら、`shell.js` の `guardHome` がすぐ戻す（`stackingOrderChanged`）。
- ドラッグでバーに乗っただけでKWinがTile Homeを前に出す。Alt+Tabと区別するため、`shell.js` の `draggedHere` が「今マウスがバーに来たところか」を見る。見分けられなかったときも、コピーはせずポケットを選ぶ画面を出す（`chosen_from`）。
- 確認は `/usr/bin/python3 tests/files_backend.py`、`bash tests/sandbox.sh tests/pockets.sh`、`tests/drag.sh`。

## 言語

- 画面の文は日本語で書き、英語は `lang/en.json` の表で引く（鍵は日本語の文そのもの）。Godotは `L.t()`（`lang.gd`）、Pythonは `lang.t()`（`backend/lang.py`）。KWinが読むQMLとJSは、`shell.py` の `fresh` が読み込む前に訳文へ差し替える。Alt+Tabの見た目だけは中に両方を持つ。
- 言語は設定 → Tile Home → Language / 言語。空なら `LC_ALL`、`LC_MESSAGES`、`LANG` の順に見る。
- 文を足したら `python3 tests/lang.py`（訳の抜けと `%s` の数の違いを見つける）。全画面の画像は `LC_ALL=en_US.UTF-8 bash tests/sandbox.sh tests/pages.sh`。
- `%sを止める` のように部品をつないで文を作らない。英語にできない。

## まっさらな環境での確認

- `bash tests/clean/run.sh`: DockerのArch Linuxで、足りないソフトの案内 → 導入 → 全画面 → 削除まで通す。最後のコミットを使う。`install.sh` の確認に漏れがあるとここで分かる（`python-cairo` がそうだった）。

- READMEの画像と動画も同じコンテナで撮る（個人のアプリや名前が写らない）。`DO=tests/clean/pictures.sh`、`DO=tests/clean/video.sh` に `APPS="firefox dolphin kate gwenview konsole elisa fd plasma-workspace-wallpapers breeze-icons"` を付ける。動画の字幕は `tests/clean/video_cut.py <sandboxのフォルダー>`。

## 縦スクロール

- 縦に動くページは全部 `glide.gd`（`make_scroll`）。ホイール、タッチパッド、選択の移動は目的地を変えるだけで、位置は毎コマ追いかける。1目盛りの量は `NOTCH`、追いつく速さは `PULL`。
- ホイールで動いている間は、マウスの下を通った項目が選ばれても位置を引っ張らない（`by_pointer`）。

## 選択の枠

- 枠は選択中の項目の子 (`item.gd` の `halo`)。前の枠が最後に見えた位置 (`halo_last`) から今の項目へ追いかける。速さは `HALO_PULL`。ページや確認画面が開いた直後は滑らせず、その場に出す。
- 動きは1種類（`roll_ball`）: その場で縮む（`ROLL_SHRINK`）→ 一定の速さで進む（`ROLL_TIME`）→ 着いてから弾ける。途中で次へ移るとボールのまま向きを変える。マウスで指したときは飛ばさず、その場で小さく弾けるだけ（`halo_pop`）。ホイールとキーは飛ぶ。
- `halo.gdshader` は枠の形を計算で描き、動いた道のりの平均を取ってぼかす。下の絵はぼけない。

## カーソル操作（コントローラー）

- 円いカーソルは `backend/ring.py` が作るカーソルテーマ。入るときに切り替え、出るとき・終了時・次の起動時に元へ戻す（元の名前は `~/.config/tile-home/cursor-theme`）。
- R3: 画面キーボード `osk.qml`。`pad.py` の仮想デバイスから打つので、Fcitx/Mozc がそのまま効く。
- ホームボタン: カーソル操作を終えてホームへ。ブラウザでは RT=新規タブ、LT を短く引く=タブ一覧（ブラウザごとのキーは `TABS`）。LT を引いたまま動かすとゆっくり動く。
- シェアボタン: いつでもスクリーンショット（`画像/スクリーンショット`）。`clip.py` がクリップボードにも載せ、次に何かコピーされるまで待つ（data-control プロトコル。Spectacle は保存とコピーを同時にできない）。
- カーソル操作中は、下のバー（ホームでは上）に青いコントローラーの印が出る。押すと終わる。円いカーソルにならないアプリ向け。
- ホームでは右スティックの左右でもタイルを送れる。速さは他のページの0.3倍（`pads.tiles`）。細かいホイール量は `wheel_tiles` で1枚分までためる。

## 右上のボタンと「常に手前」

- アプリの右上の角にマウスを0.13秒置くと `float.qml` のボタン（ホームへ、大きく / 戻す、閉じる）が出る。2画面では使っている側の角。全画面のアプリでは出さない。下のバーに閉じるボタンはない。
- X11のアプリ（Hermesなど）は開くときに `keepAbove` を自分で外し、ホームの後ろに隠れたままになる。`shell.js` の `hold` が付け直す。表示の確認はWaylandとX11の両方で行う。

## 裏方（shell.py）が落ちたとき

- Superキーとコントローラーは `shell.py` が受け持つ。落ちると `shell_link.gd` の `shell_ended` が0.5秒後に起動し直す（1分に5回まで）。エラーは `~/.cache/tile-home/shell.log`。確認は `bash tests/recover.sh`。
- 一時的なDBus接続は必ず `mainloop=dbus.mainloop.NULL_MAIN_LOOP` で作る。メインループにつないだまま閉じると、libdbus がプロセスごと終了させる（終了コード1）。
- Tile Homeから開いたアプリは同じ systemd サービスに入る。`KillMode=process`（`install.sh` が設定）がないと、再起動で全部閉じる。

## ファイルの選択・タグ・変換

- 余白やファイルの上からドラッグで範囲選択（端で自動スクロール）、Ctrl / Shift+クリック、Ctrl+A。選択中は決定ボタンでも付け外しでき、Escでやめる。選んだものの上でメニューを開くと全部が対象になる。
- `backend/files.py` の `many()` がまとめて処理する。名前の変更は全部成功か全部元どおり（入れかえも可）。変換とZIPは一時名で作り、終わってから正しい名前にする。上書きはしない。
- タグは `user.xdg.tags`（Dolphinと共通）、プロジェクトIDは `user.tile-home.project`。どちらもファイルの拡張属性なので、名前の変更や移動では消えない。ZIPやスマホ送信、FATのUSBでは消える。フォルダーに付けるときは中身にも付ける（`label(deep)`。隠しファイル、`.git`、`node_modules` は除く。あとから入れたファイルには付かない）。使った名前の一覧とタグ付きファイルの場所は `~/.config/tile-home/labels.json`。
- `OS.execute` は引数をエスケープせずシェルに渡す。必ず `api()` を通す（`tests/names.sh`）。

## ギャラリー

- 画像・ビデオ・音楽・ドキュメント・ダウンロード・デスクトップと、タグを付けたファイル（場所は問わない）が出る。テキストとZIPは出さない。
- 表紙は `backend/previews.py`。3Dは `model.gd` が描く（glb / gltf / fbx は直接、obj / stl / ply は三角形にしてから。blend は中の小さい絵）。xls / doc / ppt の古い形式はアイコンだけ。

## Alt+Tabとファイル画面

- ファイルとギャラリーは、開いている間（Esc / もどるで抜けるまで。Superでホームへ行っても残る）Alt+Tabに出る。最後に見たほう1つだけ。
- 中身はTile Homeのウィンドウなので、`shell.js` の `inside` があるときだけ `skipSwitcher` を外す。名前はタイトルの `#` の後ろ（`stage.gd` の `caption`）。下のバーを押しただけのときと区別するため、`chosen` を受けた `shell_link.gd` が直前のクリックを見て決める。確認は `tests/alttab.sh`。

## アプリの一覧

- `shell.py` の `watch_apps` が3秒ごとに `applications` フォルダーとSteamのゲームを見て、増減が落ち着いたら `apps` を送る。`main.gd` の `reload_apps` が、選んでいる位置を保って一覧とホームを作り直す（メニューが開いていれば閉じてから）。確認は `tests/install.sh`。

## インターネット

- 開いているブラウザがあれば新しいタブを足して前に出す。Zenは初期設定だと外からのリンクを小さい窓で開くので、`zen-space-routing.jsonlz4` の `defaultRouteExternal` を `most-recent-space` にした（Zenの設定「リンク」と同じもの。次の起動から効く）。

## テスト

`bash tests/sandbox.sh tests/files.sh`（ほかに `windows.sh`（ウィンドウまわりの通し）、`gallery.sh`、`names.sh`、`folder_tags.sh`、`clips.sh`）が、仮のホームと仮の画面で本物の入力を送る。画像は最後に出るフォルダーに残る。裏側だけなら `/usr/bin/python3 tests/files_backend.py`。

## クリップボード

- `backend/clips.py daemon`（`shell.py` が起動・再起動する）が、コピーされたものを形式ごと丸ごと残し、選ばれたものを載せ直す。履歴は300件・合計500MBまで、1件100MBまで。テンプレートは数えない。保存先は `~/.local/share/tile-home-clips`（本人だけが読める）。
- パスワード管理アプリが `x-kde-passwordManagerHint` を付けたコピーは読まない。印のないパスワードは残る。
- `Super+V` で開いて選ぶと、元のアプリに戻って Ctrl+V（端末は Ctrl+Shift+V）を送る。ホームから開いたときはコピーだけ。
- 入力中の候補は fcitx5 の追加部品 `fcitx/suggest.cpp`。変換中は全体、直接入力では直前の文字（英字3、かな2文字から）が、名前・よみの先頭と合うものを3つまで出す。`Alt+1〜3` で置きかえる。打った文字は保存も送信もしない。パスワード欄では動かない。改行のある文章はチャットや端末で送信されないよう、文字入力ではなく貼り付けにする。
- 種類の名前でも出る（`clips.py` の `WORDS`: 画像、PDF、音楽、zip、動画、表計算など。拡張子でもよい）。「どう」で動画が出ると邪魔なので、かなは3文字から、2文字の漢字と英字は全部打ったときだけ。もう無いファイルは出さない。
- ファイル画面とギャラリーの「コピー」はクリップボードにも載せる。
- 貼り付けの Ctrl+V は fcitx5 から送らない（WaylandのElectronアプリでは Ctrl が落ちて「v」になる）。Alt が離されたら `clips.py` → `shell.py` → 仮想キーボードの順で本物のキーとして押す。
- 部品は fcitx5 の次の起動から効く。すぐ効かせるのは `fcitx/restart.sh`（単に終了させると KWin は起動し直さず、日本語が打てなくなる）。
- 確認: `bash tests/typing.sh`（本物の fcitx5 と Mozc）、`bash tests/typing.sh electron`（Obsidianと同じElectron、WaylandとX11）、`bash tests/sandbox.sh tests/clips.sh`。
