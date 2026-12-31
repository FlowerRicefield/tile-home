# The vision for Tile Home

[日本語](VISION.ja.md)

Where this is meant to go. It is not a promise or a schedule, but what to come back to when a decision is hard.

## The goal

**Anyone, child or adult, can use a computer without getting lost.**

Today Tile Home is an app that runs on top of KDE Plasma. In the long run it should become a desktop environment of its own.

## What matters

The higher on this list, the more it counts.

### 1. It does not break

When the system acts up in the middle of your work, your concentration is gone. Running reliably comes before more features and before looks.

### 2. You never get lost

One look should tell you what to do next.

### 3. It does not take your attention

Something too beautiful or too flashy is fun and feels good, but it draws the eye to itself. The work you came to do is what matters.

### 4. Simple, but not too simple

No clutter, and as minimal as possible. But taking away so much that it becomes hard to understand, or no longer inviting to touch, would defeat the purpose. The aim is the art of subtraction: take things away while keeping it clear and inviting.

- Things you do often, such as previewing and sharing, take one action
- Detailed settings can be left to an AI

### 5. It adapts to you

Which designs and animations are easy to understand differs from person to person. There should be just enough customization to adjust for that. For example, people who see colors differently, or who dislike a certain color, should be able to leave that color out.

## Built-in apps

The built-in apps, such as Files, should become much more polished.

### Quantum Pocket (working title)

An idea for a new way to manage files, for people who are bad at tidying up. The name comes from the four-dimensional pocket in Doraemon: everything inside may be a jumble, and you still pull out what you need in one go.

> **From tidying by putting things away, to tidying by pulling things out.**

Data carries attributes, each a key and a value, much like an ECS (Entity Component System) in game development.

| Example | Key | Value |
|---|---|---|
| Which project it belongs to | `project` | `tile-window` |

#### How a pocket works

A pocket looks like a folder, but it is really "all data that matches". The originals stay where they are.

1. **Create**: make a pocket and give it an attribute, such as `project: tile-window`
2. **Gather**: everything with that attribute appears in it as an alias, wherever it is stored, and behaves as if it were in that folder
3. **Put in**: drop in something that has no project yet, and `project: tile-window` is recorded on it. Just throw a download in, and from then on it belongs to that project
4. **Take out**: remove the attribute in the properties, and it no longer appears in that pocket
5. **Narrow down**: one piece of data can have several projects or other attributes. Each pocket can be set to OR (any of them match) or AND (all of them match)

#### Decided

- Dropping in something that already has another project **adds** the new one. It does not disappear from its other pocket
- Taking something out of a pocket **never deletes the original**. Only the attribute goes
- Data in places that cannot store attributes, such as a FAT USB stick, **cannot go into a pocket, and Tile Home says so**. It also says when a move or copy loses them

#### What exists today

A first prototype is on the files page, under "Pockets". Using projects, tags and free key-value attributes, it can create, gather, put in, take out, and switch between OR and AND. It also gathers from connected drives.

## Technology

- **Godot** draws the interface today, but there is no attachment to it. It may be dropped if something fits better.
- **KDE Plasma** is the foundation today. How much Tile Home relies on it will change on the way to a desktop environment.
