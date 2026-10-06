# keybinds - internals

## Files

| File | Holds |
|---|---|
| `config/keybinds/binds.json` | `schema`, `Settings`, `Binds` |
| `config/keybinds/interface.json` | `schema`, UI scale, window position, editor hotkey |
| `config/keybinds/*.schema<N>.json` | a file reset by a schema change, kept as it was |

Both files are written by the shared config layer (`akacross.config`): staged
writes with a `.bak`, and an autosave two seconds after the last change.

## binds.json

```
schema   = 1
Settings = {enabled, closestRange, holdWhileMuted, checkForUpdates}
Binds = {
    {
        name    = 'Nos',
        enabled = true,
        keys    = {vk, ...},              chord in press order, at most 4 keys
        types   = {'KeyDown', ...},       per key; the last is KeyPressed (tap)
                                          or KeyDown (fires every frame held)
        toggle  = false,                  {toggle(on|off)} alternates
        states  = {onFoot, car, bike, boat, heli, plane},   any-of
        leo     = false,
        driver  = false,
        allow   = {chat, dialog, console},
        lines   = {{action = 'server' | 'input' | 'reconnect' | 'reload',
                    text = '/nos', wait = 0}, ...},
    },
}
```

## Validation

The file is rebuilt from field specs (`SETTINGS_FIELDS`, `BIND_FIELDS`,
`LINE_FIELDS` in `keybinds.lua`) on every load:

- unknown fields are dropped, values of the wrong type take the default,
  numbers are clamped (`closestRange` 1-30, `wait` 0-600000 ms);
- text has control characters removed and is cut at 144 bytes (names at 48);
- a line whose `action` is not one of the four is dropped, and `text` is
  cleared on reconnect/reload lines;
- a chord with any key outside 1-254 or a type other than KeyDown/KeyPressed
  is dropped whole, never repaired into a different chord;
- at most 200 binds, 20 lines per bind, 4 keys per chord.

There is no code path from a config value to `load`, `loadstring` or a
function call chosen by the file. Lines map to a fixed table of four actions.

## Schema versions

Each file's `schema` is the layout it was written at.

| On disk | Result |
|---|---|
| no file | written fresh |
| same version | validated |
| older, at or above `wipeBelow` | `migrations[n]` run in order, then validated |
| older than `wipeBelow`, or no `schema` | backed up, reset to defaults |
| newer than this release | backed up, reset to defaults |
| a migration errors or a step is missing | backed up, reset to defaults |

To change a layout: bump `BINDS_SCHEMA` or `INTERFACE_SCHEMA`, then add
`migrations[old] = function(t) ... end` (it sees the table as loaded, with the
old field names) or raise `wipeBelow`, and update the field specs.

## Placeholders

`{name}` placeholders are filled first, then `{toggle(...)}` and
`{random(...)}`, so a placeholder inside a random option is already filled
when the option is picked. Options split on `|`; if there is none, on `/`
(sputnik's form). Unknown names are left alone, so `{FFFFFF}` colour codes pass
through. `{newline}` / `{newline:ms}` split a line into separate sends.

Values are resolved once per press and reused, so every placeholder in one
bind sees the same closest or targeted player. Any placeholder without a value
holds the whole bind; the editor's status card says which one.
