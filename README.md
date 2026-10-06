# keybinds

Chat keybinds for GTA San Andreas / SA-MP with live placeholders. A MoonLoader
script.

A bind is a key chord plus a list of lines. Each line is sent when the bind
fires, with `{placeholders}` filled from the game at that moment:
`/frisk {targetedPlayerInjured}`, `/repair {closestPlayerId} 1`,
`/d Backup needed at {currentZone}!`. If a placeholder has no value - nobody
in range, nobody aimed at - the whole bind is held rather than sending half a
command.

![The keybinds editor](media/menu.png)

## Install

Drop the archive's contents into your `moonloader` folder, keeping the tree:

```
moonloader/
  keybinds.lua
  lib/keybinds/manifest.lua   release manifest
  lib/akacross/...            shared runtime
  lib/...                     samp.events, encoding, vkeys, fAwesome5
  resource/fonts/...
```

Needs MoonLoader 026 and SAMPFUNCS.

## Commands

| Command | Does |
|---|---|
| `/keybinds` | Opens the editor |
| `/keybinds update` | Checks for a newer release and installs it (you asked, so it does) |
| `/keybinds log` | Logging level and areas for this mod |
| `/keybinds version` | Prints the running version |
| `/crossbinds` | Replaces your binds with the author's personal set |

## Binds

Each bind has a name, a chord, conditions and up to 20 lines. A line is one of:

| Action | Does |
|---|---|
| Send to server | Sends the text straight to the server |
| Chat input | As if typed into chat: your mods' `/commands` run, anything else goes to the server |
| Reconnect | Reconnects to the current server |
| Reload scripts | Reloads every MoonLoader script |

Every line has a wait after it, in milliseconds. **Preview** shows what the
lines would send right now; **Run now** fires the bind ignoring its
conditions.

Rebind a chord on the **Hotkey** tab: click the chord button, then press the
keys - modifiers accumulate, the first non-modifier ends the chord, ESC
cancels. Mouse buttons can be bound; the wheel cannot.

## Placeholders

| Placeholder | Value |
|---|---|
| `{myId}` `{myName}` `{myFirstName}` | You |
| `{myBadge}` | Your faction badge by player colour (LSPD, FBI, ...) |
| `{closestPlayerId}` `{closestPlayerName}` `{closestPlayerFirstName}` | Nearest player within range (5 m by default) |
| `{closestPlayerInjured}` | Nearest downed player within range |
| `{targetedPlayerId}` `{targetedPlayerName}` `{targetedPlayerFirstName}` | The player you are aiming at |
| `{targetedPlayerInjured}` | The player you are aiming at, only if downed |
| `{currentZone}` `{currentSubZone}` | Where you are (held inside interiors) |
| `{vehicleName}` `{vehicleId}` | The vehicle you are in |
| `{health}` `{armour}` `{time}` | Your health and armour, local time |
| `{random(a\|b\|c)}` | One option at random |
| `{toggle(on\|off)}` | Alternates between the two on each press (tick **Toggle** on the bind) |
| `{newline:1000}` | Splits the line here and waits 1000 ms before the rest |

One press resolves one player: `{closestPlayerId}` and `{closestPlayerName}`
in the same bind always name the same person.

## Conditions

- **Player state** - on foot, car, bike, boat, helicopter, plane. Any ticked
  state allows the bind; none ticked means any state.
- **LEO badge** - your player colour is an LSPD, FBI, ARES, SASD or NOOSE badge
  on the detected server (Horizon or Paraiso).
- **Driver seat** - in a vehicle and driving it.
- **Allowed while open** - chat input, dialog, SAMPFUNCS console. Binds are
  always held while the pause menu or the scoreboard is open.

Binds that chat are also held while you are muted, so a bind does not burn
more mute time (Interface tab).

## Other tabs

- **Game Controls** - the game's own key bindings, editable without the pause
  menu and saved to `gta_sa.set`.
- **Interface** - UI scale, the closest-player range, the mute hold, the
  update check and an optional hotkey that opens the editor.

## Configs are data, not code

`config/keybinds/binds.json` holds only names, keys, conditions and lines from
the fixed set above - no Lua. Every field is checked on load and anything else
is dropped, so a keybinds file someone sends you cannot run code. The worst it
can do is send chat or a `/command` when you press its chord.

Each config file records its layout version. A later release upgrades an older
file in place, or resets it and keeps the old one as
`<name>.schema<N>.json`. The 0.1.x `config/keybinds.json` is not read.

## Docs

- [docs/KEYBINDS.md](docs/KEYBINDS.md) - config layout, schema versions,
  placeholder rules
- [docs/SHARED_RUNTIME.md](docs/SHARED_RUNTIME.md) - the `akacross.*` shared layer

## Updates and self-heal

Nothing updates without you. At startup keybinds checks for a newer release
(switch that off on the Interface tab) and only **offers** it: a chat line, a
toast and an **Install now / Not now** banner in the editor. **Check now** on
the Interface tab does the same on demand.

A release is installed only when you press **Install now** or type
`/keybinds update`. It brings the new entry and every library it needs, each
checked against the release manifest's SHA-256, and the running install stays
in place if anything fails.

A missing `lib/` file is repaired at startup, not fatal: the entry refetches
whatever is absent, validates it and reloads. Repairs come from the tag of the
version you are running, so they restore that version's files and never pull
in a newer one.

## License

GPL-3.0-or-later. See [LICENSE](LICENSE).

Copyright (C) 2026 akacross
