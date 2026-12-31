# Tile Home

A home screen with big tiles for KDE Plasma, in the spirit of a game console. Not only for games: it is made for everyday work too.
Apps open inside Tile Home and shrink back into their tile, so you never fall out into a desktop.

[日本語](README.ja.md)

[![Tile Home in use](docs/tile-home.webp)](docs/tile-home.mp4)

[Watch it in full quality](docs/tile-home.mp4) (36 seconds, no sound)

| | |
|---|---|
| ![Two apps side by side](docs/split.png) | ![Search bar](docs/search.png) |
| ![Files](docs/files.png) | ![Settings](docs/settings.png) |

## What it does

- Big tiles for your apps and Steam games, usable with keyboard, mouse or gamepad
- Two apps side by side, with a divider you can drag
- Search bar for apps, files and the web (`Super+F`)
- Files and a gallery, with tags, renaming, converting and previews of pictures, music, documents and 3D models
- Settings in words: `tile-home settings` lets an AI assistant change the look, text size, volume and brightness, always with an Undo button. A skill for Hermes is included
- Pockets (prototype): folders that gather files by project, tag or anything you name (client: Acme), wherever they are stored. Drag a file onto one, or from another app onto the bar at the bottom
- Clipboard history and templates (`Super+V`)
- Its own volume display, notifications, quick settings and settings pages
- Gamepad: pointer mode, on-screen keyboard, vibration
- Sends files to a phone through KDE Connect
- Light and dark, a soft (neumorphic) theme, and a choice of colours, including none at all
- English and Japanese

## What you need

- KDE Plasma 6 on **Wayland**
- Arch Linux or CachyOS. Others may work, but have not been tried
- Godot 4.7 or newer (it draws the interface)
- Optional: gcc, qt6-declarative, qt6-svg, librsvg and sdl3 build a second version drawn with Qt, for comparison (`tile-home use qt`, and back with `tile-home use godot`)

It is made and tested on Plasma 6.8 with one monitor at 1920x1080. Several monitors have not been tried.

## Install

```sh
git clone https://github.com/FlowerRicefield/tile-home.git
cd tile-home
./install.sh
```

If something is missing, `install.sh` stops and prints the `pacman` command to run. It does not need root and only writes to your home folder.

Start **Tile Home** from the KDE menu, or run `tile-home`. To open it at login: Settings, Tile Home.

## Keys

| Key | |
|---|---|
| `Super` | From an app: home. From home: back to the last app |
| `Super` twice | All apps |
| `Super+F` | Search |
| `Super+Tab` | Open apps |
| `Super+E` / `Super+P` | Files / gallery |
| `Super+V` | Clipboard |
| `Space` on a file | Preview it |
| `Super+S` | Quick settings |
| `Super+W`, `Super+←` `→` | Two apps side by side |
| `Super+Space` | Enlarge / restore |
| `Alt+W` / `Alt+Q` | Home / close the app |

The whole list is in Settings, Keyboard.

## What it changes in KDE

While Tile Home runs, it borrows the Super key and hides KDE's own volume display and notification popups. Quitting (Settings, Tile Home, Quit Tile Home) gives all of it back. Alt+Tab keeps the Tile Home look until you uninstall.

If it ever crashes and the Super key does not come back:

```sh
/usr/bin/python3 ~/.local/share/tile-home/supers.py
```

Tile Home looks after itself: a part that stops is started again, and after a crash it opens again with your apps where they were. Settings, About this PC, Check-up shows how it is doing.

## Privacy

Nothing is sent anywhere, except what you search for on the web or send to your phone yourself. The clipboard history stays on your computer, readable only by you. Copies that a password manager marks as secret are not kept; other passwords you copy are. You can turn the history off on the clipboard page.

## Remove

```sh
./uninstall.sh          # keeps your settings and clipboard history
./uninstall.sh --all    # removes those too
```

## Optional

- **Suggestions while typing** (`Alt+1` to `3`): need fcitx5, gcc and pkgconf when `install.sh` runs
- **Ask Hermes** from the search bar: needs the Hermes desktop app

## Where it is going

A computer that anyone can use without getting lost, and in the long run a desktop environment of its own: [the vision](docs/VISION.md). To try it as a session of its own on the login screen: `sudo sh session/register.sh`. "Plasma" stays there too.

## For developers

The design notes are in Japanese: [docs/DESIGN.ja.md](docs/DESIGN.ja.md). Tests run in a private virtual KWin and do not touch your desktop:

```sh
bash tests/sandbox.sh tests/windows.sh
```

## License

[MIT](LICENSE). The font LINE Seed JP is © LY Corporation, under the [SIL Open Font License](fonts/OFL.txt).
The pictures in the screenshots are KDE Plasma wallpapers (CC BY-SA 4.0).

Tile Home is a personal project, not connected with KDE, Nintendo, Valve or LY Corporation.
