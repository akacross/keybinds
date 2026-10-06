--[[
    akacross.controls - the game's own control bindings, read from
    CControllerConfigManager or from gta_sa.set.

    WHY THIS EXISTS
    ---------------
    Every mod here that wants to know "which key is sprint" has, so far,
    hardcoded VK_LSHIFT. That is right until the player rebinds it, and it is
    wrong immediately for anyone on arrows-instead-of-WASD, on AZERTY, or on
    the second column. The game already knows the answer; nothing here was
    asking it.

    There are two places to ask, and they are not the same answer:

        getKey()      CControllerConfigManager, 0xB70198. Live. What the game
                      is using right now, including a rebind made 10 seconds
                      ago in the options menu.

        readSettings() gta_sa.set in the user files dir. The on-disk copy,
                      written by CMenuManager::SaveSettings. Stale until the
                      player leaves the options menu, and readable with no
                      game running at all.

    Prefer getKey(). readSettings() is for tools that run outside the process
    and for the case where the pointer is not mapped yet.

    LAYOUT (verified against gta_sa.exe 1.0 US, not just a header)
    -------------------------------------------------------------
    CControllerConfigManager::SaveSettings (0x52D200) computes the address of
    one binding as

        lea eax, [edx*8 + 0xB70D08]     ; edx = type + action*4

    so m_Actions is at 0xB70D08, an action is 0x20 bytes, a type inside it is
    8 bytes, and the loop bounds in that same function give the two counts:

        cmp eax, 0x3b   -> 59 actions   (eControllerAction)
        cmp edi, 0x4    ->  4 types     (eControllerType)

    One binding is CControllerConfig:

        uint32 m_uiActionInitiator   the key code
        uint32 m_uiSetOrder          eContSetOrder, 0 when unbound

    The file is the same data written type-major with the action id repeated
    in front of every record, which is how LoadSettings (0x530530) validates
    it:

        int32 version                       always >= 6
        for type in 0..3:
            for action in 0..58:
                int32 actionId              must equal action
                int32 key
                int32 order

    That is 4 + 4*59*12 = 2836 bytes, after which CMenuManager appends its own
    video and audio settings. So the byte offset of one key in the file is

        4 + (type*59 + action)*12 + 4

    which is what keyOffset() returns, and why nothing here takes a magic
    offset. Sprint on the second column is not 0x2FC, it is
    (GO_FORWARD, OPTIONAL_EXTRA_KEY).

    KEY CODES ARE NOT VIRTUAL-KEY CODES
    -----------------------------------
    A key code here is an RsKeyCodes, and it is a dword, so the common trick of
    reading a single byte silently truncates: rsNULL (1056, "unbound") reads
    back as 0x20, which is VK_SPACE. Every unbound action looks bound to space.

    Below 1000 the code is the CHARACTER the key produces, not its VK.
    GTATranslateKey (0x747820) ends in

        chr = MapVirtualKey(vk, MAPVK_VK_TO_CHAR)
        if (chr <= 0xFF) return (RsKeyCodes)chr;

    For letters and digits that is the same number as the VK, which is why the
    truncation bug hides for so long: 'W' is 87 either way. For punctuation it
    is not - '[' is stored as 91, and VK_OEM_4 is 219. At and above 1000 the
    code is a named RsKeyCodes constant (F-keys, numpad, modifiers, arrows).

    toVirtualKey() is the translation, and it is the function to call before
    handing anything here to isKeyDown or to akacross.keybinds.
]]

local ffi = require 'ffi'

local M = { _VERSION = '0.1.0' }

if not pcall(ffi.typeof, 'acp_ControllerConfig') then
    ffi.cdef[[
        typedef struct {
            uint32_t key;    // 0x00  RsKeyCodes, rsNULL when unbound
            uint32_t order;  // 0x04  eContSetOrder, NONE when unbound
        } acp_ControllerConfig;

        typedef struct {
            acp_ControllerConfig keys[4];  // one per eControllerType
        } acp_ControllerAction;
    ]]
end

assert(ffi.sizeof('acp_ControllerConfig') == 0x08, 'acp_ControllerConfig size mismatch')
assert(ffi.sizeof('acp_ControllerAction') == 0x20, 'acp_ControllerAction size mismatch')

-- CControllerConfigManager::m_Actions, 0xB70D08. Cast is free; only a read
-- touches the page, so this module still loads outside the game.
local actions = ffi.cast('acp_ControllerAction*', 0xB70D08)

M.ACTION_COUNT = 59
M.TYPE_COUNT   = 4
M.NONE         = 1056  -- rsNULL
M.FILE_VERSION = 6     -- SETTINGS_VERSION_NUM

-- eControllerType. Also the file's block order.
M.TYPE = {
    KEYBOARD           = 0,
    OPTIONAL_EXTRA_KEY = 1,
    MOUSE              = 2,
    JOY_STICK          = 3,
}

-- eContSetOrder. Non-zero means the slot is bound.
M.ORDER = { NONE = 0, FIRST = 1, SECOND = 2, THIRD = 3, FOURTH = 4 }

-- eControllerAction, all 59 of them, in file and memory order.
M.ACTION = {
    PED_FIRE_WEAPON = 0,
    PED_FIRE_WEAPON_ALT = 1,
    PED_CYCLE_WEAPON_RIGHT = 2,
    PED_CYCLE_WEAPON_LEFT = 3,
    GO_FORWARD = 4,
    GO_BACK = 5,
    GO_LEFT = 6,
    GO_RIGHT = 7,
    PED_SNIPER_ZOOM_IN = 8,
    PED_SNIPER_ZOOM_OUT = 9,
    VEHICLE_ENTER_EXIT = 10,
    CAMERA_CHANGE_VIEW_ALL_SITUATIONS = 11,
    PED_JUMPING = 12,
    PED_SPRINT = 13,
    PED_LOOKBEHIND = 14,
    PED_DUCK = 15,
    PED_ANSWER_PHONE = 16,
    PED_WALK = 17,
    VEHICLE_FIRE_WEAPON = 18,
    VEHICLE_FIRE_WEAPON_ALT = 19,
    VEHICLE_STEERLEFT = 20,
    VEHICLE_STEERRIGHT = 21,
    VEHICLE_STEERUP = 22,
    VEHICLE_STEERDOWN = 23,
    VEHICLE_ACCELERATE = 24,
    VEHICLE_BRAKE = 25,
    VEHICLE_RADIO_STATION_UP = 26,
    VEHICLE_RADIO_STATION_DOWN = 27,
    VEHICLE_RADIO_TRACK_SKIP = 28,
    VEHICLE_HORN = 29,
    TOGGLE_SUBMISSIONS = 30,
    VEHICLE_HANDBRAKE = 31,
    PED_1RST_PERSON_LOOK_LEFT = 32,
    PED_1RST_PERSON_LOOK_RIGHT = 33,
    VEHICLE_LOOKLEFT = 34,
    VEHICLE_LOOKRIGHT = 35,
    VEHICLE_LOOKBEHIND = 36,
    VEHICLE_MOUSELOOK = 37,
    VEHICLE_TURRETLEFT = 38,
    VEHICLE_TURRETRIGHT = 39,
    VEHICLE_TURRETUP = 40,
    VEHICLE_TURRETDOWN = 41,
    PED_CYCLE_TARGET_LEFT = 42,
    PED_CYCLE_TARGET_RIGHT = 43,
    PED_CENTER_CAMERA_BEHIND_PLAYER = 44,
    PED_LOCK_TARGET = 45,
    NETWORK_TALK = 46,
    CONVERSATION_YES = 47,
    CONVERSATION_NO = 48,
    GROUP_CONTROL_FWD = 49,
    GROUP_CONTROL_BWD = 50,
    PED_1RST_PERSON_LOOK_UP = 51,
    PED_1RST_PERSON_LOOK_DOWN = 52,
    NUM_OF_1ST_PERSON_ACTIONS = 53,
    TOGGLE_DPAD = 54,
    SWITCH_DEBUG_CAM_ON = 55,
    TAKE_SCREEN_SHOT = 56,
    SHOW_MOUSE_POINTER_TOGGLE = 57,
    SWITCH_CAM_DEBUG_MENU = 58,
}

M.ACTION_NAME = {}
for name, id in pairs(M.ACTION) do M.ACTION_NAME[id] = name end

--[[
    WHICH BINDINGS ACTUALLY CONFLICT

    "Two actions hold the same key" is not a conflict in this game, it is how
    it ships. W is GO_FORWARD and VEHICLE_ACCELERATE; LSHIFT is PED_SPRINT and
    nothing else only because nothing else needs it. Over half of a vanilla
    keyboard config shares keys, because you cannot be on foot and in a car at
    the same time.

    The game's own definition is narrower and lives in
    DeleteMatchingActionInitiators (0x531C90): when a key is bound to an
    action, the game clears that key from a SET of other actions, and which
    set depends on GetActionType (0x52F2F0). Two actions genuinely conflict
    only if one of them is in the other's clear set - because then the game
    itself would not have let them coexist.

    So the model is three tables, all transcribed from that file:

      ACTION_TYPE      eActionType, the classification GetActionType returns
      CLEAR_GROUPS     the six DeleteMatching*Controls lists
      TYPE_CLEARS      which of those six each action type runs

    Note FIRST_PERSON appears in TYPE_CLEARS and never in TYPE_OF_ACTION:
    GetActionType cannot return it, so that branch of the switch is dead in
    the shipped game. It is kept because the dispatch table is a transcription,
    not a summary, and quietly dropping a row makes the two files diverge.

    Anything GetActionType does not classify is NONE, and NONE hits
    `default: return` - no clearing at all, so a NONE action can never be in
    anyone's clear set and can never be reported as conflicting.
]]

M.ACTION_TYPE = {
    FIRST_PERSON        = 0,
    THIRD_PERSON        = 1,
    IN_CAR              = 2,
    IN_CAR_THIRD_PERSON = 3,
    COMMON_CONTROLS     = 4,
    FIRST_THIRD_PERSON  = 5,
    NONE                = 6,
}
local ACTION_TYPE = M.ACTION_TYPE
local A = M.ACTION

local CLEAR_GROUPS = {
    COMMON = {
        A.CAMERA_CHANGE_VIEW_ALL_SITUATIONS, A.NETWORK_TALK,
        A.SWITCH_DEBUG_CAM_ON, A.TOGGLE_DPAD, A.TAKE_SCREEN_SHOT,
        A.SHOW_MOUSE_POINTER_TOGGLE
    },
    FIRST_PERSON_ONLY = {
        A.PED_SNIPER_ZOOM_IN, A.PED_SNIPER_ZOOM_OUT
    },
    FIRST_AND_THIRD = {
        A.PED_FIRE_WEAPON_ALT, A.PED_FIRE_WEAPON, A.PED_LOCK_TARGET,
        A.GO_FORWARD, A.GO_BACK, A.PED_1RST_PERSON_LOOK_LEFT,
        A.PED_1RST_PERSON_LOOK_RIGHT, A.PED_1RST_PERSON_LOOK_DOWN,
        A.PED_1RST_PERSON_LOOK_UP
    },
    THIRD_PERSON_ONLY = {
        A.GO_LEFT, A.GO_RIGHT, A.GROUP_CONTROL_FWD, A.GROUP_CONTROL_BWD,
        A.CONVERSATION_NO, A.CONVERSATION_YES, A.PED_CYCLE_WEAPON_LEFT,
        A.PED_CYCLE_WEAPON_RIGHT, A.PED_JUMPING, A.PED_SPRINT,
        A.PED_LOOKBEHIND, A.PED_DUCK, A.PED_ANSWER_PHONE, A.PED_WALK,
        A.PED_CENTER_CAMERA_BEHIND_PLAYER
    },
    VEHICLE = {
        A.VEHICLE_FIRE_WEAPON_ALT, A.VEHICLE_FIRE_WEAPON,
        A.VEHICLE_STEERLEFT, A.VEHICLE_STEERRIGHT, A.VEHICLE_STEERUP,
        A.VEHICLE_STEERDOWN, A.VEHICLE_ACCELERATE, A.VEHICLE_BRAKE,
        A.VEHICLE_RADIO_STATION_UP, A.VEHICLE_RADIO_STATION_DOWN,
        A.VEHICLE_RADIO_TRACK_SKIP, A.VEHICLE_HORN, A.TOGGLE_SUBMISSIONS,
        A.VEHICLE_HANDBRAKE, A.VEHICLE_LOOKLEFT, A.VEHICLE_LOOKRIGHT,
        A.VEHICLE_LOOKBEHIND, A.VEHICLE_MOUSELOOK, A.VEHICLE_TURRETLEFT,
        A.VEHICLE_TURRETRIGHT, A.VEHICLE_TURRETUP, A.VEHICLE_TURRETDOWN
    },
    VEHICLE_THIRD = {
        A.VEHICLE_ENTER_EXIT
    },
}

local TYPE_CLEARS = {
    [ACTION_TYPE.FIRST_PERSON] = {'COMMON', 'FIRST_PERSON_ONLY', 'FIRST_AND_THIRD'},
    [ACTION_TYPE.THIRD_PERSON] = {'COMMON', 'FIRST_AND_THIRD', 'THIRD_PERSON_ONLY', 'VEHICLE_THIRD'},
    [ACTION_TYPE.IN_CAR] = {'COMMON', 'VEHICLE', 'VEHICLE_THIRD'},
    [ACTION_TYPE.IN_CAR_THIRD_PERSON] = {'COMMON', 'FIRST_AND_THIRD', 'THIRD_PERSON_ONLY', 'VEHICLE'},
    [ACTION_TYPE.COMMON_CONTROLS] = {'COMMON', 'FIRST_PERSON_ONLY', 'FIRST_AND_THIRD', 'THIRD_PERSON_ONLY', 'VEHICLE', 'VEHICLE_THIRD'},
    [ACTION_TYPE.FIRST_THIRD_PERSON] = {'COMMON', 'FIRST_PERSON_ONLY', 'FIRST_AND_THIRD', 'THIRD_PERSON_ONLY', 'VEHICLE_THIRD'},
}

local TYPE_OF_ACTION = {
    -- COMMON_CONTROLS
    [A.CAMERA_CHANGE_VIEW_ALL_SITUATIONS] = ACTION_TYPE.COMMON_CONTROLS,
    [A.NETWORK_TALK] = ACTION_TYPE.COMMON_CONTROLS,
    [A.SHOW_MOUSE_POINTER_TOGGLE] = ACTION_TYPE.COMMON_CONTROLS,
    [A.SWITCH_DEBUG_CAM_ON] = ACTION_TYPE.COMMON_CONTROLS,
    [A.TAKE_SCREEN_SHOT] = ACTION_TYPE.COMMON_CONTROLS,
    [A.TOGGLE_DPAD] = ACTION_TYPE.COMMON_CONTROLS,
    -- FIRST_THIRD_PERSON
    [A.GO_BACK] = ACTION_TYPE.FIRST_THIRD_PERSON,
    [A.GO_FORWARD] = ACTION_TYPE.FIRST_THIRD_PERSON,
    [A.GO_LEFT] = ACTION_TYPE.FIRST_THIRD_PERSON,
    [A.GO_RIGHT] = ACTION_TYPE.FIRST_THIRD_PERSON,
    [A.PED_1RST_PERSON_LOOK_DOWN] = ACTION_TYPE.FIRST_THIRD_PERSON,
    [A.PED_1RST_PERSON_LOOK_LEFT] = ACTION_TYPE.FIRST_THIRD_PERSON,
    [A.PED_1RST_PERSON_LOOK_RIGHT] = ACTION_TYPE.FIRST_THIRD_PERSON,
    [A.PED_1RST_PERSON_LOOK_UP] = ACTION_TYPE.FIRST_THIRD_PERSON,
    [A.PED_FIRE_WEAPON] = ACTION_TYPE.FIRST_THIRD_PERSON,
    [A.PED_FIRE_WEAPON_ALT] = ACTION_TYPE.FIRST_THIRD_PERSON,
    [A.PED_LOCK_TARGET] = ACTION_TYPE.FIRST_THIRD_PERSON,
    [A.PED_SNIPER_ZOOM_IN] = ACTION_TYPE.FIRST_THIRD_PERSON,
    [A.PED_SNIPER_ZOOM_OUT] = ACTION_TYPE.FIRST_THIRD_PERSON,
    -- IN_CAR
    [A.TOGGLE_SUBMISSIONS] = ACTION_TYPE.IN_CAR,
    [A.VEHICLE_ACCELERATE] = ACTION_TYPE.IN_CAR,
    [A.VEHICLE_BRAKE] = ACTION_TYPE.IN_CAR,
    [A.VEHICLE_FIRE_WEAPON] = ACTION_TYPE.IN_CAR,
    [A.VEHICLE_FIRE_WEAPON_ALT] = ACTION_TYPE.IN_CAR,
    [A.VEHICLE_HANDBRAKE] = ACTION_TYPE.IN_CAR,
    [A.VEHICLE_HORN] = ACTION_TYPE.IN_CAR,
    [A.VEHICLE_LOOKBEHIND] = ACTION_TYPE.IN_CAR,
    [A.VEHICLE_LOOKLEFT] = ACTION_TYPE.IN_CAR,
    [A.VEHICLE_LOOKRIGHT] = ACTION_TYPE.IN_CAR,
    [A.VEHICLE_MOUSELOOK] = ACTION_TYPE.IN_CAR,
    [A.VEHICLE_RADIO_STATION_DOWN] = ACTION_TYPE.IN_CAR,
    [A.VEHICLE_RADIO_STATION_UP] = ACTION_TYPE.IN_CAR,
    [A.VEHICLE_RADIO_TRACK_SKIP] = ACTION_TYPE.IN_CAR,
    [A.VEHICLE_STEERDOWN] = ACTION_TYPE.IN_CAR,
    [A.VEHICLE_STEERLEFT] = ACTION_TYPE.IN_CAR,
    [A.VEHICLE_STEERRIGHT] = ACTION_TYPE.IN_CAR,
    [A.VEHICLE_STEERUP] = ACTION_TYPE.IN_CAR,
    [A.VEHICLE_TURRETDOWN] = ACTION_TYPE.IN_CAR,
    [A.VEHICLE_TURRETLEFT] = ACTION_TYPE.IN_CAR,
    [A.VEHICLE_TURRETRIGHT] = ACTION_TYPE.IN_CAR,
    [A.VEHICLE_TURRETUP] = ACTION_TYPE.IN_CAR,
    -- IN_CAR_THIRD_PERSON
    [A.VEHICLE_ENTER_EXIT] = ACTION_TYPE.IN_CAR_THIRD_PERSON,
    -- THIRD_PERSON
    [A.CONVERSATION_NO] = ACTION_TYPE.THIRD_PERSON,
    [A.CONVERSATION_YES] = ACTION_TYPE.THIRD_PERSON,
    [A.GROUP_CONTROL_BWD] = ACTION_TYPE.THIRD_PERSON,
    [A.GROUP_CONTROL_FWD] = ACTION_TYPE.THIRD_PERSON,
    [A.PED_ANSWER_PHONE] = ACTION_TYPE.THIRD_PERSON,
    [A.PED_CENTER_CAMERA_BEHIND_PLAYER] = ACTION_TYPE.THIRD_PERSON,
    [A.PED_CYCLE_TARGET_LEFT] = ACTION_TYPE.THIRD_PERSON,
    [A.PED_CYCLE_TARGET_RIGHT] = ACTION_TYPE.THIRD_PERSON,
    [A.PED_CYCLE_WEAPON_LEFT] = ACTION_TYPE.THIRD_PERSON,
    [A.PED_CYCLE_WEAPON_RIGHT] = ACTION_TYPE.THIRD_PERSON,
    [A.PED_DUCK] = ACTION_TYPE.THIRD_PERSON,
    [A.PED_JUMPING] = ACTION_TYPE.THIRD_PERSON,
    [A.PED_LOOKBEHIND] = ACTION_TYPE.THIRD_PERSON,
    [A.PED_SPRINT] = ACTION_TYPE.THIRD_PERSON,
    [A.PED_WALK] = ACTION_TYPE.THIRD_PERSON,
}

-- action -> {otherAction = true}, built once by unioning the groups its type
-- runs. Membership, not a list: the only question ever asked of it is "is B in
-- A's clear set", and that is a lookup rather than a scan of up to 40 entries
-- per cell per rebuild.
local CLEAR_SCOPE = {}
for action = 0, M.ACTION_COUNT - 1 do
    local scope = {}
    local groups = TYPE_CLEARS[TYPE_OF_ACTION[action] or ACTION_TYPE.NONE]
    if groups then
        for _, name in ipairs(groups) do
            for _, other in ipairs(CLEAR_GROUPS[name]) do scope[other] = true end
        end
    end
    scope[action] = nil   -- an action never conflicts with itself
    CLEAR_SCOPE[action] = scope
end

--- eActionType for an action. NONE for the two the game leaves unclassified.
---@param action number
---@return number
function M.actionType(action)
    return TYPE_OF_ACTION[action] or ACTION_TYPE.NONE
end

--- The set of actions the game would clear a key from when binding it to
--- `action`. Keys are action ids, values are true.
---@param action number
---@return table
function M.clearScope(action)
    return CLEAR_SCOPE[action] or {}
end

--- Would the game have refused to let these two hold the same key?
---
--- Asymmetric underneath and deliberately symmetric here: clearing runs one
--- way, from the action being bound outwards, so A can be in B's scope while B
--- is not in A's. Either direction means one of the two rebinds would have
--- taken the key off the other, which is what makes the pair anomalous
--- whichever one the user is looking at.
---@param a number
---@param b number
---@return boolean
function M.conflicts(a, b)
    if a == b then return false end
    return (CLEAR_SCOPE[a] and CLEAR_SCOPE[a][b]) == true
        or (CLEAR_SCOPE[b] and CLEAR_SCOPE[b][a]) == true
end


-- RsKeyCodes, the named half. Everything below 1000 is a character code.
M.KEY = {
    ESC = 1000,
    F1 = 1001, F2 = 1002, F3 = 1003, F4 = 1004, F5 = 1005, F6 = 1006,
    F7 = 1007, F8 = 1008, F9 = 1009, F10 = 1010, F11 = 1011, F12 = 1012,
    INS = 1013, DEL = 1014, HOME = 1015, END = 1016, PGUP = 1017, PGDN = 1018,
    UP = 1019, DOWN = 1020, LEFT = 1021, RIGHT = 1022,
    DIVIDE = 1023, TIMES = 1024, PLUS = 1025, MINUS = 1026,
    PADDEL = 1027, PADEND = 1028, PADDOWN = 1029, PADPGDN = 1030,
    PADLEFT = 1031, PAD5 = 1032, NUMLOCK = 1033, PADRIGHT = 1034,
    PADHOME = 1035, PADUP = 1036, PADPGUP = 1037, PADINS = 1038,
    PADENTER = 1039,
    SCROLL = 1040, PAUSE = 1041, BACKSP = 1042, TAB = 1043, CAPSLK = 1044,
    ENTER = 1045,
    LSHIFT = 1046, RSHIFT = 1047, SHIFT = 1048,
    LCTRL = 1049, RCTRL = 1050, LALT = 1051, RALT = 1052,
    LWIN = 1053, RWIN = 1054, APPS = 1055,
    NULL = 1056,
}

-- rsMOUSE_*, which live in the same dword but only in a MOUSE slot, so 2 is
-- the middle button here and VK_RBUTTON elsewhere. Type-sensitive on purpose.
M.MOUSE = {
    LEFT = 1, MIDDLE = 2, RIGHT = 3,
    WHEEL_UP = 4, WHEEL_DOWN = 5, X1 = 6, X2 = 7,
}

--[[
    MOUSE BUTTONS ARE NOT A FIXED THIRD SLOT

    All seven codes above are bindable; there is no eighth. What they are not
    is rank three. m_uiSetOrder is assigned as "one past however many columns
    are already bound", so the same mouse binding sits at rank 2 on an action
    with one keyboard key and rank 3 on an action with two, and moves as those
    columns fill and empty. The pause menu draws by rank, this module stores by
    column, and the rank is left to the game.

    IMGUI_MOUSE maps ImGui's io.MouseDown indices onto the codes. The two
    orders differ - ImGui counts left, right, middle; the game counts left,
    middle, right - so it is a table and not an offset.
]]
M.IMGUI_MOUSE = {
    [0] = 1,  -- left
    [1] = 3,  -- right
    [2] = 2,  -- middle
    [3] = 6,  -- X1
    [4] = 7,  -- X2
}

--- The rsMOUSE_* code for an ImGui mouse button index, or nil.
---@param index number io.MouseDown index, 0..4
---@return number|nil
function M.mouseCodeFromImGui(index)
    return M.IMGUI_MOUSE[index]
end

--- The rsMOUSE_* code for a wheel movement, or nil when it did not move.
---@param delta number io.MouseWheel
---@return number|nil
function M.mouseCodeFromWheel(delta)
    delta = tonumber(delta) or 0
    if delta > 0 then return M.MOUSE.WHEEL_UP end
    if delta < 0 then return M.MOUSE.WHEEL_DOWN end
    return nil
end

local RS_TO_VK = {
    [1000] = 0x1B,                                                    -- ESC
    [1001] = 0x70, [1002] = 0x71, [1003] = 0x72, [1004] = 0x73,       -- F1-F4
    [1005] = 0x74, [1006] = 0x75, [1007] = 0x76, [1008] = 0x77,       -- F5-F8
    [1009] = 0x78, [1010] = 0x79, [1011] = 0x7A, [1012] = 0x7B,       -- F9-F12
    [1013] = 0x2D, [1014] = 0x2E, [1015] = 0x24, [1016] = 0x23,       -- INS DEL HOME END
    [1017] = 0x21, [1018] = 0x22,                                     -- PGUP PGDN
    [1019] = 0x26, [1020] = 0x28, [1021] = 0x25, [1022] = 0x27,       -- arrows
    [1023] = 0x6F, [1024] = 0x6A, [1025] = 0x6B, [1026] = 0x6D,       -- / * + -
    [1027] = 0x6E, [1028] = 0x61, [1029] = 0x62, [1030] = 0x63,       -- . 1 2 3
    [1031] = 0x64, [1032] = 0x65, [1033] = 0x90, [1034] = 0x66,       -- 4 5 numlock 6
    [1035] = 0x67, [1036] = 0x68, [1037] = 0x69, [1038] = 0x60,       -- 7 8 9 0
    [1039] = 0x0D,                                                    -- pad enter
    [1040] = 0x91, [1041] = 0x13, [1042] = 0x08, [1043] = 0x09,       -- scroll pause bksp tab
    [1044] = 0x14, [1045] = 0x0D,                                     -- caps enter
    [1046] = 0xA0, [1047] = 0xA1, [1048] = 0x10,                      -- shifts
    [1049] = 0xA2, [1050] = 0xA3, [1051] = 0xA4, [1052] = 0xA5,       -- ctrl alt
    [1053] = 0x5B, [1054] = 0x5C, [1055] = 0x5D,                      -- win apps
}

local MOUSE_TO_VK = {
    [1] = 0x01, [2] = 0x04, [3] = 0x02,   -- L M R
    [6] = 0x05, [7] = 0x06,               -- X1 X2
    -- 4 and 5 are wheel ticks; there is no virtual key for them.
}

-- The inverse of MapVirtualKey(vk, MAPVK_VK_TO_CHAR) for the US OEM keys.
-- Only a fallback: VkKeyScanA below is the layout-correct answer, and this
-- table is what runs when user32 is not reachable (a headless host).
local CHAR_TO_VK_US = {
    [59] = 0xBA, [61] = 0xBB, [44] = 0xBC, [45] = 0xBD, [46] = 0xBE,  -- ; = , - .
    [47] = 0xBF, [96] = 0xC0, [91] = 0xDB, [92] = 0xDC, [93] = 0xDD,  -- / ` [ \ ]
    [39] = 0xDE,                                                      -- '
}

local RS_NAME = {}
for name, code in pairs(M.KEY) do RS_NAME[code] = name end
local MOUSE_NAME = {
    [1] = 'MOUSE1', [2] = 'MOUSE3', [3] = 'MOUSE2',
    [4] = 'WHEELUP', [5] = 'WHEELDOWN', [6] = 'MOUSE4', [7] = 'MOUSE5',
}

-- Resolved once. VkKeyScanA is the exact inverse of the MapVirtualKey call
-- GTATranslateKey made on the way in, so it gets AZERTY and QWERTZ right where
-- the US table cannot.
local vkKeyScan
do
    -- Every step is optional: no user32 off Windows, and the cdef throws if
    -- another module in this Lua state already declared it.
    pcall(ffi.cdef, 'short __stdcall VkKeyScanA(char ch);')
    local loaded, user32 = pcall(ffi.load, 'user32')
    if loaded then
        local got, fn = pcall(function() return user32.VkKeyScanA end)
        if got and fn then
            vkKeyScan = function(ch)
                local ok, r = pcall(fn, ch)
                return ok and tonumber(r) or nil
            end
        end
    end
end

local function clampAction(action)
    action = tonumber(action)
    if not action or action < 0 or action >= M.ACTION_COUNT then return nil end
    return action
end

local function clampType(ctype)
    ctype = tonumber(ctype) or M.TYPE.KEYBOARD
    if ctype < 0 or ctype >= M.TYPE_COUNT then return nil end
    return ctype
end

--- True when a code means "nothing bound". There are two blank values, not
--- one: ClearSettingsAssociatedWithAction (0x52FD70) writes rsNULL to the two
--- keyboard columns and 0 to the mouse and joystick columns, so testing
--- against either alone misreads half the table. Reading one byte of rsNULL
--- yields 0x20, which is why a byte-wise reader cannot make this check at all.
---@param code number|nil
---@return boolean
function M.isUnbound(code)
    return code == nil or code == M.NONE or code == 0
end

--- Byte offset of one key inside gta_sa.set. Derived from the record layout
--- CControllerConfigManager::SaveSettings writes, so the WASD offsets that get
--- passed around as magic numbers (0x2FC, 0x308, 0x314, 0x320) come out of
--- this for GO_FORWARD..GO_RIGHT on OPTIONAL_EXTRA_KEY.
---@param action number eControllerAction
---@param ctype number|nil eControllerType (default KEYBOARD)
---@return number|nil offset, number|nil orderOffset
function M.keyOffset(action, ctype)
    action, ctype = clampAction(action), clampType(ctype)
    if not action or not ctype then return nil end
    local record = 4 + (ctype * M.ACTION_COUNT + action) * 12
    return record + 4, record + 8
end

--- CControllerConfigManager::m_Actions[action].Keys[type], live.
--- Two int32 loads, no call into the game and no file.
---@param action number eControllerAction
---@param ctype number|nil eControllerType (default KEYBOARD)
---@return number|nil key RsKeyCodes, nil if the arguments are out of range
---@return number|nil order eContSetOrder
function M.getKey(action, ctype)
    action, ctype = clampAction(action), clampType(ctype)
    if not action or not ctype then return nil end
    local slot = actions[action].keys[ctype]
    return slot.key, slot.order
end

--- All four slots of one action, indexed by eControllerType.
---@param action number eControllerAction
---@return table|nil {[0]=keyboard, [1]=extra, [2]=mouse, [3]=joystick}
function M.getKeys(action)
    if not clampAction(action) then return nil end
    local out = {}
    for ctype = 0, M.TYPE_COUNT - 1 do
        local key, order = M.getKey(action, ctype)
        out[ctype] = {key = key, order = order}
    end
    return out
end

--- The first bound key for an action, preferring the keyboard column, then the
--- extra column, then the mouse. What a caller who just wants "the sprint key"
--- should ask for.
---@param action number eControllerAction
---@param types table|nil search order (default keyboard, extra, mouse)
---@return number|nil key, number|nil ctype
function M.getBoundKey(action, types)
    types = types or {M.TYPE.KEYBOARD, M.TYPE.OPTIONAL_EXTRA_KEY, M.TYPE.MOUSE}
    for _, ctype in ipairs(types) do
        local key = M.getKey(action, ctype)
        if not M.isUnbound(key) then return key, ctype end
    end
    return nil
end

--- RsKeyCodes -> virtual-key code, the form isKeyDown and akacross.keybinds
--- take. nil when the slot is unbound or when the code has no virtual key at
--- all (the two mouse wheel directions).
---@param code number|nil RsKeyCodes, or rsMOUSE_* in a MOUSE slot
---@param ctype number|nil eControllerType; MOUSE changes the meaning of 1..7
---@return number|nil vk
function M.toVirtualKey(code, ctype)
    if M.isUnbound(code) then return nil end
    if ctype == M.TYPE.MOUSE then return MOUSE_TO_VK[code] end
    if ctype == M.TYPE.JOY_STICK then return nil end
    local vk = RS_TO_VK[code]
    if vk then return vk end
    if code >= 1000 then return nil end
    -- Letters, digits and space are already their own virtual key.
    if (code >= 65 and code <= 90) or (code >= 48 and code <= 57) or code == 32 then
        return code
    end
    if vkKeyScan then
        -- Low byte is the virtual key; the high byte is the shift state, and
        -- -1 means the character is not on this layout at all.
        local scan = vkKeyScan(code)
        if scan and scan >= 0 then return scan % 256 end
    end
    return CHAR_TO_VK_US[code]
end

--- A display label, the same distinction the options menu draws.
---@param code number|nil
---@param ctype number|nil
---@return string
function M.keyName(code, ctype)
    if M.isUnbound(code) then return 'NONE' end
    if ctype == M.TYPE.MOUSE then return MOUSE_NAME[code] or ('MOUSE?' .. code) end
    if ctype == M.TYPE.JOY_STICK then return 'JOY' .. code end
    local name = RS_NAME[code]
    if name then return name end
    if code == 32 then return 'SPACE' end
    if code > 32 and code < 127 then return string.char(code) end
    return '#' .. code
end

--- Full path to gta_sa.set. getFolderPath is MoonLoader's; outside it, pass a
--- path to readSettings instead.
---@return string|nil
function M.settingsPath()
    local getFolder = rawget(_G, 'getFolderPath')
    if not getFolder then return nil end
    -- CSIDL_PERSONAL. CFileMgr's user directory hangs off it.
    local docs = getFolder(0x0005)
    if not docs then return nil end
    return docs .. '\\GTA San Andreas User Files\\gta_sa.set'
end

local Snapshot = {}
Snapshot.__index = Snapshot

--- One binding out of the parsed file.
---@param action number
---@param ctype number|nil
---@return number|nil key, number|nil order
function Snapshot:key(action, ctype)
    action, ctype = clampAction(action), clampType(ctype)
    if not action or not ctype then return nil end
    local slot = self.bindings[ctype][action]
    return slot.key, slot.order
end

--- All four slots of one action.
---@param action number
---@return table|nil
function Snapshot:keys(action)
    if not clampAction(action) then return nil end
    local out = {}
    for ctype = 0, M.TYPE_COUNT - 1 do
        out[ctype] = self.bindings[ctype][action]
    end
    return out
end

--- Same preference order as M.getBoundKey, against the file.
---@param action number
---@param types table|nil
---@return number|nil key, number|nil ctype
function Snapshot:boundKey(action, types)
    types = types or {M.TYPE.KEYBOARD, M.TYPE.OPTIONAL_EXTRA_KEY, M.TYPE.MOUSE}
    for _, ctype in ipairs(types) do
        local key = self:key(action, ctype)
        if not M.isUnbound(key) then return key, ctype end
    end
    return nil
end

local byte = string.byte
local function dword(s, off)
    -- off is 0-based, the way every offset in this file is.
    local a, b, c, d = byte(s, off + 1, off + 4)
    if not d then return nil end
    return a + b * 0x100 + c * 0x10000 + d * 0x1000000
end

--- Parse gta_sa.set. One open and one read for the whole file, against the
--- four-opens-per-lookup the offset form costs, and the action ids are
--- validated exactly as CControllerConfigManager::LoadSettings validates them
--- (a file that fails this is one the game itself would discard).
---@param path string|nil defaults to settingsPath()
---@return table|nil snapshot
---@return string|nil err
function M.readSettings(path)
    path = path or M.settingsPath()
    if not path then return nil, 'no settings path' end

    local file, ferr = io.open(path, 'rb')
    if not file then return nil, ferr or ('cannot open ' .. path) end
    local data = file:read('*a')
    file:close()
    if not data then return nil, 'empty file' end

    local need = 4 + M.TYPE_COUNT * M.ACTION_COUNT * 12
    if #data < need then
        return nil, ('truncated: %d bytes, need %d'):format(#data, need)
    end

    local version = dword(data, 0)
    if version < M.FILE_VERSION then
        return nil, ('settings version %d, need >= %d'):format(version, M.FILE_VERSION)
    end

    local bindings = {}
    local off = 4
    for ctype = 0, M.TYPE_COUNT - 1 do
        local block = {}
        for action = 0, M.ACTION_COUNT - 1 do
            local id = dword(data, off)
            if id ~= action then
                return nil, ('bad record at 0x%X: action id %d, expected %d')
                    :format(off, id, action)
            end
            block[action] = {key = dword(data, off + 4), order = dword(data, off + 8)}
            off = off + 12
        end
        bindings[ctype] = block
    end

    return setmetatable({
        path = path, version = version, size = #data, bindings = bindings,
    }, Snapshot)
end

--- One key out of gta_sa.set by raw byte offset, for callers that already have
--- an offset in hand. Reads the whole dword: the one-byte form turns rsNULL
--- into VK_SPACE and every numpad or F-key binding into garbage.
---
--- Prefer readSettings() when reading more than one - this opens the file per
--- call, which is the cost the offset form was paying all along.
---@param path string
---@param offset number byte offset of the key dword
---@return number|nil key
---@return string|nil err
function M.readKeyAt(path, offset)
    local file, ferr = io.open(path, 'rb')
    if not file then return nil, ferr or ('cannot open ' .. path) end
    local ok = file:seek('set', offset)
    local raw = ok and file:read(4)
    file:close()
    if not raw or #raw < 4 then return nil, 'offset past end of file' end
    return dword(raw, 0)
end

--- readKeyAt for a list of offsets, one open for all of them.
---@param path string
---@param offsets table
---@return table|nil keys parallel to offsets
---@return string|nil err
function M.readKeysAt(path, offsets)
    local file, ferr = io.open(path, 'rb')
    if not file then return nil, ferr or ('cannot open ' .. path) end
    local out = {}
    for i = 1, #offsets do
        local ok = file:seek('set', offsets[i])
        local raw = ok and file:read(4)
        if not raw or #raw < 4 then
            file:close()
            return nil, ('offset 0x%X past end of file'):format(offsets[i])
        end
        out[i] = dword(raw, 0)
    end
    file:close()
    return out
end

--[[
    WRITING A BINDING
    -----------------
    A store into m_Actions is live on the next frame: AffectPadFromKeyBoard
    (0x531140) walks the array and re-reads m_uiActionInitiator every tick, so
    nothing has to be reinitialised and the options menu never has to be
    opened. What a raw store does NOT do is the bookkeeping either side of it,
    and both halves matter:

      * m_uiSetOrder has to be recomputed. It is the count of bound columns for
        that action, and the menu's own display and GetNumOfSettingsForAction
        read it. SetControllerKeyAssociatedWithAction (0x530490) calls
        ResetSettingOrder and recounts - comparing against rsNULL for the two
        keyboard columns and against 0 for mouse and joystick, which is the
        same two-blank-values split isUnbound has to know about.

      * the key has to be taken off whatever else held it, or it drives two
        actions at once. DeleteMatchingActionInitiators (0x531C90) does that,
        scoped by GetActionType so rebinding an on-foot key does not disturb a
        vehicle one that shares it legitimately.

    CMenuManager::UserInput calls them in a fixed order for a keyboard rebind,
    and setKey() reproduces it exactly:

        DeleteMatchingActionInitiators(action, key, KEYBOARD)
        DeleteMatchingActionInitiators(action, key, OPTIONAL_EXTRA_KEY)
        SetControllerKeyAssociatedWithAction(action, key, type)

    Both delete passes run whichever column is being written: the two keyboard
    columns share one key space, so binding X to the extra column has to clear
    X from the first column too.

    NOT CALLED: InitDefaultControlConfiguration (0x530640). It is the game's
    own "restore defaults" and it works, but in this exe its prologue has been
    stolen-bytes patched - it jumps to a HOODLUM thunk at 0x409abf which jumps
    back to 0x53064A. Reaching into DRM scaffolding to reset a keybind is a bad
    trade, so snapshot() and restore() do it in Lua instead, over the two
    keyboard columns this module writes.

    PERSISTENCE
    -----------
    All of the above is RAM only. The game rewrites gta_sa.set from RAM
    whenever the player leaves the options menu, so a change survives until
    then and is lost on a crash. writeSettings() patches the binding records in
    place, leaving the video and audio tail CMenuManager owns untouched, which
    is why it refuses to create a file it cannot first read.
]]

local WRITE_OK = pcall(ffi.cdef, [[
    void __thiscall acp_SetControllerKey(void* self, int action, uint32_t key, int ctype);
    void __thiscall acp_DeleteMatching(void* self, int action, uint32_t key, int ctype);
    void __thiscall acp_ClearSettings(void* self, int action, int ctype);
    int  __cdecl    acp_GTATranslateKey(uint32_t* out, long lparam, unsigned int vk);
]])

-- ControlsManager, 0xB70198. m_Actions is this + 0xB70, which is the
-- displacement SaveSettings and SetControllerKeyAssociatedWithAction both use.
local cfgMgr        = ffi.cast('void*', 0xB70198)
local setKeyFn      = ffi.cast('void (__thiscall *)(void*, int, uint32_t, int)', 0x530490)
local deleteMatchFn = ffi.cast('void (__thiscall *)(void*, int, uint32_t, int)', 0x531C90)
local clearFn       = ffi.cast('void (__thiscall *)(void*, int, int)', 0x52FD70)
local translateFn   = ffi.cast('int (__cdecl *)(uint32_t*, long, unsigned int)', 0x747820)

-- One buffer, reused. GTATranslateKey writes rsNULL into it before it does
-- anything else, so it never carries a stale code between calls.
local keyOut = ffi.new('uint32_t[1]')

-- The two columns this module writes. Mouse and joystick are readable but not
-- writable here: a mouse rebind needs SetMouseButtonAssociatedWithAction and a
-- capture path that does not exist yet.
M.KEYBOARD_TYPES = {M.TYPE.KEYBOARD, M.TYPE.OPTIONAL_EXTRA_KEY}

local function isKeyboardType(ctype)
    return ctype == M.TYPE.KEYBOARD or ctype == M.TYPE.OPTIONAL_EXTRA_KEY
end

--- Cheap sanity check on the layout, NOT on whether the game is running.
--- Reading an unmapped 0xB70D08 faults rather than returning nonsense, so
--- there is nothing to test for there; what this catches is a build whose
--- m_Actions sits somewhere else, before anything writes to it.
---@return boolean
function M.isAvailable()
    if not WRITE_OK then return false end
    local ok, sane = pcall(function()
        for action = 0, M.ACTION_COUNT - 1 do
            for ctype = 0, M.TYPE_COUNT - 1 do
                local slot = actions[action].keys[ctype]
                if slot.order > 4 then return false end
                if slot.key > 0xFF and (slot.key < 1000 or slot.key > M.NONE) then
                    return false
                end
            end
        end
        return true
    end)
    return ok and sane
end

--- Bind a key to an action, the way CMenuManager::UserInput does. Live on the
--- next frame; call writeSettings() to make it outlast the session.
---@param action number eControllerAction
---@param key number RsKeyCodes, or nil / rsNULL to clear
---@param ctype number KEYBOARD or OPTIONAL_EXTRA_KEY
---@return boolean ok
---@return string|nil err
function M.setKey(action, key, ctype)
    action, ctype = clampAction(action), clampType(ctype)
    if not action or not ctype then return false, 'action or type out of range' end
    if ctype == M.TYPE.JOY_STICK then return false, 'no joystick capture path' end
    if not WRITE_OK then return false, 'ffi cannot declare the game functions' end
    if M.isUnbound(key) then return M.clearKey(action, ctype) end

    -- 1. Blank the target column FIRST. This is not tidiness, it is the order
    --    arithmetic. SetControllerKeyAssociatedWithAction ends with
    --
    --        order = GetNumOfSettingsForAction(action) + 1
    --
    --    and that count walks all four columns looking for non-blank keys. Re-
    --    binding a column that already holds a key therefore counts the key it
    --    is about to overwrite, and the new order comes out one too high -
    --    leaving nothing at rank 1 for an action that plainly has a key. The
    --    pause menu reads by rank (GetControllerSettingTextWithOrderNumber),
    --    so the row goes blank there while this panel, which reads by column,
    --    still shows it. CMenuManager::UserInput clears first for exactly this
    --    reason and the sequence below is that function's, in its order.
    clearFn(cfgMgr, action, ctype)

    -- 2. Take the key off whatever else held it, scoped the way the game
    --    scopes it. Keyboard passes twice because its two columns share one
    --    key space; mouse is its own space and passes once.
    if ctype == M.TYPE.MOUSE then
        deleteMatchFn(cfgMgr, action, key, M.TYPE.MOUSE)
    else
        deleteMatchFn(cfgMgr, action, key, M.TYPE.KEYBOARD)
        deleteMatchFn(cfgMgr, action, key, M.TYPE.OPTIONAL_EXTRA_KEY)
    end

    -- 3. Store it. Mouse goes through the same setter the keyboard does:
    --    CMenuManager::UserInput calls SetControllerKeyAssociatedWithAction for
    --    all three, and never SetMouseButtonAssociatedWithAction (0x52F590),
    --    whose prologue is stolen-bytes patched in this exe anyway.
    setKeyFn(cfgMgr, action, key, ctype)
    return true
end

--- ClearSettingsAssociatedWithAction (0x52FD70): blank one column of one
--- action and recompute the order.
---@param action number
---@param ctype number
---@return boolean ok
---@return string|nil err
function M.clearKey(action, ctype)
    action, ctype = clampAction(action), clampType(ctype)
    if not action or not ctype then return false, 'action or type out of range' end
    if ctype == M.TYPE.JOY_STICK then return false, 'no joystick capture path' end
    if not WRITE_OK then return false, 'ffi cannot declare the game functions' end
    clearFn(cfgMgr, action, ctype)
    return true
end

--[[
    SHIFT DOES NOT COME OUT OF GTATranslateKey

    Every other key does, which is why this module calls it. Shift is the one
    the game routes somewhere else entirely, and a rebind panel that only asks
    GTATranslateKey simply cannot bind it.

    Its handler (0x74784B, reached from the jump table at 0x747B68) is:

        cmp DWORD PTR ds:0xc8cf68, 1     ; OSVer == WIN_98 ?
        jne 0x747b64                     ; -> xor al,al ; ret
        mov DWORD PTR [esi], 0x418       ; rsSHIFT, Win98 only
        mov al, 1

    So on anything newer than Windows 98 - which is everything - it returns
    FALSE and leaves *ck at the rsNULL the function wrote on entry. Not an
    error path: the game gets shift from GTATranslateShiftKey (0x747CD0)
    instead, which polls GetKeyState(VK_LSHIFT) and GetKeyState(VK_RSHIFT)
    directly and posts rsLSHIFT or rsRSHIFT. That is also why consuming
    WM_KEYDOWN cannot hide shift from the game: shift never travelled through
    the message queue in the first place.

    Note the two are not interchangeable. GTATranslateKey would have given
    rsSHIFT (1048, "either shift"); the path the game actually uses gives
    rsLSHIFT (1046) or rsRSHIFT (1047). The specific one is what a stock config
    holds - PED_SPRINT ships as rsLSHIFT - so that is what this produces.

    Left from right comes from the scan code in lParam bits 16-23, which is
    carried by the very message being handled and needs no polling. GetKeyState
    is the fallback for a host that does not fill it in.

    VK_LSHIFT and VK_RSHIFT are handled too. They fall outside GTATranslateKey's
    8..0x91 jump table and reach its MapVirtualKey default, where
    MAPVK_VK_TO_CHAR yields 0 - which the function reports as a SUCCESS with a
    key code of 0. Anything delivering those directly would otherwise bind an
    action to nothing.
]]
local VK_SHIFT, VK_LSHIFT, VK_RSHIFT = 0x10, 0xA0, 0xA1
local SCAN_LSHIFT, SCAN_RSHIFT = 0x2A, 0x36

local function scanCode(lparam)
    local l = tonumber(lparam) or 0
    if l < 0 then l = l + 0x100000000 end
    return math.floor(l / 0x10000) % 0x100
end

-- Resolved lazily and only for shift, so a host with no user32 still binds
-- left shift (the common case, and what the game ships sprint on).
local getKeyState
do
    pcall(ffi.cdef, 'short __stdcall GetKeyState(int vk);')
    local loaded, user32 = pcall(ffi.load, 'user32')
    if loaded then
        local got, fn = pcall(function() return user32.GetKeyState end)
        if got and fn then
            getKeyState = function(vk)
                local okc, r = pcall(fn, vk)
                return okc and tonumber(r) or 0
            end
        end
    end
end

local function shiftCode(wparam, lparam)
    if wparam == VK_LSHIFT then return M.KEY.LSHIFT end
    if wparam == VK_RSHIFT then return M.KEY.RSHIFT end
    local scan = scanCode(lparam)
    if scan == SCAN_RSHIFT then return M.KEY.RSHIFT end
    if scan == SCAN_LSHIFT then return M.KEY.LSHIFT end
    -- No usable scan code. Ask the way GTATranslateShiftKey does.
    if getKeyState and getKeyState(VK_RSHIFT) < 0 then return M.KEY.RSHIFT end
    return M.KEY.LSHIFT
end

--- A virtual key from onWindowMessage, translated the way the game would have
--- translated it on the way in.
---
--- This calls GTATranslateKey (0x747820) rather than reimplementing it, and
--- the reason is lParam. Half the keyboard is disambiguated by the KF_EXTENDED
--- bit and not by the virtual key at all: VK_PRIOR is rsPGUP extended and
--- rsPADPGUP unextended, and the same split covers the arrows, Home, End,
--- Insert, Delete, Enter, Ctrl and Alt. onWindowMessage hands over the same
--- wParam and lParam the game's own window procedure saw, so passing them
--- straight through is not an approximation of the game's answer, it is the
--- game's answer.
---@param wparam number the virtual key
---@param lparam number the message's lParam, carrying KF_EXTENDED
---@return number|nil key RsKeyCodes, nil when the key has no binding form
function M.keyFromMessage(wparam, lparam)
    -- Before the ffi call, not after: GTATranslateKey reports failure for
    -- shift, so there is nothing to fall back from. See the block above.
    if wparam == VK_SHIFT or wparam == VK_LSHIFT or wparam == VK_RSHIFT then
        return shiftCode(wparam, lparam)
    end
    if not WRITE_OK then return nil end
    local got = translateFn(keyOut, lparam or 0, wparam)
    if got == 0 then return nil end
    local key = keyOut[0]
    if M.isUnbound(key) then return nil end
    return key
end

--- Both keyboard columns of every action, as plain Lua. What restore() takes.
---@return table
function M.snapshot()
    local out = {}
    for _, ctype in ipairs(M.KEYBOARD_TYPES) do
        local column = {}
        for action = 0, M.ACTION_COUNT - 1 do
            column[action] = actions[action].keys[ctype].key
        end
        out[ctype] = column
    end
    return out
end

--- Put a snapshot back, through setKey so the orders end up consistent rather
--- than restored to whatever they happened to be.
---@param snap table from snapshot()
---@return boolean ok
---@return string|nil err
function M.restore(snap)
    if type(snap) ~= 'table' then return false, 'not a snapshot' end
    if not WRITE_OK then return false, 'ffi cannot declare the game functions' end
    -- Clear first, both columns, or a delete pass during the set phase can
    -- knock out a key this snapshot is about to restore somewhere else.
    for _, ctype in ipairs(M.KEYBOARD_TYPES) do
        if snap[ctype] then
            for action = 0, M.ACTION_COUNT - 1 do clearFn(cfgMgr, action, ctype) end
        end
    end
    for _, ctype in ipairs(M.KEYBOARD_TYPES) do
        local column = snap[ctype]
        if column then
            for action = 0, M.ACTION_COUNT - 1 do
                local key = column[action]
                if not M.isUnbound(key) then
                    setKeyFn(cfgMgr, action, key, ctype)
                end
            end
        end
    end
    return true
end

local function le32(v)
    return string.char(v % 256, math.floor(v / 256) % 256,
                       math.floor(v / 65536) % 256, math.floor(v / 16777216) % 256)
end

--- The binding area of a settings file, in the record order LoadSettings
--- validates. Split out of writeSettings because it is the half that can be
--- wrong in a way no reader would notice, and it is the half that can be
--- tested off-process: pass a getter backed by a parsed snapshot and the
--- output has to come back byte-identical to the file it came from.
---@param get function (action, ctype) -> key, order
---@return string blob TYPE_COUNT * ACTION_COUNT * 12 bytes
function M.encodeBindings(get)
    local parts = {}
    for ctype = 0, M.TYPE_COUNT - 1 do
        for action = 0, M.ACTION_COUNT - 1 do
            local key, order = get(action, ctype)
            parts[#parts + 1] = le32(action) .. le32(key or M.NONE) .. le32(order or 0)
        end
    end
    return table.concat(parts)
end

local function liveBinding(action, ctype)
    local slot = actions[action].keys[ctype]
    return slot.key, slot.order
end

--- Write bindings back into gta_sa.set.
---
--- Only the binding records are replaced. Everything after them is
--- CMenuManager's own video and audio block, which this module does not model,
--- so the file has to already exist and already parse - creating one from
--- scratch would mean inventing that tail. That is also why this does not call
--- CMenuManager::SaveSettings (0x57C660): that would rewrite the whole file,
--- including settings nothing here has touched.
---
--- The version dword is left exactly as found. Rewriting it would be claiming
--- the tail matches that version, and the tail is the part not being rewritten.
---@param path string|nil defaults to settingsPath()
---@param get function|nil (action, ctype) -> key, order; defaults to live memory
---@return boolean ok
---@return string|nil err
function M.writeSettings(path, get)
    path = path or M.settingsPath()
    if not path then return false, 'no settings path' end

    local file, ferr = io.open(path, 'rb')
    if not file then return false, ferr or ('cannot open ' .. path) end
    local data = file:read('*a')
    file:close()

    local area = M.TYPE_COUNT * M.ACTION_COUNT * 12
    if not data or #data < 4 + area then
        return false, 'existing file is too short to patch'
    end
    if dword(data, 0) < M.FILE_VERSION then
        return false, 'existing file is an older settings version'
    end

    local blob = M.encodeBindings(get or liveBinding)
    if #blob ~= area then return false, 'encoded the wrong number of records' end

    local rebuilt = data:sub(1, 4) .. blob .. data:sub(5 + area)
    if #rebuilt ~= #data then return false, 'rebuilt file changed length' end

    local out, oerr = io.open(path, 'wb')
    if not out then return false, oerr or ('cannot write ' .. path) end
    out:write(rebuilt)
    out:close()
    return true
end


return M
