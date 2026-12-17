-- SPDX-License-Identifier: GPL-3.0-or-later
-- Host Hyprland 0.57+. The guest already maps the Logo key to Command.
local name = "macncheez"
local function selected()
    local w = hl.get_active_window()
    return w and w.class == "macncheez-desktop" and w.mapped
        and (w.fullscreen == 2 or w.fullscreen == 3)
end

local function release()
    if hl.get_current_submap() == name then
        hl.dispatch(hl.dsp.submap("reset"))
    end
end

local function update()
    if not selected() then
        release()
        return
    end
    local current = hl.get_current_submap()
    if current == "" or current == "default" then
        hl.dispatch(hl.dsp.submap(name))
    end
end

local function leave()
    release()
    if selected() then
        hl.dispatch(hl.dsp.window.fullscreen({ mode = "fullscreen", action = "unset" }))
    end
end

hl.define_submap(name, function()
    hl.bind("SUPER + F", leave, { dont_inhibit = true })
    -- Also let the guest release any pointer lock or inner fullscreen mode.
    hl.bind("CTRL + ALT + Escape", leave, { dont_inhibit = true, non_consuming = true })
end)
hl.on("window.active", update)
hl.on("window.fullscreen", update)
hl.on("window.close", function(w)
    if w and w.class == "macncheez-desktop" then release() end
end)
hl.on("config.reloaded", update)
hl.on("config.unload", release)
