---
name: tile-home-settings
description: "Use when asked for a dark screen, bigger text, volume."
version: 1.0.0
license: MIT
platforms: [linux]
---

# Settings of Tile Home, asked for in words

Tile Home is the home screen of this computer. "Make the text a bit bigger", "dark at night", "quieter", "no colours": change it with one command. Tile Home shows a card with an Undo button by itself.

```
~/.local/bin/tile-home settings                        # every setting: name, label, how it is now, what it takes
~/.local/bin/tile-home settings set text-size=125      # one or several NAME=VALUE
~/.local/bin/tile-home settings undo                   # takes back the last change
```

## How

1. Run the list first. Choose by `label` and `now`; the names are not the words the user uses.
2. "A bit" is one step from `now`: 25 for text-size, 10 for the others that take a number.
3. Change only what was asked for, in one `set`.
4. Answer in one short sentence, in the user's language: what it is now. Do not explain the command.

- "Dark at night" is `night=19:00-06:00` (other hours if the user names them), not `dark=on` and not a scheduled job.
- `text-size` works on apps. Tile Home's own pages keep their size, so say so when the user means those.
- "No colours" and trouble telling colours apart: look at what `accent` takes.
- "Put it back" is `undo`.

## Limits

- Never edit Tile Home's config file, and do not reach the same goal another way (kwriteconfig6, kscreen-doctor, wpctl), also when the command says no. Tell the user what it said.
- Power, deleting, network, Bluetooth, screen resolution, language and the Super key are left out on purpose. Say which page of Tile Home's settings (Super+I) has it, and leave the change to the user.
