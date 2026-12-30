-- Only during bind registration. Leave the Super+K source scanner untouched.
if type(hl) ~= "table" or type(hl.dispatch) ~= "function" or
   type(hl.bind) ~= "function" or type(hl.dsp.event) ~= "function" then return end

local bind = hl.bind
local catalog, handles = {}, {}
-- A new generation keeps queued events from selecting a different action after reload.
local generation = string.format("%x%x", os.time(), math.floor(os.clock() * 1000000))
local control = { enabled = false, guide = true }
_G.shortcut_cue = control

-- Observe only Super presses. Sample named modifiers while the guide is live.
-- No global keyboard callback, text input, key history or idle polling.
local timer, previous, remaining
local function guide(mask)
  if mask == previous then return end
  previous = mask
  pcall(hl.dispatch, hl.dsp.event("shortcut-cue:" .. generation .. ":guide:" .. mask))
end

local function stop()
  if timer then timer:set_enabled(false) end
  if previous then guide(0); previous = nil end
end

local function down(name)
  return hl.is_key_down(name .. "_L") or hl.is_key_down(name .. "_R")
end

local function sample()
  -- Bound a missed release after a seat change to the UI safety timeout.
  if not control.enabled or not control.guide or remaining <= 0 or not down("Super") then
    stop()
    return
  end
  remaining = remaining - 1
  guide(1 + (down("Shift") and 2 or 0) + (down("Control") and 4 or 0) + (down("Alt") and 8 or 0))
end

local function start()
  if control.enabled and control.guide then
    -- One reusable timer. Its normal 35 ms interval resumes after the first tick.
    -- The standalone config verifier has no event loop during registration.
    if not timer then timer = hl.timer(sample, {type="repeat", timeout=35}) end
    remaining = math.ceil(30000 / 35)
    timer:set_timeout(250)
  end
end

local function installGuide()
  for _, side in ipairs({"Super_L", "Super_R"}) do
    bind("SUPER + " .. side, start, {ignore_mods=true, non_consuming=true, transparent=true})
  end
end

-- Opt in to exactly one application chord. The compositor also passes it
-- to the focused client. Never bind Backspace alone or poll typed keys.
local backWord
function control.setBackWord(enabled)
  if backWord and tostring(backWord) == "HL.Keybind(expired)" then backWord = nil end
  if not backWord and enabled then
    backWord = bind("CTRL + BACKSPACE", hl.dsp.event("shortcut-cue:" .. generation .. ":backWord"),
                    {non_consuming=true, transparent=true})
  elseif backWord then
    backWord:set_enabled(enabled)
  end
end

local function eligible(keys, opts)
  if type(keys) ~= "string" or type(opts) ~= "table" or
     type(opts.description) ~= "string" or #opts.description > 160 or
     not opts.description:match("%S") or opts.description:find("%c") then return false end
  -- Exclude pass-through, repeat, hold/release, mouse and lock-allowed actions.
  for flag, value in pairs(opts) do
    if flag ~= "description" and value then return false end
  end
  local chord = keys:upper():gsub("%s+", "")
  if not ("+" .. chord):find("+SUPER+", 1, true) or chord:find("MOUSE") or
     chord:find("SWITCH:") or chord:find("SUPER_[LR]") then return false end
  local name = opts.description:lower()
  for _, word in ipairs({"password","bitwarden","passphrase","lock system","pinentry",
                         "screenshot","screenrecord","color picker","extract text","voice command"}) do
    if name:find(word, 1, true) then return false end
  end
  return true
end

local function decorate(keys, action, opts)
  local kind = type(action)
  if (kind ~= "function" and kind ~= "userdata") or not eligible(keys, opts) then return action end
  local id = #catalog + 1
  local event = hl.dsp.event("shortcut-cue:" .. generation .. ":" .. id)
  catalog[id] = keys .. "|" .. opts.description
  -- Global shortcuts get a second callback on release. Forward both, label once.
  local global = tostring(action) == "HL.Dispatcher(global)"
  local release = false
  return function(...)
    local show = control.enabled and not release
    if global then release = not release end
    if show then
      pcall(stop)
      pcall(hl.dispatch, event)
    end
    if kind == "function" then return action(...) end
    return hl.dispatch(action)
  end
end

local function register(keys, action, opts, ...)
  local ok, wrapped = pcall(decorate, keys, action, opts)
  local handle = bind(keys, ok and wrapped or action, opts, ...)
  if ok and wrapped ~= action then handles[#catalog] = handle end
  return handle
end

local function finish()
  if hl.bind == register then hl.bind = bind end
  -- Personal overrides can remove earlier defaults. Keep IDs stable across holes.
  for id, handle in pairs(handles) do
    if tostring(handle) == "HL.Keybind(expired)" then catalog[id] = "" end
  end
  control.catalog = generation .. "\n" .. table.concat(catalog, "\n")
  control.guideReady = pcall(installGuide)
end
hl.bind = register
return finish
