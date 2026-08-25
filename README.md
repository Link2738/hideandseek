# Bear Hunt (Bear vs. Victims)

A round-based hide-and-survive gamemode for **Garry's Mod**. One player is the **Bear** and hunts the **Victims**, who must evade and survive until the round timer runs out. Built on the stock `base` gamemode.

> **Source code only.** This repository contains the gamemode's Lua. The binary game assets (player models, fonts, taunt audio) are **not** included — see [Assets](#assets) below.

## Features

- Round loop with configurable timings, round limit, and total game length ([`gamemode/sh_config.lua`](gamemode/sh_config.lua))
- Bear / Victim player classes with separate speeds, stamina, and movement tuning
- **Stamina** sprint system and a **taunt** system (`gamemode/libs/`)
- Integrated **map vote** (`gamemode/mapvote/`) with per-map config support (`gamemode/plugins/map_configs/`)
- Plugin system (`gamemode/plugins/`): bear-traitor mode, chat tags, ladder boost, crouch climb, map cleanup
- Custom HUD, scoreboard, and team-select UI
- Gameplay weapons/tools: bear hammer, wrench, hands, door locker, night vision

## Configuration

Edit [`gamemode/sh_config.lua`](gamemode/sh_config.lua) (`BearCFG`) to tune round timings, player speeds, models, stamina, taunts, and HUD options.

## Installation

1. Place this folder in your server's `garrysmod/gamemodes/bear_hunt/`.
2. Supply the required assets (see below).
3. Set the gamemode: `+gamemode bear_hunt` (or via your server config).

## Assets

The model/font/sound files this gamemode references are **excluded from source control** (third-party / copyrighted, and to keep the repo small). You must supply them separately — e.g. via a Garry's Mod Workshop content addon or your server's FastDL. Notable third-party content:

- `pbear` player model — credit: **kuristaja**
- `Epyval.ttf` font
- Bear taunt audio (`content/sound/bear/taunts/`)

Default model paths are set in `BearCFG.VictimModel` / `BearCFG.BearModel` in the config; change them to match the assets you mount.

## Credits & Origins

Originally inspired by **HoloRu's _Bear vs. Victims_**, which provided the initial concept and a basic code skeleton. This version is a substantial rework rather than a straight fork: the round controller, team handling, mapvote, and per-map damage/config system were rewritten on top of that starting point.

The **infection mode is entirely original** — alpha emergence, convert-on-death, Last Man Standing, and Second Wind were designed and built from scratch, not part of the original. Stamina, taunts, and PointShop integration are likewise original additions.

Credit to HoloRu for the original idea and seed code. Third-party assets are credited under [Assets](#assets).

## License

[MIT](LICENSE).
