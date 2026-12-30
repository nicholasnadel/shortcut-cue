-- Use fake registrations only. No input or running compositor required.
local events, actions, fail = {}, 0, false
local function bind(k, fn, opts) return { fn = fn, opts = opts } end
hl = { bind = bind, dsp = { event = function(id) return id end }, dispatch = function(event)
    if fail then error("unavailable") end
    table.insert(events,event)
end }
local finish = dofile("bridge.lua")
local function fn(v) actions = actions + 1; return v end
local opt = {description="Full screen"}
local f = hl.bind("SUPER + F",fn,opt)
local removed = hl.bind("SUPER + W",fn,{description="Close window"})
setmetatable(removed, { __tostring = function() return "HL.Keybind(expired)" end })
assert(f.opts == opt)
assert(f.fn(5) == 5 and actions == 1 and #events == 0)
shortcut_cue.enabled = true
assert(f.fn(6) == 6 and actions == 2 and #events == 1)
assert(events[1]:match("^shortcut%-cue:%x+:1$"))
fail = true
assert(f.fn(7) == 7 and actions == 3)
for _,key in ipairs({"A","CTRL + V","SUPER + mouse_down","SUPER + Super_L","SHIFT + 1"}) do
    assert(hl.bind(key,fn,opt).fn == fn)
end
for _,flag in ipairs({"mouse","locked","release","non_consuming","repeating","transparent","ignore_mods"}) do
    assert(hl.bind("SUPER + K",fn,{description="Other",[flag]=true}).fn == fn)
end
for _,desc in ipairs({"Passwords","Lock system","Screenshot","", "bad\nrow"}) do
    assert(hl.bind("SUPER + K",fn,{description=desc}).fn == fn)
end
finish()
assert(hl.bind == bind)
assert(shortcut_cue.catalog:match("^%x+\nSUPER %+ F|Full screen\n$"))
print("Bridge OK")

-- Rehearse the timer and dispatch sequence without touching the real keyboard.
local keys, starts, clock = {}, {}, {}
hl.is_key_down = function(key)
    assert(key:match("^Super_") or key:match("^Shift_") or key:match("^Alt_") or key:match("^Control_"))
    return keys[key]
end
hl.timer = function(fn, opts)
    assert(opts.type == "repeat" and opts.timeout == 35)
    clock.tick = fn
    function clock:set_timeout(ms) self.ms=ms; self.active=true end
    function clock:set_enabled(value) self.active=value end
    return clock
end
hl.bind = function(k, fn, opts)
    if k:match("Super_") then
        assert(opts.non_consuming and opts.ignore_mods and opts.transparent)
        starts[k] = fn
    end
    return bind(k, fn, opts)
end
events, fail = {}, false
finish = dofile("bridge.lua")
f = hl.bind("SUPER + F",fn,opt)
finish()
assert(shortcut_cue.guideReady and not clock.active)
shortcut_cue.enabled = true
local start = starts["SUPER + Super_L"]
start()
clock.tick()
assert(not clock.active and #events == 0)
keys.Super_L = true
start()
assert(clock.active and clock.ms == 250)
assert(f.fn(8) == 8 and #events == 1 and not clock.active)
start()
clock.tick()
clock.tick()
assert(#events == 2 and events[2]:match(":guide:1$"))
keys.Shift_R, keys.Alt_L, keys.Control_L = true, true, true
clock.tick()
assert(events[3]:match(":guide:15$"))
keys.Alt_L = false
clock.tick()
assert(events[4]:match(":guide:7$"))
assert(f.fn(9) == 9 and events[5]:match(":guide:0$") and events[6]:match(":1$"))
assert(not clock.active)
keys.Super_L, keys.Super_R = nil, true
starts["SUPER + Super_R"]()
clock.tick()
keys.Super_R = nil
clock.tick()
assert(not clock.active and events[8]:match(":guide:0$"))
shortcut_cue.guide = false
start()
assert(not clock.active)
print("Modifier guide OK")
shortcut_cue.guide = true
keys.Super_L = true
start()
for _ = 1,900 do if clock.active then clock.tick() end end
assert(not clock.active and events[#events]:match(":guide:0$"))
print("Stale hold timeout OK")

local observer, installs = nil, 0
hl.bind = function(k, action, opts)
    if k == "CTRL + BACKSPACE" then
        installs = installs + 1
        assert(opts.non_consuming and opts.transparent and not opts.ignore_mods and not opts.locked)
        assert(action:match("^shortcut%-cue:%x+:backWord$"))
        observer = {active=true, set_enabled=function(self, value) self.active = value end}
        return observer
    end
    return bind(k,action,opts)
end
dofile("bridge.lua")()
shortcut_cue.setBackWord(false)
assert(installs == 0)
shortcut_cue.setBackWord(true)
shortcut_cue.setBackWord(true)
assert(installs == 1 and observer.active)
shortcut_cue.setBackWord(false)
assert(not observer.active)
shortcut_cue.setBackWord(true)
assert(observer.active and installs == 1)
print("Optional Ctrl + Backspace observer OK")
