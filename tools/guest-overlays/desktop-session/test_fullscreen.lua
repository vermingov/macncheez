-- SPDX-License-Identifier: GPL-3.0-or-later
-- Run with lua test_fullscreen.lua. All compositor state is private to this process.
local events, keys = {}, {}
local current, active, defining, exits = "", nil, nil, 0
local desktop = { class = "macncheez-desktop", mapped = true, fullscreen = 0, address = "0x1" }
local other = { class = "other", mapped = true, fullscreen = 2, address = "0x2" }

local function emit(event, ...)
    for _, callback in ipairs(events[event] or {}) do callback(...) end
end

local function expect(map)
    assert(current == map, ("expected submap %q, got %q"):format(map, current))
end

hl = {
    get_current_submap = function() return current end,
    get_active_window = function() return active end,
    on = function(event, callback)
        events[event] = events[event] or {}
        table.insert(events[event], callback)
    end,
    define_submap = function(name, callback)
        defining = name
        callback()
        defining = nil
    end,
    bind = function(chord, action, flags)
        assert(defining == "macncheez", "must not change global bindings")
        local key = chord:upper():gsub("%s+", "")
        assert(not keys[key], "duplicate binding")
        keys[key] = { action = action, flags = flags or {} }
    end,
    dispatch = function(action) action() end,
    dsp = {
        submap = function(name)
            return function() current = name == "reset" and "" or name end
        end,
        window = {
            fullscreen = function(options)
                return function()
                    assert(options.mode == "fullscreen" and options.action == "unset")
                    assert(active == desktop and active.fullscreen >= 2)
                    exits = exits + 1
                    active.fullscreen = 0
                    emit("window.fullscreen", active)
                end
            end,
        },
    },
}

local dir = arg[0]:match("^(.*/)") or "./"
dofile(dir .. "hyprland-fullscreen.lua")
expect("")

local function focus(window, expected)
    active = window
    emit("window.active", window, 0)
    expect(expected)
end

local function fullscreen(mode, expected)
    desktop.fullscreen = mode
    emit("window.fullscreen", desktop)
    expect(expected)
end

assert(not keys["SUPER+SUPER_L"] and not keys["SUPER+SPACE"] and not keys["SUPER+Q"])
assert(keys["CTRL+ALT+ESCAPE"].flags.non_consuming, "guest must receive emergency escape")
focus(other, "")
fullscreen(2, "") -- Background windows cannot take over shortcuts.
desktop.mapped = false
focus(desktop, "")
desktop.mapped = true
current = "resize"
focus(desktop, "resize")
current = ""
focus(desktop, "macncheez")
focus(nil, "")
focus(desktop, "macncheez")
focus(other, "")
desktop.fullscreen = 0
focus(desktop, "")
fullscreen(1, "") -- Maximized, with host panels visible.
fullscreen(2, "macncheez")
fullscreen(0, "")
current = "default"
fullscreen(3, "macncheez")
emit("window.close", other)
expect("macncheez")
emit("window.close", desktop)
expect("")

for _, key in ipairs({ "SUPER+F", "CTRL+ALT+ESCAPE" }) do
    fullscreen(2, "macncheez")
    local binding = assert(keys[key], "missing " .. key)
    assert(binding.flags.dont_inhibit, key .. " should work even under shortcut inhibition")
    binding.action()
    expect("")
    assert(desktop.fullscreen == 0)
end
assert(exits == 2)
fullscreen(2, "macncheez")
emit("config.unload")
expect("")
emit("config.reloaded")
expect("macncheez")
print("PASS  Fullscreen submap scope, focus, exit bindings and cleanup")
