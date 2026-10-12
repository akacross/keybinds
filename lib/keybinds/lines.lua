-- SPDX-License-Identifier: GPL-3.0-or-later
--[[
    keybinds.lines - what a bind's lines become when it fires, with no game in
    it (TEST-2: lib/keybinds/test/keybinds_test.lua).

    The entry owns the resolvers - one per {name}, each asking the game - and
    hands them in; this module does the text: {name} placeholders, then
    {toggle(a|b)} and {random(a|b)}, then {newline:ms} splitting into
    {action, text, wait} segments. A bind runs whole or not at all: one
    placeholder with no value holds the whole bind (expandLines -> nil,
    missing).
]]

local M = { _VERSION = '0.1.0' }

M.TEXT_ACTIONS = {server = true, input = true}
M.MAX_WAIT = 600000

--- 'Nick_Name' -> 'Nick'.
function M.firstName(name) return name and name:match('^[^_]+') or nil end

--- 'a|b|c' (or sputnik's 'a/b/c') -> {'a', 'b', 'c'}.
function M.splitOptions(body)
    local options = {}
    local sep = body:find('|', 1, true) and '|' or '/'
    for option in (body .. sep):gmatch('(.-)' .. (sep == '|' and '%|' or '/')) do
        options[#options + 1] = option
    end
    return options
end

--- A context for one activation: values memoize (so {closestPlayerId} and
--- {closestPlayerName} name the same player), state is the toggle's.
function M.newContext(state) return {values = {}, state = state} end

--[[
    expand(text, ctx, resolvers[, random]) -> text | nil, missing

    resolvers[name](ctx) -> string or nil. {name} first, so a placeholder
    inside {random(...)} is already filled when the option is picked. An
    unknown name is left alone: {FFFFFF} is a colour code, not a typo.
    `random(n)` defaults to math.random (injectable for the test).
]]
function M.expand(text, ctx, resolvers, random)
    random = random or math.random
    local missing
    local out = text:gsub('{(%w+)}', function(name)
        local resolve = resolvers[name]
        if not resolve then return nil end
        if ctx.values[name] == nil then
            local ok, value = pcall(resolve, ctx)
            ctx.values[name] = (ok and value ~= nil and value ~= '') and tostring(value) or false
        end
        if not ctx.values[name] then
            missing = missing or name
            return nil
        end
        return ctx.values[name]
    end)
    if missing then return nil, missing end
    out = out:gsub('{toggle%(([^)]*)%)}', function(body)
        local options = M.splitOptions(body)
        return (ctx.state == false and options[2] or options[1]) or ''
    end)
    out = out:gsub('{random%(([^)]*)%)}', function(body)
        local options = M.splitOptions(body)
        return #options > 0 and options[random(#options)] or ''
    end)
    return out
end

--[[
    expandLines(lines, ctx, resolvers[, random]) -> segments | nil, missing

    lines are {action, text, wait}. A non-text action is one segment with no
    text. {newline:ms} splits a line; its delay is added to the segment before
    it (capped at MAX_WAIT), and the line's own wait goes on its last segment.
]]
function M.expandLines(lines, ctx, resolvers, random)
    local segments = {}
    for _, line in ipairs(lines) do
        if not M.TEXT_ACTIONS[line.action] then
            segments[#segments + 1] = {action = line.action, text = '', wait = line.wait}
        else
            local text, missing = M.expand(line.text, ctx, resolvers, random)
            if not text then return nil, missing end
            local last = 1
            for startPos, delay, endPos in text:gmatch('(){newline:?(%d*)}()') do
                local part = text:sub(last, startPos - 1):match('^%s*(.-)%s*$')
                if part ~= '' then segments[#segments + 1] = {action = line.action, text = part, wait = 0} end
                if #segments > 0 then
                    segments[#segments].wait = segments[#segments].wait + math.min(tonumber(delay) or 0, M.MAX_WAIT)
                end
                last = endPos
            end
            local rest = text:sub(last):match('^%s*(.-)%s*$')
            if rest ~= '' then
                segments[#segments + 1] = {action = line.action, text = rest, wait = line.wait}
            elseif #segments > 0 then
                segments[#segments].wait = segments[#segments].wait + line.wait
            end
        end
    end
    return segments
end

--[[
    blocked(bind, facts, order) -> nil when the bind may run, else why not.

    facts: ui (an interface the bind does not allow is open), state(key) ->
    the player is in that state, leo, driver. A bind with any state ticked
    runs in any ONE of them.
]]
function M.blocked(bind, facts, order)
    if facts.ui then return 'an interface is open' end
    local any, passed = false, false
    for _, key in ipairs(order) do
        if bind.states and bind.states[key] then
            any = true
            if facts.state(key) then passed = true break end
        end
    end
    if any and not passed then return 'player state' end
    if bind.leo and not facts.leo then return 'no LEO badge' end
    if bind.driver and not facts.driver then return 'not the driver' end
    return nil
end

return M
