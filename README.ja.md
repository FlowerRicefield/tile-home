# Tile Home

KDE Plasmaを、ゲーム機のような大きいタイルのホーム画面で使うためのソフトです。ゲームだけでなく、普段の作業にも使えます。
アプリはTile Homeの中で開き、閉じるとタイルに戻ります。デスクトップに放り出されません。

[English](README.md)

[![Tile Homeを使っているところ](docs/tile-home.webp)](docs/tile-home.mp4)

[きれいな動画で見る](docs/tile-home.mp4)（36秒、音なし）

| | |
|---|---|
| ![2つ並べる](docs/split.png) | ![検索バー](docs/search.png) |
| ![ファイル](docs/files.png) | ![設定](docs/settings.png) |

## できること

- アプリとSteamのゲームを大きいタイルで開く。キーボード、マウス、コントローラーのどれでも使える
- アプリを2つ並べる。境目はドラッグで動かせる
- アプリ、ファイル、ウェブをまとめて探す検索バー（`Super+F`）
- ファイルとギャラリー。タグ、名前の変更、変換、画像・音楽・書類・3Dのプレビュー
- 言葉で頼む設定: AIが `tile-home settings` で、見た目、文字の大きさ、音量、明るさを変えられる。いつも「元に戻す」つき。Hermes用のスキルも入っている
- ポケット（試作）: プロジェクト、タグ、好きな属性（取引先: A社 など）が合うファイルを、どこにあっても1か所に集めるフォルダー。ファイルをつかんで落とすだけで入る。ほかのアプリからは、下のバーに落とす
- クリップボードの履歴とテンプレート（`Super+V`）
- 音量表示、通知、クイック設定、設定画面
- コントローラーでのカーソル操作、画面キーボード、振動
- KDE Connectでスマホにファイルを送る
- 明るい画面と暗い画面、やわらかい見た目のテーマ（ニューモフィズム）、色の変更（色なしも選べる）
- 日本語と英語に対応

## 必要なもの

- KDE Plasma 6（**Wayland**）
- Arch LinuxかCachyOS。ほかでは試していません
- Godot 4.7以降（画面の表示に使います）
- なくても可: gcc、qt6-declarative、qt6-svg、librsvg、sdl3があると、Qtで描く版も入り、見比べられます（`tile-home use qt`、戻すときは `tile-home use godot`）

Plasma 6.8、1920x1080の画面1つで作り、確認しています。複数の画面では試していません。

## 入れ方

```sh
git clone https://github.com/FlowerRicefield/tile-home.git
cd tile-home
./install.sh
```

足りないソフトがあると、`install.sh` が止まって、実行する `pacman` のコマンドを表示します。管理者権限は不要で、書き込むのはホームフォルダーの中だけです。

KDEのメニューの**Tile Home**、または `tile-home` で始まります。ログイン時に自動で開くには、設定 → Tile Home で変えられます。

## キー

| キー | |
|---|---|
| `Super` | アプリからはホームへ、ホームからはさっきのアプリへ |
| `Super` を2回 | すべてのアプリ |
| `Super+F` | さがす |
| `Super+Tab` | 開いているアプリ |
| `Super+E` / `Super+P` | ファイル / ギャラリー |
| `Super+V` | クリップボード |
| ファイルの上で `Space` | 中を見る |
| `Super+S` | クイック設定 |
| `Super+W`、`Super+←` `→` | アプリを2つ並べる |
| `Super+Space` | 拡大 / 戻す |
| `Alt+W` / `Alt+Q` | ホーム / アプリを閉じる |

全部の一覧は、設定 → キーボード にあります。

## KDEで変わるところ

Tile Homeを使っている間だけ、Superキーを借り、KDEの音量表示と通知を隠します。終了（設定 → Tile Home → Tile Homeを終了する）すると元に戻ります。Alt+Tabの見た目は、削除するまでTile Homeのものです。

異常終了してSuperキーが戻らないときは、次を実行してください。

```sh
/usr/bin/python3 ~/.local/share/tile-home/supers.py
```

Tile Homeは自分の調子を見ています。止まった部品は起動し直し、落ちたときはアプリをそのままにして開き直します。様子は、設定 → 本体の情報 → 調子を確かめる で見られます。

## プライバシー

自分でウェブ検索したりスマホへ送ったりするもの以外、外には何も送りません。クリップボードの履歴はPCの中だけにあり、本人だけが読めます。パスワード管理ソフトが秘密の印を付けたコピーは残しませんが、それ以外のパスワードは残ります。履歴はクリップボードの画面で止められます。

## 消し方

```sh
./uninstall.sh          # 設定とクリップボードの履歴は残す
./uninstall.sh --all    # それも消す
```

## 追加でできること

- **入力中の候補**（`Alt+1〜3`）: `install.sh` のときにfcitx5、gcc、pkgconfが必要
- **Hermesに聞く**: Hermesのデスクトップアプリが必要

## これから

誰でも迷わずに使えるコンピューターを目指しています。ゆくゆくは、独立したデスクトップ環境にしたいと考えています。ログイン画面で「Tile Home」を選ぶ形も試せます（`sudo sh session/register.sh`）。「Plasma」もそのまま残ります。くわしくは[ビジョン](docs/VISION.ja.md)へ。

## 開発する人へ

作りの説明は [docs/DESIGN.ja.md](docs/DESIGN.ja.md) にあります。テストは仮の画面の中で動くので、使っているデスクトップには触りません。

```sh
bash tests/sandbox.sh tests/windows.sh
```

## ライセンス

[MIT](LICENSE)。フォントのLINE Seed JPは © LY Corporation、[SIL Open Font License](fonts/OFL.txt) です。
画像に写っている写真や絵はKDE Plasmaの壁紙です（CC BY-SA 4.0）。

個人のプロジェクトで、KDE、任天堂、Valve、LY Corporationとは関係ありません。
