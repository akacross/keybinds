-- SPDX-License-Identifier: GPL-3.0-or-later
script_name("keybinds")
script_description("User-defined chat keybinds with live placeholders, plus the game's own controls.")
script_version("0.2.4")
script_authors("akacross")
script_url("https://gitlab.com/akacross/keybinds")

-- Profiler first (akacross.perf): it has to see every wait() and event handler
-- this script registers. Inert until /perf turns it on for every mod at once.
do local ok, perf = pcall(require, 'akacross.perf'); if ok then perf.setup{env = getfenv(1)} end end

--[[
    keybinds - a bind is a chord plus an action, gated by conditions.

    An action is a list of LINES run one after another, each with a wait after
    it. A line sends chat, runs a /command, reconnects or reloads scripts -
    nothing else, because a config is data and must never carry code (see
    Configuration). Text expands {placeholders} at the moment the bind fires:
    {closestPlayerId}, {targetedPlayerName}, {currentZone},
    {random(a|b|c)}, {toggle(on|off)} and the rest of PLACEHOLDERS below. A
    placeholder that cannot be resolved - nobody close enough, nobody aimed at -
    holds the whole bind rather than sending a half-filled line. That is
    sputnik's rule, and it is the right one: "/frisk " with no id is worse than
    nothing.

    Everything else is the shared runtime, the same way driving and wanted use
    it: deps (self-heal and release sync), the window registry, the cursor
    manager, the logger, the font atlas, notifications, the updater, and
    akacross.keybinds / akacross.hotkeys for the chord editor and the poller.
]]

local thisScriptRef = thisScript()
local scriptName    = thisScriptRef.name
local scriptVersion = thisScriptRef.version
local shortName     = "kb"
local MOD_ID        = 'keybinds'                             -- lib/<id>/, config/<id>/, the manifest's mod
local REPO_URL      = 'https://gitlab.com/akacross/keybinds'
local RELEASE_REF   = 'v' .. scriptVersion                   -- this release's tag

-- Exit gate: the OnFrame draw stops before D3D teardown (docs/CRASH_ANALYSIS.md).
local terminating = false

local changeLog = {
    ['0.2.2'] = {
        "Changed: Startup runs the shared bootstrap every akacross mod now carries, byte for byte, so a repair behaves the same in each of them.",
        "Changed: The config schema (versions, upgrades, the backups a reset keeps) is now the shared one every akacross mod uses; your binds.json and interface.json load as before.",
    },
    ['0.2.1'] = {
        "Changed: Nothing updates without you. The startup check only offers a newer version (Install now / Not now in the editor, or /keybinds update), and can be switched off on the Interface tab.",
        "Changed: Repairing a missing file restores this release's copy (pinned to its tag), never a newer one from the main branch.",
        "Fixed: Keyboard rebinds on the Hotkey tab were lost on the next frame.",
        "Fixed: The update check no longer leaves update.txt files in the config folder.",
    },
    ['0.2.0'] = {
        "Security: Binds can no longer run Lua. A keybinds file is plain data - send to server, chat input, reconnect or reload scripts - and every field is validated on load, so a shared config cannot execute code.",
        "Changed: Binds live in config/keybinds/binds.json with a new layout. The 0.1.x keybinds.json is not read; set binds up again or use /crossbinds.",
        "Added: Config schema. Every field of binds.json and interface.json is declared with its type, default and limits, and each file records its layout version so later releases can upgrade it step by step or reset it, keeping the old file as <name>.schema<N>.json.",
        "Added: Placeholders in lines - closest/targeted player id, name and injured state, your id, name and badge, zone, vehicle, health, armour, time, {random(a|b)}, {toggle(on|off)} and {newline:ms}. A bind whose placeholder cannot be resolved is held instead of sending a half-filled line.",
        "Added: Line actions with a wait after each line, a placeholder palette, Preview and Run now.",
        "Added: LEO badge and driver-seat conditions, and an option to hold chat binds while muted.",
        "Added: Game Controls tab (the game's own key bindings), Interface tab (UI scale, behaviour, menu hotkey).",
        "Added: Duplicate, reorder and chord-conflict warnings in the editor.",
        "Added: /keybinds update and /keybinds log.",
        "Improved: Runs on the shared akacross runtime: self-repairing install, window registry, cursor manager, logger, scalable fonts, notifications and the updater.",
        "Added: Per-bind enable control and vehicle-specific requirements.",
        "Fixed: Stop ImGui rendering before script termination and flush pending config changes.",
    },
    ['0.1.10'] = {
        "Added: Keybinds Editor Redesign. (Thanks to P-Greggy)",
    },
    ['0.1.09'] = {
        "Fixed: When the script was reloaded or user reconnected, the keybinds were not being loaded correctly.",
        "Improved: Simplified the defaults keybinds, faction binds are removed. (/crossbinds can import my own personal binds.)",
    },
    ['0.1.08'] = {
        "Added: Update Features.",
        "Improved: Refactored the condition check to avoid using an `else` block by using `goto` for a `continue`-like approach.",
        "Improved: Simplified the toggle state handling by directly toggling the state and setting it to `nil` if `bind.toggle` is not true.",
        "Improved: Removed unnecessary check for `#keybinds == 0` and always displayed the 'Add Keybind' button.",
    },
    ['0.1.07'] = {
        "Improved: Simplified the toggle state initialization using the `or` operator.",
        "Improved: Reduced the code to a single `executeAction` call by determining the state before the call.",
        "Improved: Organized and labeled variable declarations for better readability.",
        "Improved: Added functionality to display wait time input next to action type and remove line buttons, starting from the first line.",
    },
    ['0.1.06'] = {
        "Improved: Enhanced the ensureDefaults function to detect and remove blank tables.",
        "Fixed: The editor now closes properly when changing keybinds if the keybind is not set.",
        "Fixed: Added a nil check when opening the /keybinds menu to prevent system crashes.",
        "Fixed: Resolved an issue where backspacing in the key textbox field would erase the entire input field.",
        "Improved: The key input field now defaults to 0 if the input is erased, preventing the field from disappearing.",
        "Improved: Added functionality to display wait time input next to action type and remove line buttons, starting from the second line.",
        "Improved: The executeAction function now handles actions within a single Lua thread for better efficiency.",
        "Improved: The keybinds condition now passes if both 'onFoot' and 'car' requirements are false.",
    },
    ['0.1.05'] = {
        "Fixed: Issue with keybinds not triggering in certain game states.",
        "Added: Basic error logging for debugging purposes.",
        "Improved: Code structure and readability.",
    },
    ['0.1.04'] = {
        "Added: Support for multiple key combinations.",
        "Improved: Performance optimizations for keybind checking.",
    },
    ['0.1.03'] = {
        "Added: Basic UI for keybind configuration.",
        "Fixed: Script crashing when loading invalid keybind configurations.",
        "Improved: Error handling for file operations.",
    },
    ['0.1.02'] = {
        "Added: Ability to save and load keybind configurations.",
        "Fixed: Issues with key detection in certain game scenarios.",
        "Improved: Code comments for better maintainability.",
    },
    ['0.1.01'] = {
        "Initial Release.",
    }
}

-- ---------------------------------------------------------------------------
-- Dependencies
-- ---------------------------------------------------------------------------
local DEPENDENCIES = {
    {name = 'moonloader',              var = 'moonloader'},
    {name = 'ffi',                     var = 'ffi'},
    {name = 'samp.events',             var = 'sampev'},
    {name = 'encoding',                var = 'encoding'},
    {name = 'akacross.mimgui',         var = 'imgui'},
    {name = 'akacross.colors',         var = 'colors'},       -- clr_* globals (load side effect)
    {name = 'akacross.functions',      var = 'extra_funcs'},  -- installed as globals below
    {name = 'akacross.log',            var = 'logM'},
    {name = 'akacross.commands',       var = 'cmdM'},   -- chat commands, handed back on terminate
    {name = 'keybinds.lines',          var = 'linesM'},   -- the text side of a bind (host-tested)
    {name = 'akacross.scale',          var = 'scaleM'},
    {name = 'akacross.config',         var = 'configM'},
    {name = 'akacross.style',          var = 'styleM'},
    {name = 'akacross.imgui_funcs',    var = 'imguiF'},
    {name = 'akacross.ui',             var = 'uiM'},
    {name = 'akacross.font_atlas',     var = 'fontAtlasM'},
    {name = 'akacross.window',         var = 'windowM'},
    {name = 'akacross.app',            var = 'appM'},
    {name = 'akacross.cursor',         var = 'cursorM'},
    {name = 'akacross.notifications',  var = 'notification'},
    {name = 'akacross.interface',      var = 'interfaceM'},
    {name = 'akacross.hotkeys',        var = 'hotkeysM'},
    {name = 'akacross.keybinds',       var = 'keybindsM'},
    {name = 'akacross.controls_ui',    var = 'controlsUI'},
    {name = 'akacross.player',         var = 'playerM'},
    {name = 'akacross.rp',             var = 'rpM'},
    {name = 'akacross.badges',         var = 'badgesM'},
    {name = 'akacross.updater',        var = 'updaterM'},
    {name = 'akacross.update_ui',      var = 'updateUiM'},
}

-- Self-heal list: every file of the release closure that is ours to serve,
-- fetched by deps when absent (lib/akacross/test/entry_check.lua checks it is
-- complete). Not DEPENDENCIES, whose order is the require sequence.
local OWN_FILES = {
    'akacross/badges.lua', 'akacross/carbJsonConfig.lua', 'akacross/claims.lua', 'akacross/colors.lua',
    'akacross/config.lua', 'akacross/controls.lua', 'akacross/controls_ui.lua', 'akacross/cursor.lua',
    'akacross/deps.lua', 'akacross/draw.lua', 'akacross/draw_imgui.lua', 'akacross/font_atlas.lua',
    'akacross/fonts.lua', 'akacross/functions.lua', 'akacross/hash.lua', 'akacross/render.lua',
    'akacross/hotkeys.lua', 'akacross/imgui_funcs.lua', 'akacross/interface.lua', 'akacross/keybinds.lua',
    'akacross/log.lua', 'akacross/notifications.lua', 'akacross/player.lua', 'akacross/rp.lua',
    'akacross/scale.lua', 'akacross/style.lua', 'akacross/ui.lua', 'akacross/updater.lua',
    'akacross/window.lua', 'akacross/omp_browser.lua',
    'akacross/overlay_client.lua', 'akacross/overlay_host.lua', 'akacross/overlay_queue.lua',
    'akacross/overlay_painter.lua', 'akacross/overlay_toasts.lua', 'akacross/overlay_windows.lua',
    'akacross/app.lua',
    'akacross/update_ui.lua',
    'akacross/commands.lua',
    'akacross/perf.lua', 'akacross/perf_host.lua',   -- /perf, every mod at once
    'keybinds/lines.lua',
}

-- ---------------------------------------------------------------------------
-- Bootstrap (BOOT-2/3): the same bytes in every mod - only the identity locals
-- (MOD_ID, REPO_URL, RELEASE_REF), DEPENDENCIES and OWN_FILES above it differ.
-- lib/akacross/test/entry_check.lua fails any entry whose copy has drifted.
-- ---------------------------------------------------------------------------

-- Pinned to THIS release's tag, never a branch. A repair restores the bytes the
-- installed version shipped; fetching a missing file from main would install
-- newer code nobody asked for, which is an update - and updates are offered,
-- never pushed.
local LIB_URL = REPO_URL .. '/-/raw/' .. RELEASE_REF .. '/lib/'

-- Stage zero: fetch deps.lua itself when it is the file that is missing or too
-- old to run deps.prepare. Natives only - it repairs the thing it would import.
local function bootstrapDeps()
    if type(lua_thread) ~= 'table' or type(downloadUrlToFile) ~= 'function' then
        return false
    end
    local path = getWorkingDirectory() .. '\\lib\\akacross\\deps.lua'
    local probe = io.open(path, 'rb')
    local text = probe and probe:read('*a') or ''
    if probe then probe:close() end
    if text:find('function deps.prepare', 1, true) then return false end
    if #text > 0 then
        -- an old copy is replaced at most once per version: a tag still
        -- serving it must not be refetched every launch
        local markerDir = getWorkingDirectory() .. '\\config\\' .. MOD_ID
        local mf = io.open(markerDir .. '\\.depsboot', 'rb')
        local seen = mf and mf:read('*a')
        if mf then mf:close() end
        if seen == scriptVersion then return false end
        createDirectory(markerDir)
        mf = io.open(markerDir .. '\\.depsboot', 'wb')
        if mf then mf:write(scriptVersion); mf:close() end
    end

    print('[' .. shortName:upper() .. '] lib/akacross/deps.lua is ' .. (#text > 0 and 'too old' or 'missing') .. ' - fetching it, then repairing the rest')
    createDirectory(getWorkingDirectory() .. '\\lib')
    createDirectory(getWorkingDirectory() .. '\\lib\\akacross')
    local staging = path .. '.new'
    os.remove(staging)
    downloadUrlToFile(LIB_URL .. 'akacross/deps.lua', staging, function(_, status)
        if status == 6 then
            lua_thread.create(function()
                wait(750)   -- status 6 fires before the handle closes
                if not loadfile(staging) then os.remove(staging) return end
                os.remove(path)
                if not os.rename(staging, path) then
                    -- Wine/Windows: rename fails while any handle is open
                    local src = io.open(staging, 'rb')
                    local dst = src and io.open(path, 'wb')
                    if dst then dst:write(src:read('*a')); dst:close() end
                    if src then src:close() end
                    os.remove(staging)
                end
                thisScriptRef:reload()
            end)
        end
    end)
    return true
end

if bootstrapDeps() then
    function main() wait(-1) end
    return
end

-- Everything after stage zero is deps.prepare: sync against this release's
-- manifest (fetched once when absent), self-heal missing files, then load
-- DEPENDENCIES in order. `repairing` means a download is under way and the
-- script reloads when it lands, so this instance parks.
local okDeps, deps = pcall(require, 'akacross.deps')
if not (okDeps and type(deps) == 'table' and deps.prepare) then
    print('[' .. shortName:upper() .. '] cannot start - lib/akacross/deps.lua is unavailable')
    return
end
local modules, depReport, repairing = deps.prepare{
    label        = shortName:upper(),
    mod          = MOD_ID,
    version      = scriptVersion,
    manifestUrls = {   -- this version's manifest only; deps rejects any other version
        LIB_URL .. MOD_ID .. '/manifest.lua',
    },
    files        = OWN_FILES,
    baseUrl      = LIB_URL,
    markerDir    = getWorkingDirectory() .. '\\config\\' .. MOD_ID,
    reinstallUrl = REPO_URL .. '/-/releases',
    reload       = function() thisScriptRef:reload() end,
    dependencies = DEPENDENCIES,
}
if repairing then
    function main() wait(-1) end
    return
end
-- deps.load has already printed what is missing and installed a main() that
-- repeats it in chat; a module cannot abort the chunk that required it.
if not depReport.ok then return end

local ffi          = modules.ffi
local sampev       = modules.sampev
local encoding     = modules.encoding
local imgui        = modules.imgui
local extra_funcs  = modules.extra_funcs
local scaleM       = modules.scaleM
local configM      = modules.configM
local styleM       = modules.styleM
local imguiF       = modules.imguiF
local uiM          = modules.uiM
local fontAtlasM   = modules.fontAtlasM
local windowM      = modules.windowM
local appM         = modules.appM
local cursorM      = modules.cursorM
local notification = modules.notification
local interfaceM   = modules.interfaceM
local hotkeysM     = modules.hotkeysM
local keybindsM    = modules.keybindsM
local controlsUI   = modules.controlsUI
local playerM      = modules.playerM
local rpM          = modules.rpM
local badgesM      = modules.badgesM
local updaterM     = modules.updaterM
local updateUiM    = modules.updateUiM

-- errors and warnings to moonloader.log, info and above to logs\akacross.log
local logM = modules.logM
local cmdM = modules.cmdM
local linesM = modules.linesM
local log = logM.setup{name = scriptName}

extra_funcs.install_globals()
setChatTag(scriptName:upperFirst())

encoding.default = 'CP1251'
local u8 = encoding.UTF8

local new, str, sizeof = imgui.new, ffi.string, ffi.sizeof
local workingDir = getWorkingDirectory()

-- Red pair from 0.1.10; the title bar fill is the shared #1A2029 (akacross.app).
local ACCENT = {0.88, 0.25, 0.26}
local ACCENT_DIM = {0.42, 0.14, 0.16}

-- ---------------------------------------------------------------------------
-- Configuration
-- ---------------------------------------------------------------------------
--[[
    config/keybinds/ - DATA ONLY, and that is the security model.

    0.1.x stored each action as Lua source and ran it with loadstring, so a
    keybinds file someone handed you could do anything the game process can:
    delete files, download and run more code, send your password. A config is
    the kind of file people share, so it must not be able to carry code.

    Now an action is a list of LINES, each one of a closed set of ACTIONS, and
    every file is rebuilt from the SCHEMA below on load: anything that is not
    one of the declared shapes is dropped, not interpreted. The worst a hostile
    file can do is press keys you could press yourself - send chat, run a
    /command, reconnect, reload scripts - when you press its chord.

    binds.json
        schema   = 1
        Settings = {enabled, closestRange, holdWhileMuted}
        Binds = {
            {
                name    = 'Nos',
                enabled = true,
                keys    = {vk, ...},            chord, press order (max 4)
                types   = {'KeyDown', ...},     per key; the last is tap or hold
                toggle  = false,                {toggle(on|off)} alternates
                states  = {car = true, ...},    any-of player state; none = any
                leo     = false,                must have an LEO badge
                driver  = false,                must be driving
                allow   = {chat, dialog, console}   may fire while these are open
                lines   = {{action = 'server', text = '/nos', wait = 0}, ...},
            },
        }

    interface.json
        schema = 2, uiScale, position, Menu = {Toggle, Keys, Types}
        (layout 1 called the bind MenuKey; migrated to Menu, every mod's name)

    The 0.1.x keybinds.json is not read or converted: it is a different file
    and the shape is not compatible on purpose.
]]
local ACTIONS = {'server', 'input', 'reconnect', 'reload'}
local ACTION_SET = {server = true, input = true, reconnect = true, reload = true}
local ACTION_LABEL = {server = 'Send to server', input = 'Chat input', reconnect = 'Reconnect', reload = 'Reload scripts'}
local ACTION_TIP = {
    server = 'Sent straight to the server (sampSendChat). Other mods\' /commands do not see it.',
    input = 'As if typed into chat (sampProcessChatInput): /commands of your installed mods run, anything else goes to the server.',
    reconnect = 'Reconnect to the current server (the shared reconnect worker).',
    reload = 'Reload every MoonLoader script, this one included.',
}
local TEXT_ACTIONS = linesM.TEXT_ACTIONS   -- keybinds.lines: the text side of a bind

local STATE_ORDER = {'onFoot', 'car', 'bike', 'boat', 'heli', 'plane'}
local ALLOW_ORDER = {'chat', 'dialog', 'console'}
local TYPE_SET = {KeyDown = true, KeyPressed = true}

-- Limits on what a file may hold. SA-MP drops chat past 144 characters anyway.
local MAX_BINDS, MAX_LINES, MAX_KEYS = 200, 20, 4
local MAX_NAME, MAX_TEXT, MAX_WAIT = 48, 144, 600000
local UI_SCALE_MIN, UI_SCALE_MAX = 0.5, 2.0   -- akacross.interface's slider range

-- The layout version each file is written at. Bump one, and add a migration
-- for it or raise its wipeBelow, whenever that file's shape changes (SCHEMAS).
local BINDS_SCHEMA, INTERFACE_SCHEMA = 1, 2

local flags = configM.flags

local function newBind(name, keys, types, states, lines)
    return {name = name, enabled = true, keys = keys or {}, types = types or {}, toggle = false,
            states = flags(STATE_ORDER, states), leo = false, driver = false, allow = flags(ALLOW_ORDER),
            lines = lines or {}}
end

local function line(action, text, wait) return {action = action, text = text or '', wait = wait or 0} end

local Keybinds = {
    schema = BINDS_SCHEMA,
    Settings = {
        enabled = true,
        closestRange = 5.0,      -- metres, for the closestPlayer* placeholders
        holdWhileMuted = true,   -- skip binds that chat while akacross.rp says muted
    },
    Binds = {
        newBind("Nos", {VK_NUMPAD5}, {'KeyPressed'}, {car = true}, {line('server', '/nos')}),
        newBind("Vstorage", {VK_END}, {'KeyPressed'}, {car = true, onFoot = true}, {line('server', '/vst')}),
        newBind("PVLock", {VK_DELETE}, {'KeyPressed'}, {car = true, onFoot = true}, {line('server', '/pvlock')}),
        newBind("Reload Scripts", {VK_CONTROL, VK_R}, {'KeyDown', 'KeyPressed'}, nil, {line('reload')}),
    }
}

local screenX, screenY = getScreenResolution()
screenRes = imgui.ImVec2(screenX, screenY) -- global: akacross.scale reads it

local Interface = {
    schema = INTERFACE_SCHEMA,
    uiScale = new.float[1](1.0),
    position = imgui.ImVec2(screenRes.x / 2, screenRes.y / 2),
    Menu = {Toggle = new.bool(true), Keys = {}, Types = {}},
}

-- The objects the rest of the script holds on to (the window registry keeps
-- `position`, the interface tab `uiScale`). cjc loads cdata INTO them, so they
-- survive a load; a file that puts a different type under the same key would
-- replace them, and they are put back from here.
local INTERFACE_OBJECTS = {
    uiScale = Interface.uiScale, position = Interface.position,
    Menu = Interface.Menu, Toggle = Interface.Menu.Toggle,
}

-- Shipped binds, captured before any load. cfg:reset cannot be used for the
-- binds: the clear hook empties Binds before cjc snapshots its defaults (the
-- same trap akacross.keybinds documents for chords).
local shippedKeybinds = deepCopy(Keybinds)
-- The Menu key's bind set (akacross.hotkeys), made below with the window's
-- bool; the interface reset reaches it through this.
local menuSet

-- ---------------------------------------------------------------------------
-- Schema: field specs (the engine is akacross.config's - see its SCHEMA)
-- ---------------------------------------------------------------------------
--[[
    Every field binds.json may hold, as data. akacross.config rebuilds the file
    from these specs on load: nothing in it is kept by reference, unknown
    fields are dropped, and a value of the wrong type or out of range becomes
    the field's default (or is clamped). Adding a setting is one row here.

    Each file carries `schema`, the layout version it was written at (BINDS_
    SCHEMA, INTERFACE_SCHEMA). TO CHANGE A LAYOUT: bump it, then either add
    `migrations[old] = function(t) ... end` at the registration below (the
    table as loaded, before the specs run, so read the OLD field names) or
    raise `wipeBelow` to discard older files - a wiped file is kept as
    <name>.schema<N>.json and the player is told once.
]]
local BIND_FIELDS, BINDS_FILE_FIELDS
do
    local SETTINGS_FIELDS = {
        {key = 'enabled', kind = 'boolean', default = true},
        {key = 'closestRange', kind = 'number', default = 5.0, min = 1.0, max = 30.0},
        {key = 'holdWhileMuted', kind = 'boolean', default = true},
    }

    local LINE_FIELDS = {
        {key = 'action', kind = 'enum', set = ACTION_SET, required = true},
        {key = 'text', kind = 'text', default = '', max = MAX_TEXT,
         onlyIf = function(l) return TEXT_ACTIONS[l.action] end, empty = ''},
        {key = 'wait', kind = 'integer', default = 0, min = 0, max = MAX_WAIT},
    }

    BIND_FIELDS = {
        {key = 'name', kind = 'text', max = MAX_NAME, default = function(i) return 'Keybind ' .. tostring(i or 1) end},
        {key = 'enabled', kind = 'boolean', default = true},
        {key = 'chord', kind = 'chord', maxKeys = MAX_KEYS},
        {key = 'toggle', kind = 'boolean', default = false},
        {key = 'states', kind = 'flags', keys = STATE_ORDER},
        {key = 'leo', kind = 'boolean', default = false},
        {key = 'driver', kind = 'boolean', default = false},
        {key = 'allow', kind = 'flags', keys = ALLOW_ORDER},
        {key = 'lines', kind = 'list', item = LINE_FIELDS, max = MAX_LINES},
    }

    BINDS_FILE_FIELDS = {
        {key = 'Settings', kind = 'table', fields = SETTINGS_FIELDS},
        {key = 'Binds', kind = 'list', item = BIND_FIELDS, max = MAX_BINDS},
    }
end

local cleanText, wholeNumber = configM.cleanText, configM.wholeNumber

local function sanitizeBind(raw, index) return configM.conformFields(BIND_FIELDS, raw, index) end

-- `pollerDirty`: the binds changed, rebuild the hotkey poller. A config edit
-- the script knows about tells the autosave to look now (cfg:touch).
local pollerDirty = true
local cfg
local function markConfigDirty() if cfg then cfg:touch() end end

--- Rebuild binds.json's table IN PLACE (cjc's save metatable is on it): after
--- an import or a restore, the same pass a load runs.
local function conformKeybinds()
    local fresh = configM.conformFields(BINDS_FILE_FIELDS, Keybinds)
    for key in pairs(Keybinds) do Keybinds[key] = nil end
    for key, value in pairs(fresh) do Keybinds[key] = value end
    Keybinds.schema = BINDS_SCHEMA
    pollerDirty = true
    markConfigDirty()
end

local function restoreShippedKeybinds()
    for key in pairs(Keybinds) do Keybinds[key] = nil end
    for key, value in pairs(deepCopy(shippedKeybinds)) do Keybinds[key] = value end
    pollerDirty = true
end

-- The release (akacross.updater): the offer-only update flow every mod shares,
-- its state in config/keybinds/update.json. The UI half is akacross.update_ui.
-- The in-game changelog (META-4), newest first: /keybinds version and the
-- "updated to" notice read it. Player-facing lines only.
local CHANGELOG = {
    ["0.2.4"] = {
        "Hides under open.mp's in-game server browser (F9) again with open.mp launcher 1.7, whose updated client it did not recognise.",
    },
    ["0.2.3"] = {
        "Hidden while open.mp's in-game server browser (F9) is open, so nothing draws over it; it comes back when the browser closes.",
        "Binds do not fire while the server browser is open (typing in its search box), as with the scoreboard.",
    },
    ["0.2.2"] = {
        "A missing or damaged file is repaired from this version's own copy, never a newer one.",
        "Your menu key carries over to its new name, Menu.",
        "Settings save themselves two seconds after you stop changing them, and when the game closes.",
        "Updates are offered, never installed on their own: Interface tab > Updates shows what an update would download, and /keybinds update installs it. Checking at startup is off by default.",
        "Menus and on-screen panels redraw only when something changes or you use them, which leaves more frames for the game; /perf shows what every akacross mod costs per frame.",
        "A key you have just bound no longer fires on the same press that bound it.",
        "Closing the game no longer releases graphics objects into a device that is shutting down (a crash on exit).",
        "/keybinds version shows this list.",
    },
}

local release = updaterM.release{
    changeLog = CHANGELOG,
    label = 'Keybinds', mod = MOD_ID, repo = REPO_URL, version = scriptVersion,
    scriptPath = thisScriptRef.path, command = '/keybinds', changeLog = changeLog, log = log,
    say = formattedAddChatMessage,
    toast = function(text, kind) notification.Notification(scriptName:upperFirst(), text, kind or 'info', 8.0) end,
    reload = function() thisScriptRef:reload() end,
}

cfg = configM.open(scriptName)
    :register('binds', Keybinds, {
        clear = function(config, raw)
            if raw:find('"Binds"', 1, true) then config.Binds = {} end
        end,
        schema = {version = BINDS_SCHEMA, wipeBelow = 1, inFile = 'schema', migrations = {},
                  fields = BINDS_FILE_FIELDS, reset = restoreShippedKeybinds,
                  conform = function() pollerDirty = true end},
    })
    :register('interface', Interface, {
        clear = hotkeysM.clearSaved,
        schema = {version = INTERFACE_SCHEMA, wipeBelow = 1, inFile = 'schema',
                  -- 1 -> 2: MenuKey is Menu, the name every mod's menu bind has.
                  -- A renamed key never loads, so the saved chord is read from
                  -- the raw text, INTO the held object.
                  migrations = {[1] = function(t, raw)
                      t.MenuKey = nil
                      local old = hotkeysM.chordFromRaw(raw, 'MenuKey')
                      if not old then return end
                      local held = INTERFACE_OBJECTS.Menu
                      held.Keys, held.Types = old.Keys, old.Types
                      if old.enabled ~= nil then INTERFACE_OBJECTS.Toggle[0] = old.enabled end
                  end},
                  ranges = {uiScale = {UI_SCALE_MIN, UI_SCALE_MAX}},
                  -- the held objects and the scale are the library's; this
                  -- drops what the file should not hold and checks the chord
                  conform = function()
                      for key in pairs(Interface) do
                          if not INTERFACE_OBJECTS[key] and key ~= 'schema' then Interface[key] = nil end
                      end
                      local menuKey = Interface.Menu
                      for key in pairs(menuKey) do
                          if key ~= 'Toggle' and key ~= 'Keys' and key ~= 'Types' then menuKey[key] = nil end
                      end
                      menuKey.Keys, menuKey.Types = configM.conformChord(menuKey.Keys, menuKey.Types, MAX_KEYS)
                      local pos = Interface.position
                      if pos.x ~= pos.x or pos.y ~= pos.y then pos.x, pos.y = screenRes.x / 2, screenRes.y / 2 end
                  end,
                  reset = function()
                      Interface.uiScale[0] = 1.0
                      Interface.position.x, Interface.position.y = screenRes.x / 2, screenRes.y / 2
                      INTERFACE_OBJECTS.Toggle[0] = true
                      menuSet:reset()
                  end},
    })
cfg:autosave{quiet = 2000}
release:register(cfg)

-- ---------------------------------------------------------------------------
-- Game facts
-- ---------------------------------------------------------------------------
local INJURED_ANIM = 746   -- the downed animation sputnik keys "injured" on
local LEO_BADGES = {LSPD = true, FBI = true, ARES = true, SASD = true, NOOSE = true}

local function localId()
    local ok, id = sampGetPlayerIdByCharHandle(playerPed)
    return ok and id or nil
end

local function nickname(id)
    if not id then return nil end
    local ok, name = pcall(sampGetPlayerNickname, id)
    return ok and name or nil
end

--- akacross.badges for a player, against the detected server only. Unknown
--- server -> nil, never a guess (see badges.lua).
local function badgeOf(id)
    if not id or not rpM.detected() then return nil end
    local ok, color = pcall(sampGetPlayerColor, id)
    return ok and badgesM.lookup(rpM.profileId(), color) or nil
end

local function isInjured(id)
    local ok, anim = pcall(sampGetPlayerAnimationId, id)
    return ok and anim == INJURED_ANIM
end

--- Nearest streamed player within Settings.closestRange, optionally filtered.
local function nearestPlayer(filter)
    local px, py, pz = getCharCoordinates(playerPed)
    local bestId, bestDist = nil, Keybinds.Settings.closestRange
    for _, handle in ipairs(getAllChars()) do
        if handle ~= playerPed and doesCharExist(handle) then
            local ok, id = sampGetPlayerIdByCharHandle(handle)
            if ok then
                local x, y, z = getCharCoordinates(handle)
                local dist = getDistanceBetweenCoords3d(px, py, pz, x, y, z)
                if dist <= bestDist and (not filter or filter(id, handle)) then
                    bestId, bestDist = id, dist
                end
            end
        end
    end
    return bestId
end

local function targetedPlayer()
    local ok, handle = getCharPlayerIsTargeting(playerHandle)
    if not ok then return nil end
    local okId, id = sampGetPlayerIdByCharHandle(handle)
    return okId and id or nil
end

local function currentCar()
    if not isCharInAnyCar(playerPed) then return nil end
    return storeCarCharIsInNoSave(playerPed)
end

-- ---------------------------------------------------------------------------
-- Placeholders
-- ---------------------------------------------------------------------------
--[[
    One resolver per {name}. A resolver gets the per-activation context and
    returns a string, or nil to hold the bind. The context memoizes, so
    {closestPlayerId} and {closestPlayerName} in one bind name the SAME player
    even if someone steps closer between the two lookups.
]]
local firstName = linesM.firstName

local function closest(ctx)
    if ctx.closest == nil then ctx.closest = nearestPlayer() or false end
    return ctx.closest or nil
end
local function closestInjured(ctx)
    if ctx.closestInjured == nil then
        ctx.closestInjured = nearestPlayer(function(id) return isInjured(id) end) or false
    end
    return ctx.closestInjured or nil
end
local function targeted(ctx)
    if ctx.targeted == nil then ctx.targeted = targetedPlayer() or false end
    return ctx.targeted or nil
end

local function idString(id) return id and tostring(id) or nil end

local PLACEHOLDERS = {
    {name = 'myId', desc = 'Your player id', resolve = function() return idString(localId()) end},
    {name = 'myName', desc = 'Your nickname', resolve = function() return nickname(localId()) end},
    {name = 'myFirstName', desc = 'Your nickname up to the first underscore',
     resolve = function() return firstName(nickname(localId())) end},
    {name = 'myBadge', desc = 'Your faction badge by player colour (LSPD, FBI, ...); needs the server detected',
     resolve = function() return badgeOf(localId()) end},
    {name = 'closestPlayerId', desc = 'Id of the nearest player in range', resolve = function(ctx) return idString(closest(ctx)) end},
    {name = 'closestPlayerName', desc = 'Nickname of the nearest player in range',
     resolve = function(ctx) return nickname(closest(ctx)) end},
    {name = 'closestPlayerFirstName', desc = 'First name of the nearest player in range',
     resolve = function(ctx) return firstName(nickname(closest(ctx))) end},
    {name = 'closestPlayerInjured', desc = 'Id of the nearest downed player in range',
     resolve = function(ctx) return idString(closestInjured(ctx)) end},
    {name = 'targetedPlayerId', desc = 'Id of the player you are aiming at', resolve = function(ctx) return idString(targeted(ctx)) end},
    {name = 'targetedPlayerName', desc = 'Nickname of the player you are aiming at',
     resolve = function(ctx) return nickname(targeted(ctx)) end},
    {name = 'targetedPlayerFirstName', desc = 'First name of the player you are aiming at',
     resolve = function(ctx) return firstName(nickname(targeted(ctx))) end},
    {name = 'targetedPlayerInjured', desc = 'Id of the player you are aiming at, only if downed',
     resolve = function(ctx)
        local id = targeted(ctx)
        return id and isInjured(id) and tostring(id) or nil
     end},
    {name = 'currentZone', desc = 'Your zone (held inside interiors)',
     resolve = function()
        local zone = playerM.zoneOf(playerPed)
        return zone ~= 'Interior' and zone or nil
     end},
    {name = 'currentSubZone', desc = 'Your sub-zone, where one is named',
     resolve = function() return select(2, playerM.zoneOf(playerPed)) end},
    {name = 'vehicleName', desc = 'The vehicle you are in',
     resolve = function()
        local car = currentCar()
        return car and getVehicleName(getCarModel(car)) or nil
     end},
    {name = 'vehicleId', desc = 'SA-MP id of the vehicle you are in',
     resolve = function()
        local car = currentCar()
        if not car then return nil end
        local ok, id = sampGetVehicleIdByCarHandle(car)
        return ok and tostring(id) or nil
     end},
    {name = 'health', desc = 'Your health', resolve = function() return tostring(getCharHealth(playerPed)) end},
    {name = 'armour', desc = 'Your armour', resolve = function() return tostring(getCharArmour(playerPed)) end},
    {name = 'time', desc = 'Local time, HH:MM', resolve = function() return os.date('%H:%M') end},
}
local PLACEHOLDER_BY_NAME = {}
for _, p in ipairs(PLACEHOLDERS) do PLACEHOLDER_BY_NAME[p.name] = p end

-- The palette's insert text for the forms that take arguments.
local PATTERN_PLACEHOLDERS = {
    {token = '{random(Hey|Howdy|Hiya)}', desc = 'One option at random, split on |'},
    {token = '{toggle(/backup|/nobackup)}', desc = 'First option on odd presses, second on even. Needs "Toggle action state".'},
    {token = '{newline:1000}', desc = 'Split here and wait N ms before the rest (sputnik form)'},
}

-- The text side - {name}, {toggle(...)}, {random(...)}, {newline:ms}, and
-- holding a bind whole when a placeholder has no value - is keybinds.lines'.
local RESOLVERS = {}
for name, p in pairs(PLACEHOLDER_BY_NAME) do RESOLVERS[name] = p.resolve end
local newContext = linesM.newContext
local function expandLines(lines, ctx) return linesM.expandLines(lines, ctx, RESOLVERS) end

-- ---------------------------------------------------------------------------
-- Conditions
-- ---------------------------------------------------------------------------
local STATE_CHECKS = {
    onFoot = function() return isCharOnFoot(playerPed) end,
    car = function()
        return isCharInAnyCar(playerPed) and not isCharInAnyBoat(playerPed) and not isCharInAnyHeli(playerPed)
            and not isCharInAnyPlane(playerPed) and not isCharOnAnyBike(playerPed)
    end,
    bike = function() return isCharOnAnyBike(playerPed) end,
    boat = function() return isCharInAnyBoat(playerPed) end,
    heli = function() return isCharInAnyHeli(playerPed) end,
    plane = function() return isCharInAnyPlane(playerPed) end,
}

local function hasLeoBadge() return LEO_BADGES[badgeOf(localId()) or ''] == true end
local function isDriver()
    local car = currentCar()
    return car ~= nil and getDriverOfCar(car) == playerPed
end

--- nil when the bind may run, else the reason it may not (keybinds.lines).
local function blockedBy(bind)
    local allow = bind.allow
    return linesM.blocked(bind, {
        ui = not checkChatDialogScoreboardConsolePause(not allow.chat, not allow.dialog, true, not allow.console, true),
        state = function(key) return STATE_CHECKS[key]() end,
        leo = bind.leo and hasLeoBadge(),
        driver = bind.driver and isDriver(),
    }, STATE_ORDER)
end

-- ---------------------------------------------------------------------------
-- Execution
-- ---------------------------------------------------------------------------
local toggleStates = setmetatable({}, {__mode = 'k'})
local running = setmetatable({}, {__mode = 'k'})
local lastEvent = 'No bind has fired this session.'

local function setEvent(fmt, ...)
    lastEvent = fmt:format(...)
    log.debug('%s', lastEvent)
end

-- The closed set of things a line can do. Text is stored in the game's
-- codepage (CP1251); the editor converts at its edge.
local PERFORM = {
    server = function(segment) sampSendChat(segment.text) end,
    input = function(segment) sampProcessChatInput(segment.text) end,
    reconnect = function() reconnectToServer('manual') end,
    reload = function() reloadScripts() end,
}

local function chats(segments)
    for _, segment in ipairs(segments) do
        if TEXT_ACTIONS[segment.action] then return true end
    end
    return false
end

--[[
    runBind(bind, opts) -> started, reason | segments

    opts.force   skip the conditions (the editor's Run now)
    opts.preview return the expanded segments instead of performing them

    One run per bind at a time: a chord held through a multi-line action must
    not start a second copy under the first. A toggle flips only when the bind
    actually runs, so a held bind does not silently desync its on/off state.
]]
local function runBind(bind, opts)
    opts = opts or {}
    if running[bind] then return false, 'still running' end
    if not opts.force and not opts.preview then
        local reason = blockedBy(bind)
        if reason then return false, reason end
    end

    local state = nil
    if bind.toggle then state = not (toggleStates[bind] or false) end
    local segments, missing = expandLines(bind.lines, newContext(state))
    if not segments then return false, ('{%s} has no value'):format(missing) end
    if opts.preview then return true, segments end
    if #segments == 0 then return false, 'no lines' end
    if Keybinds.Settings.holdWhileMuted and rpM.muted() and chats(segments) then
        return false, ('muted for %ds'):format(math.ceil(rpM.muteRemaining()))
    end

    if bind.toggle then toggleStates[bind] = state end
    running[bind] = true
    lua_thread.create(function()
        local ok, err = pcall(function()
            for i, segment in ipairs(segments) do
                if terminating then return end
                PERFORM[segment.action](segment)
                if segment.wait > 0 and i < #segments then wait(segment.wait) end
            end
        end)
        running[bind] = nil
        if not ok then log.error('bind %s: %s', bind.name, tostring(err)) end
    end)
    return true
end

local function fire(bind)
    local ok, reason = runBind(bind)
    if ok then
        setEvent('%s fired at %s.', bind.name, os.date('%H:%M:%S'))
    elseif reason ~= 'still running' then
        setEvent('%s held: %s.', bind.name, reason)
    end
end

-- ---------------------------------------------------------------------------
-- Poller: config binds bridged to the shared {Toggle, Keys, Types} shape
-- ---------------------------------------------------------------------------
local menu = new.bool(false)
local runtimeBinds = setmetatable({}, {__mode = 'k'})

local MENU_KEY_ROWS = {
    {key = 'Menu', label = 'Open editor', trigger = 'KeyPressed',
     desc = 'Toggles this window. Unbound by default; /keybinds does the same.'},
}
-- The Menu key (akacross.hotkeys): made before the config loads, over a table
-- holding ONLY the bind - Interface also holds cdata (uiScale, position).
menuSet = hotkeysM.set{binds = {Menu = Interface.Menu}, rows = MENU_KEY_ROWS, menu = menu, log = log}

-- The player's binds, rebuilt into a set whenever they change. `guards =
-- false`: each bind says itself whether it may fire over chat, a dialog or
-- the console (bind.allow, checked in runBind).
local userSet, userActions

--[[
    The chord is copied INTO the bridge only when the bridge is made. After
    that the editor owns it: akacross.keybinds finishes a keyboard rebind in
    onWindowMessage, between frames, by giving rb fresh Keys/Types, and
    syncRuntimeBind copies them back to the bind. Re-copying bind.keys here on
    every call - as the first 0.2.0 did - ran at the top of the next frame,
    before that sync, and put the old chord straight back: no keyboard rebind
    ever stuck. A bind whose chord is replaced wholesale is a new table (restore,
    import, conform), so it gets a new bridge.
]]
local function runtimeBindFor(bind)
    local rb = runtimeBinds[bind]
    if not rb then
        rb = {Toggle = new.bool(bind.enabled), Keys = bind.keys, Types = bind.types, source = bind}
        runtimeBinds[bind] = rb
    end
    rb.Toggle[0] = bind.enabled
    return rb
end

--- The editor replaces Keys/Types wholesale on a rebind; copy that back.
local function syncRuntimeBind(bind, rb)
    local changed = false
    if rb.Keys ~= bind.keys then bind.keys = rb.Keys; changed = true end
    if rb.Types ~= bind.types then bind.types = rb.Types; changed = true end
    if rb.Toggle[0] ~= bind.enabled then bind.enabled = rb.Toggle[0]; changed = true end
    if changed then markConfigDirty() end
end

local function rebuildPoller()
    local binds, actions = {}, {}
    for _, bind in ipairs(Keybinds.Binds) do
        binds[bind] = runtimeBindFor(bind)
        actions[bind] = function() fire(bind) end
    end
    userSet = hotkeysM.set{binds = binds, guards = false, log = log}
    userActions = actions
    pollerDirty = false
end

local function userBindsAllowed() return Keybinds.Settings.enabled and not menu[0] end


-- ---------------------------------------------------------------------------
-- Fonts and scale
-- ---------------------------------------------------------------------------
-- The UI half every mod shares: fonts (the menu face with icons), the
-- OnInitialize sequence, the scale commit, the registry with the shared title
-- bar, the frame and its cursor/layer wiring. keybinds adds its window below.
local app = appM.new{
    imgui = imgui, scale = scaleM, style = styleM, window = windowM, cursor = cursorM,
    notification = notification, fontAtlas = fontAtlasM, icons = uiM, imguiF = imguiF,
    name = scriptName, label = shortName:upper(), log = log,
    alive = function() return not terminating end,
    accent = ACCENT, accentDim = ACCENT_DIM, uiScale = Interface.uiScale,
    screenRes = screenRes,
}
local windows = app.windows

-- ---------------------------------------------------------------------------
-- Editor helpers
-- ---------------------------------------------------------------------------
local function icon(name, text)
    local glyph = uiM.icon(name)
    if glyph == '' then return text end
    return text and (glyph .. ' ' .. text) or glyph
end

local scratchBool = new.bool(false)
local scratchInt = new.int(0)
local scratchFloat = new.float[1](0)

--- Checkbox over a plain Lua boolean field.
local function checkboxField(label, tbl, field, tooltip)
    scratchBool[0] = tbl[field] == true
    local changed = imgui.Checkbox(label, scratchBool)
    if changed then
        tbl[field] = scratchBool[0]
        markConfigDirty()
    end
    if tooltip then imguiF.CustomTooltip(tooltip) end
    return changed
end

-- InputText buffers, refreshed only when the text they mirror changed
-- underneath them (a selection change, a reorder, a conversion).
local buffers = {}
local function bufferFor(key, size, text)
    local b = buffers[key]
    if not b or b.size ~= size then
        b = {buf = ffi.new('char[?]', size), size = size, text = nil}
        buffers[key] = b
    end
    if b.text ~= text then
        setBuffer(b.buf, text)
        b.text = text
    end
    return b
end
local function readBuffer(b)
    b.text = str(b.buf)
    return b.text
end

local function chordConflicts(bind)
    if #bind.keys == 0 then return nil end
    local mine = keybindsM.bindLabel({Keys = bind.keys})
    local names = {}
    for _, other in ipairs(Keybinds.Binds) do
        if other ~= bind and other.enabled and #other.keys > 0
           and keybindsM.bindLabel({Keys = other.keys}) == mine then
            names[#names + 1] = other.name
        end
    end
    return #names > 0 and table.concat(names, ', ') or nil
end

-- ---------------------------------------------------------------------------
-- Editor state
-- ---------------------------------------------------------------------------
local selected = 1
local mainTabs = {'Binds', 'Game Controls', 'Interface'}
local mainTab = 1
local bindTabs = {'Actions', 'Conditions', 'Hotkey'}
local bindTab = 1
local deleteConfirm, restoreConfirm = nil, false
local insertTarget = nil          -- {bind, line} the palette appends to
local preview = nil               -- {bind, lines | error}
local filterBuffer = ffi.new('char[128]')
local editorBinds = {active = nil}
local editorRows = {{key = 'active', label = 'Shortcut', trigger = 'KeyPressed'}}

-- Under the selected bind's chord: tap or hold, and what else has the chord.
local function hotkeyOptions()
    local rb = editorBinds.active
    if not rb then return end
    imgui.TextDisabled('The last key decides tap (fires once) or hold (fires every frame).')
    imgui.PushItemWidth(scaleM.f(170))
    if imgui.BeginCombo('Last key##trigger', editorRows[1].trigger) then
        for _, trigger in ipairs({'KeyPressed', 'KeyDown'}) do
            if imgui.Selectable(trigger, editorRows[1].trigger == trigger) then
                rb.Types[math.max(1, #rb.Types)] = trigger
                editorRows[1].trigger = trigger
                markConfigDirty()
            end
        end
        imgui.EndCombo()
    end
    imgui.PopItemWidth()
    local conflicts = chordConflicts(rb.source)
    if conflicts then
        imgui.TextColored(imgui.ImVec4(1.0, 0.7, 0.3, 1.0), 'Same chord as: %s', u8(conflicts))
    end
end
-- The editor over the selected bind only: one row, never polled.
local editorSet = hotkeysM.set{binds = editorBinds, rows = editorRows, extras = hotkeyOptions, log = log}

local function toast(text, kind, secs)
    notification.Notification(scriptName:upperFirst(), text, kind or 'success', secs or 4.0)
end

local function selectBind(index)
    selected = index
    bindTab = 1
    deleteConfirm, insertTarget, preview = nil, nil, nil
    editorSet:cancel()   -- an armed rebind belongs to the bind being left
end

local function addBind(template)
    local bind = template and sanitizeBind(deepCopy(template), #Keybinds.Binds + 1)
        or newBind('New Keybind', {}, {}, nil, {line('input', '/command')})
    if template then bind.name = cleanText(bind.name .. ' (copy)', MAX_NAME) end
    Keybinds.Binds[#Keybinds.Binds + 1] = bind
    selectBind(#Keybinds.Binds)
    pollerDirty = true
    markConfigDirty()
end

local function moveBind(index, delta)
    local target = index + delta
    if target < 1 or target > #Keybinds.Binds then return end
    local list = Keybinds.Binds
    list[index], list[target] = list[target], list[index]
    selected = target
    markConfigDirty()
end

--- What the bind does, as one searchable line.
local function describeLines(bind)
    local parts = {}
    for _, l in ipairs(bind.lines) do
        parts[#parts + 1] = TEXT_ACTIONS[l.action] and l.text or ACTION_LABEL[l.action]
    end
    return table.concat(parts, ' ')
end

-- ---------------------------------------------------------------------------
-- Editor: bind list
-- ---------------------------------------------------------------------------
local function renderBindList(height)
    imgui.BeginChild('##kbList', imgui.ImVec2(scaleM.f(230), height), true)
    styleM.section('Binds')
    imgui.PushItemWidth(-1)
    imgui.InputText('##kbFilter', filterBuffer, sizeof(filterBuffer))
    imgui.PopItemWidth()
    imguiF.CustomTooltip('Filter by name or line text.')
    local filter = str(filterBuffer):lower()

    local shown = 0
    for index, bind in ipairs(Keybinds.Binds) do
        local matches = filter == '' or u8(bind.name):lower():find(filter, 1, true)
            or u8(describeLines(bind)):lower():find(filter, 1, true)
        if matches then
            shown = shown + 1
            imgui.PushIDInt(index)
            if imgui.Selectable(u8(bind.name) .. '##kbBind', selected == index) then selectBind(index) end
            imgui.TextDisabled('%s', ('%s  |  %s'):format(
                bind.enabled and 'On' or 'Off', keybindsM.bindLabel({Keys = bind.keys})))
            imgui.PopID()
        end
    end
    if shown == 0 then imgui.TextDisabled('No matching binds.') end
    imgui.Spacing()
    if #Keybinds.Binds < MAX_BINDS
       and imgui.Button(icon('PLUS', 'New bind') .. '##kbNew', imgui.ImVec2(-1, 0)) then
        addBind()
    end
    imgui.EndChild()
end

-- ---------------------------------------------------------------------------
-- Editor: actions
-- ---------------------------------------------------------------------------
local function renderPalette(bind)
    styleM.section('Placeholders')
    imgui.TextDisabled('Click to append to the line you last edited.')
    local avail = imgui.GetContentRegionAvail().x
    local x = 0
    local function chip(token, desc)
        local w = imgui.CalcTextSize(token).x + imgui.GetStyle().FramePadding.x * 2
        if x > 0 and x + w < avail then imgui.SameLine() else x = 0 end
        if imgui.SmallButton(token) then
            local target = insertTarget and insertTarget.bind == bind and bind.lines[insertTarget.line]
            if not (target and TEXT_ACTIONS[target.action]) then
                target = nil
                for i = #bind.lines, 1, -1 do
                    if TEXT_ACTIONS[bind.lines[i].action] then target = bind.lines[i] break end
                end
            end
            if not target and #bind.lines < MAX_LINES then
                target = line('input')
                bind.lines[#bind.lines + 1] = target
            end
            if target then
                target.text = cleanText(target.text == '' and token or (target.text .. ' ' .. token), MAX_TEXT)
                markConfigDirty()
            end
        end
        imguiF.CustomTooltip(desc)
        x = x + w + imgui.GetStyle().ItemSpacing.x
    end
    for _, p in ipairs(PLACEHOLDERS) do chip('{' .. p.name .. '}', p.desc) end
    for _, p in ipairs(PATTERN_PLACEHOLDERS) do chip(p.token, p.desc) end
end

local function renderLines(bind)
    local removeAt, moveFrom, moveBy
    for j, l in ipairs(bind.lines) do
        imgui.PushIDInt(j)
        imgui.PushItemWidth(scaleM.f(130))
        if imgui.BeginCombo('##action', ACTION_LABEL[l.action]) then
            for _, action in ipairs(ACTIONS) do
                if imgui.Selectable(ACTION_LABEL[action], l.action == action) then
                    l.action = action
                    if not TEXT_ACTIONS[action] then l.text = '' end
                    markConfigDirty()
                end
                imguiF.CustomTooltip(ACTION_TIP[action])
            end
            imgui.EndCombo()
        end
        imgui.PopItemWidth()
        imgui.SameLine()
        if TEXT_ACTIONS[l.action] then
            imgui.PushItemWidth(-1)
            local b = bufferFor(('line:%s:%d'):format(tostring(bind), j), 512, u8(l.text))
            if imgui.InputText('##text', b.buf, b.size) then
                l.text = cleanText(u8:decode(readBuffer(b)), MAX_TEXT)
                b.text = u8(l.text)
                markConfigDirty()
            end
            if imgui.IsItemActive() then insertTarget = {bind = bind, line = j} end
            imgui.PopItemWidth()
        else
            imgui.TextDisabled('%s', ACTION_TIP[l.action])
        end

        imgui.TextDisabled('then wait')
        imgui.SameLine()
        imgui.PushItemWidth(scaleM.f(90))
        scratchInt[0] = l.wait
        if imgui.InputInt('ms##wait', scratchInt, 100, 1000) then
            l.wait = wholeNumber(scratchInt[0], 0, MAX_WAIT, 0)
            markConfigDirty()
        end
        imgui.PopItemWidth()
        imgui.SameLine()
        if imgui.SmallButton(icon('ARROW_UP', 'Up')) then moveFrom, moveBy = j, -1 end
        imgui.SameLine()
        if imgui.SmallButton(icon('ARROW_DOWN', 'Down')) then moveFrom, moveBy = j, 1 end
        imgui.SameLine()
        if imgui.SmallButton(icon('TIMES', 'Remove')) then removeAt = j end
        imgui.Separator()
        imgui.PopID()
    end
    if removeAt then
        table.remove(bind.lines, removeAt)
        insertTarget = nil
        markConfigDirty()
    elseif moveFrom then
        local to = moveFrom + moveBy
        if to >= 1 and to <= #bind.lines then
            bind.lines[moveFrom], bind.lines[to] = bind.lines[to], bind.lines[moveFrom]
            markConfigDirty()
        end
    end
    if #bind.lines < MAX_LINES and imgui.Button(icon('PLUS', 'Add line')) then
        bind.lines[#bind.lines + 1] = line('input')
        insertTarget = {bind = bind, line = #bind.lines}
        markConfigDirty()
    end
end

local function renderPreview(bind)
    if not preview or preview.bind ~= bind then return end
    styleM.section('Preview')
    if preview.error then
        imgui.TextColored(imgui.ImVec4(1.0, 0.7, 0.3, 1.0), 'Held: %s', preview.error)
        return
    end
    if #preview.lines == 0 then imgui.TextDisabled('Nothing to do.') end
    for _, seg in ipairs(preview.lines) do
        if TEXT_ACTIONS[seg.action] then
            imgui.TextWrapped('%s', u8(seg.text))
        else
            imgui.TextDisabled('[%s]', ACTION_LABEL[seg.action])
        end
        if seg.wait > 0 then imgui.TextDisabled('wait %d ms', seg.wait) end
    end
end

local function renderActions(bind)
    styleM.section('Lines')
    if imgui.Button(icon('EYE', 'Preview')) then
        local ok, result = runBind(bind, {preview = true})
        preview = ok and {bind = bind, lines = result} or {bind = bind, error = result}
    end
    imguiF.CustomTooltip('Resolve the placeholders against the game right now, without sending.')
    imgui.SameLine()
    if imgui.Button(icon('PLAY', 'Run now')) then
        local ok, reason = runBind(bind, {force = true})
        if not ok then toast(('Held: %s'):format(reason), 'warn', 4.0) end
    end
    imguiF.CustomTooltip('Run it now, ignoring conditions. Placeholders still have to resolve.')

    renderLines(bind)
    renderPreview(bind)
    renderPalette(bind)
end

-- ---------------------------------------------------------------------------
-- Editor: conditions and hotkey
-- ---------------------------------------------------------------------------
local STATE_LABELS = {onFoot = 'On foot', car = 'Car', bike = 'Bike', boat = 'Boat', heli = 'Helicopter', plane = 'Plane'}

local function renderConditions(bind)
    styleM.section('Player state')
    imgui.TextDisabled('Any ticked state allows the bind. None ticked: any state.')
    for i, key in ipairs(STATE_ORDER) do
        if i > 1 and (i - 1) % 3 ~= 0 then imgui.SameLine(scaleM.f(20 + ((i - 1) % 3) * 150)) end
        checkboxField(STATE_LABELS[key] .. '##state', bind.states, key)
    end

    styleM.section('Must also be true')
    checkboxField('LEO badge##cond', bind, 'leo',
        'Your player colour is an LSPD, FBI, ARES, SASD or NOOSE badge on the detected server.')
    imgui.SameLine(scaleM.f(170))
    checkboxField('Driver seat##cond', bind, 'driver', 'In a vehicle, and driving it.')
    imgui.SameLine(scaleM.f(320))
    styleM.badge(rpM.detected() and ('server: ' .. rpM.profileId()) or 'server: not detected',
        'akacross.rp server profile. Badges are only matched once the server is known.', not rpM.detected())

    styleM.section('Allowed while open')
    checkboxField('Chat input##allow', bind.allow, 'chat')
    imgui.SameLine(scaleM.f(170))
    checkboxField('Dialog##allow', bind.allow, 'dialog')
    imgui.SameLine(scaleM.f(320))
    checkboxField('SF console##allow', bind.allow, 'console')
    imgui.TextDisabled('The pause menu and scoreboard always hold binds.')

    styleM.section('Behaviour')
    checkboxField('Toggle##cond', bind, 'toggle',
        '{toggle(on|off)} uses the first option on one press and the second on the next.')
    if bind.toggle then
        imgui.SameLine()
        imgui.TextDisabled('next: %s', (toggleStates[bind] and 'second option' or 'first option'))
    end
end

local function renderHotkey(bind)
    local rb = runtimeBindFor(bind)
    editorBinds.active = rb
    editorRows[1].trigger = rb.Types[#rb.Types] or 'KeyPressed'
    editorSet:render()
    syncRuntimeBind(bind, rb)
end

local function renderBindDetail(height)
    imgui.BeginChild('##kbDetail', imgui.ImVec2(0, height), true)
    local bind = Keybinds.Binds[selected]
    if not bind then
        styleM.section('No bind selected')
        imgui.TextDisabled('Create a bind on the left to give it an action and a shortcut.')
        imgui.EndChild()
        return
    end

    imgui.PushIDInt(selected)
    styleM.labelled('Name')
    local b = bufferFor('name:' .. tostring(bind), 128, u8(bind.name))
    if imgui.InputText('##name', b.buf, b.size) then
        local name = cleanText(u8:decode(readBuffer(b)), MAX_NAME)
        if name ~= '' then bind.name = name; markConfigDirty() end
    end
    styleM.endLabelled()
    imgui.SameLine()
    if checkboxField('Enabled##bind', bind, 'enabled') then runtimeBindFor(bind) end

    if imgui.SmallButton(icon('COPY', 'Duplicate')) then addBind(bind) end
    imgui.SameLine()
    if imgui.SmallButton(icon('ARROW_UP', 'Move up')) then moveBind(selected, -1) end
    imgui.SameLine()
    if imgui.SmallButton(icon('ARROW_DOWN', 'Move down')) then moveBind(selected, 1) end
    imgui.SameLine()
    if deleteConfirm == bind then
        if imgui.SmallButton('Confirm delete') then
            table.remove(Keybinds.Binds, selected)
            selectBind(math.max(1, math.min(selected, #Keybinds.Binds)))
            pollerDirty = true
            markConfigDirty()
            imgui.PopID()
            imgui.EndChild()
            return
        end
        imgui.SameLine()
        if imgui.SmallButton('Cancel') then deleteConfirm = nil end
    elseif imgui.SmallButton(icon('TRASH', 'Delete')) then
        deleteConfirm = bind
    end

    local previousTab = bindTab
    bindTab = styleM.tabs(bindTabs, bindTab)
    if bindTab ~= previousTab then editorSet:cancel() end
    if bindTab == 1 then renderActions(bind)
    elseif bindTab == 2 then renderConditions(bind)
    else renderHotkey(bind) end
    imgui.PopID()
    imgui.EndChild()
end

-- ---------------------------------------------------------------------------
-- Editor: interface tab
-- ---------------------------------------------------------------------------
local INTERFACE_OPTS = {
    onApply = function() app:requestScale() end,
    factors = {
        {label = 'Menus', value = function() return scaleM.get() end},
        {label = 'Resolution', value = function() return scaleM.auto() end},
    },
}

local function renderInterface()
    INTERFACE_OPTS.uiScale = Interface.uiScale
    interfaceM.render(INTERFACE_OPTS)

    styleM.section('Behaviour')
    styleM.labelled('Closest player range')
    scratchFloat[0] = Keybinds.Settings.closestRange
    if imgui.SliderFloat('##range', scratchFloat, 1.0, 30.0, '%.1f m') then
        Keybinds.Settings.closestRange = scratchFloat[0]
        markConfigDirty()
    end
    styleM.endLabelled()
    imguiF.CustomTooltip('How far the {closestPlayer...} placeholders look.')
    checkboxField('Hold chat binds while muted', Keybinds.Settings, 'holdWhileMuted',
        'Uses the mute akacross.rp reads from server lines, so a bind does not burn more mute time.')
    if rpM.muted() then
        imgui.SameLine()
        styleM.badge(('muted %ds'):format(math.ceil(rpM.muteRemaining())))
    end

    updateUiM.section(release)

    menuSet:render()
end

-- ---------------------------------------------------------------------------
-- Window
-- ---------------------------------------------------------------------------
local cardCache = {key = nil, title = '', right = ''}
local CARD = {
    title = function()
        local on = Keybinds.Settings.enabled
        if cardCache.key ~= on then
            cardCache.key = on
            cardCache.title = on and 'KEYBINDS ON' or 'KEYBINDS OFF'
        end
        return cardCache.title
    end,
    right = function()
        local active = 0
        for _, bind in ipairs(Keybinds.Binds) do
            if bind.enabled and #bind.keys > 0 then active = active + 1 end
        end
        local key = #Keybinds.Binds * 10000 + active
        if cardCache.rightKey ~= key then
            cardCache.rightKey = key
            cardCache.right = ('%d binds, %d active'):format(#Keybinds.Binds, active)
        end
        return cardCache.right
    end,
    status = function()
        if cardCache.eventFor ~= lastEvent then
            cardCache.eventFor, cardCache.event = lastEvent, u8(lastEvent)
        end
        return cardCache.event
    end,
    tooltip = 'Click to switch every bind on or off.',
    onClick = function()
        Keybinds.Settings.enabled = not Keybinds.Settings.enabled
        markConfigDirty()
    end,
}

local SETTINGS_DESIGN = {w = 900, h = 640}
local function closeEditor()
    menu[0] = false
    controlsUI.cancel()   -- the bind editor's capture lapses by itself
end

windows:add(('Keybinds v%s'):format(scriptVersion), {
    open = menu,
    pos = Interface.position,
    pivot = imgui.ImVec2(0.5, 0.5),
    size = imgui.ImVec2(SETTINGS_DESIGN.w, SETTINGS_DESIGN.h),
    flags = imgui.WindowFlags.NoResize + imgui.WindowFlags.NoCollapse + imgui.WindowFlags.NoTitleBar
        + imgui.WindowFlags.NoSavedSettings,
    borderSize = new.float(1),
    dragging = new.bool(true),
    titlebarHeight = new.int(30),
    overlay = new.bool(false),
    role = windowM.ROLE_WINDOW,
    allowCursor = new.bool(true),
    sizer = function(size)
        size.x = scaleM.i(SETTINGS_DESIGN.w)
        size.y = scaleM.i(SETTINGS_DESIGN.h)
        scaleM.clampToScreen(size, 0.92)
    end,
    draw = function()
        styleM.card(CARD)
        updateUiM.banner(release)
        local previousTab = mainTab
        mainTab = styleM.tabs(mainTabs, mainTab)
        if mainTab ~= previousTab then
            controlsUI.cancel()   -- the bind editor's capture lapses by itself
        end

        local body = styleM.tabBodySize()
        if mainTab == 1 then
            renderBindList(body.y)
            imgui.SameLine()
            renderBindDetail(body.y)
        else
            if imgui.BeginChild('##kbTabBody', body, false) then
                if mainTab == 2 then controlsUI.render() else renderInterface() end
            end
            imgui.EndChild()
        end

        imgui.Separator()
        if imgui.Button(icon('SAVE', 'Save')) then
            local _, failures = cfg:save()
            if failures == 0 then toast('Keybinds saved.') else toast('Save failed; see moonloader.log.', 'error', 7.0) end
        end
        imguiF.CustomTooltip('Changes also save themselves after two quiet seconds.')
        imgui.SameLine()
        if mainTab == 2 then
            -- the game-controls editor has its own Save / Revert; Restore here
            -- would reset the binds, not the controls being looked at
        elseif restoreConfirm then
            if imgui.Button('Replace all binds with the defaults') then
                restoreShippedKeybinds()
                menuSet:reset()
                conformKeybinds()
                selectBind(1)
                restoreConfirm = false
                markConfigDirty()
                toast('Binds restored to defaults.', 'warn', 6.0)
            end
            imgui.SameLine()
            if imgui.Button('Keep my binds') then restoreConfirm = false end
        elseif imgui.Button(icon('UNDO', 'Restore defaults')) then
            restoreConfirm = true
        end
        if mainTab ~= 2 then imgui.SameLine() end
        if imgui.Button(icon('TIMES', 'Close')) then closeEditor() end
    end,
})

updateUiM.attach(release, app)
app:start()

-- ---------------------------------------------------------------------------
-- Events
-- ---------------------------------------------------------------------------
-- Observe only: rp derives mute (and the rest) from the line; never return.
function sampev.onServerMessage(color, text)
    rpM.feed(color, text)
end

--[[
    Capture order: the game-controls rebind, then the bind-chord rebind, then
    ESC for the window. An armed capture owns ESC (it means "cancel"); the
    window only closes on ESC when nothing is listening for a key.
]]
function onWindowMessage(msg, wparam, lparam)
    if controlsUI.captureMessage(msg, wparam, lparam) then
        consumeWindowMessage(true, false)
        return
    end
    if menuSet:message(msg, wparam) then
        -- Persist the chord now rather than on the next frame: the window
        -- may not draw again (closed, alt-tabbed) before it is needed.
        local rb = editorBinds.active
        if rb and rb.source then syncRuntimeBind(rb.source, rb) end
        return
    end
    if windowM.escapeKey(msg, wparam, lparam) then return end
end

--- /crossbinds: the author's personal set.
local function importKeybinds()
    local tap, chord = {'KeyPressed'}, {'KeyDown', 'KeyPressed'}
    local onFoot, inCar, either = {onFoot = true}, {car = true}, {car = true, onFoot = true}
    local function say(text) return {line('server', text)} end
    local binds = {
        newBind("Hands up", {VK_NUMPAD1}, tap, onFoot, say('/s ARES! Drop your weapons and put your hands up ((/hu))')),
        newBind("Tazer", {VK_NUMPAD2}, tap, onFoot, say('/tazer')),
        newBind("Backup", {VK_NUMPAD3}, tap, either, say('{toggle(/backup|/nobackup)}')),
        newBind("Pullover", {VK_NUMPAD4}, tap, inCar, say('/m This is ARES - Pullover your vehicle to the right side of the road.')),
        newBind("Nos", {VK_NUMPAD5}, tap, inCar, say('/nos')),
        newBind("Badge", {VK_NUMPAD6}, tap, either, say('/badge')),
        newBind("Gate", {VK_HOME}, tap, either, say('/gate')),
        newBind("Vstorage", {VK_END}, tap, either, say('/vst')),
        newBind("PVLock", {VK_DELETE}, tap, either, say('/pvlock')),
        newBind("Reconnect", {VK_SHIFT, VK_0}, chord, nil, {line('reconnect')}),
        newBind("Reload Scripts", {VK_CONTROL, VK_R}, chord, nil, {line('reload')}),
    }
    binds[3].toggle = true
    return binds
end

local function onCommand(params)
    params = (params or ''):match('^%s*(.-)%s*$')
    local logArgs = params:match('^%s*[Ll][Oo][Gg]%f[%A]%s*(.-)%s*$')
    if logArgs then log.reply(logArgs, '/keybinds log') return end
    if release:command(params) then return end
    if params:lower() == 'version' then
        formattedAddChatMessage(('Version %s. %s'):format(scriptVersion, changeLog[scriptVersion] and changeLog[scriptVersion][1] or ''))
        return
    end
    menu[0] = not menu[0]
    if not menu[0] then closeEditor() end
end

-- ---------------------------------------------------------------------------
-- Main
-- ---------------------------------------------------------------------------
cfg:load()
-- a file in which every bind is empty gets the shipped chords back
menuSet:repair(cfg, 'interface')
interfaceM.resync(Interface.uiScale)
menu[0] = false

rpM.setup{script = scriptName, claims = false, log = log.scope('rp').line}

function main()
    if not isSampLoaded() then return end
    -- the SA-MP API is SAMPFUNCS' (and it needs CLEO for its opcodes)
    if not isSampfuncsLoaded() then log.error('SAMPFUNCS (with CLEO) is required - not starting') return end
    while not isSampAvailable() do wait(100) end

    cmdM.register(scriptName, onCommand)
    cmdM.register('crossbinds', function()
        Keybinds.Binds = importKeybinds()
        conformKeybinds()
        selectBind(1)
        pollerDirty = true
        markConfigDirty()
        toast(('Imported %d binds.'):format(#Keybinds.Binds))
    end)

    -- A file wiped by the schema check was backed up first; say where.
    for _, note in ipairs(cfg:notes()) do
        formattedAddChatMessage(note, clr_YELLOW)
        toast(note, 'warn', 8.0)
    end

    release:start()
    log.info('ready - /keybinds, /keybinds update, /keybinds log, /crossbinds')

    while true do
        wait(0)
        cfg:poll(getGameTimer())
        rpM.tick()   -- server detection, once a second until a profile is known
        if not menu[0] and controlsUI.isCapturing() then controlsUI.cancel() end

        if pollerDirty or not userSet then rebuildPoller() end
        for bind, rb in pairs(runtimeBinds) do rb.Toggle[0] = bind.enabled end
        userSet:poll(userActions, userBindsAllowed)
        menuSet:poll()
    end
end

function onScriptTerminate(script, quitGame)
    if script ~= thisScriptRef then return end
    terminating = true
    pcall(cmdM.release, quitGame)   -- our chat commands; none while the game quits
    pcall(controlsUI.cancel)
    pcall(cursorM.shutdown)
    pcall(function() cfg:flush() end)
end
