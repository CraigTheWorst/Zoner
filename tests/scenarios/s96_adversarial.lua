-- Scenario: adversarial state-sequence probing (task T22, an internal review record).
-- Every test here is a probe that PASSED against the current tree and is kept as a regression guard. Probes that
-- exposed a defect are NOT here: they live in tests/repro/adversarial/ (one script each, exit 1 while the defect exists).
-- AUTOMATED (harness-only). Run: luajit tests/scenarios/s96_adversarial.lua
local T = dofile("tests/harness/check.lua")
local P = dofile("tests/harness/probe.lua")
local H = dofile("tests/harness/client.lua")

local BLIZZARD = "reference/wow-ui-source/Interface/AddOns/"

local function drawnName(h) return h.ns.Announcer.Inspect().parts.name.obj:GetText() end

local function payloadFor(h, zone, kind, onStart)
  local payload = h.ns.MakePayload({ zone = zone, subzone = "In " .. zone }, kind or "zone", false)
  payload.onStart = onStart
  return payload
end

local function visitedKeys(h)
  local keys = {}
  for key in pairs(h.ns.state.charVisited) do keys[#keys + 1] = key end
  table.sort(keys)
  return table.concat(keys, ",")
end

local function plainWorld(opts)
  local h = T.track(H.new(opts))
  h:load()
  h:boot(true)
  h:advance(2)
  return h
end

local function optionRow(h, key)
  for _, row in ipairs(h.ns.Options.Inspect().rows) do
    if row.key == key then return row end
  end
end

---------------------------------------------------------------------------
-- Announcer state machine
---------------------------------------------------------------------------
T.test("announcer: random Show/Hide/Relayout/settings/preview walks keep the state machine consistent (150 seeds)", function()
  for seed = 1, 150 do
    math.randomseed(seed)
    local h = plainWorld()
    local announcer = h.ns.Announcer
    local started, count = {}, 0
    for _ = 1, 50 do
      local roll = math.random(12)
      if roll <= 4 then
        count = count + 1
        local id, kind = count, math.random(2) == 1 and "zone" or "subzone"
        local payload = payloadFor(h, "Z" .. id, kind, function()
          started[id] = (started[id] or 0) + 1
          local expected = kind == "subzone" and "In Z" .. id or "Z" .. id
          T.eq(drawnName(h), expected, "onStart runs when its own card is the one drawn (seed " .. seed .. ")")
        end)
        announcer.Show(payload)
      elseif roll == 5 then announcer.Hide(true)
      elseif roll == 6 then announcer.Hide(false)
      elseif roll == 7 then announcer.Relayout()
      elseif roll == 8 then h.ns.Set("scale", 0.5 + math.random() * 1.5)
      elseif roll == 9 then
        h.ns.Set("fadeIn", 0.2 + math.random() * 1.8)
        h.ns.Set("fadeOut", 0.3 + math.random() * 2.7)
        h.ns.Set("duration", 1.5 + math.random() * 6.5)
      elseif roll == 10 then h.ns.Preview(true)
      else h:advance(math.random() * 1.5, 1 / (10 + math.random(50))) end
      T.eq(h:onUpdateCount() > 0, announcer.IsShowing(), "OnUpdate exists exactly while an announcement is up (seed " .. seed .. ")")
      for id, times in pairs(started) do T.eq(times, 1, "onStart of payload " .. id .. " ran once") end
    end
    h:advance(40)
    T.eq(announcer.IsShowing(), false, "idle after 40 s (seed " .. seed .. ")")
    T.eq(h:onUpdateCount(), 0)
    T.eq(#h.timers, 0)
  end
end)

T.test("announcer: the last payload handed over (nothing after it) starts exactly once, whatever came before (200 seeds)", function()
  for seed = 1, 200 do
    math.randomseed(seed)
    local h = plainWorld()
    local announcer = h.ns.Announcer
    local started, count, last = {}, 0, nil
    for _ = 1, 40 do
      local roll = math.random(8)
      if roll <= 4 then
        count = count + 1
        local id = count
        announcer.Show(payloadFor(h, "Z" .. id, "zone", function() started[id] = (started[id] or 0) + 1 end))
        last = id
      elseif roll == 5 then announcer.Hide(true); last = nil
      elseif roll == 6 then announcer.Hide(false); last = nil
      elseif roll == 7 then announcer.Relayout()
      else h:advance(math.random() * 0.6, 1 / 30) end
    end
    h:advance(40)
    if last then T.eq(started[last], 1, "last payload " .. last .. " (seed " .. seed .. ")") end
  end
end)

T.test("announcer: Show during the dip during a ramp - only the last payload starts, replaced ones never commit", function()
  local h = plainWorld()
  local announcer, starts = h.ns.Announcer, {}
  local function show(name) announcer.Show(payloadFor(h, name, "zone", function() starts[#starts + 1] = name end)) end
  show("First")
  h:advance(0.5)
  show("Second")          -- dip begins
  h:advance(0.1)
  show("Third")           -- replaces Second inside the dip
  h:advance(0.05)
  show("Fourth")          -- and Third
  h:advance(5)
  T.eq(starts, { "First", "Fourth" })
  T.eq(drawnName(h), "Fourth")
end)

T.test("announcer: Hide(false), Show, Hide(true) ends idle, the queued payload never starts and nothing leaks", function()
  local h = plainWorld()
  local announcer, started = h.ns.Announcer, 0
  announcer.Show(payloadFor(h, "First"))
  h:advance(0.5)
  announcer.Hide(false)
  h:advance(0.05)
  announcer.Show(payloadFor(h, "Second", "zone", function() started = started + 1 end))
  announcer.Hide(true)
  T.eq(announcer.IsShowing(), false)
  T.eq(h:onUpdateCount(), 0)
  h:advance(5)
  T.eq(started, 0)
  T.eq(announcer.IsShowing(), false)
  T.eq(#h.timers, 0)
end)

T.test("announcer: a Show during the short hide ramp starts exactly once, after the ramp", function()
  local h = plainWorld()
  local announcer, started = h.ns.Announcer, 0
  announcer.Show(payloadFor(h, "First"))
  h:advance(0.5)
  announcer.Hide(false)
  h:advance(0.05)
  announcer.Show(payloadFor(h, "Second", "zone", function() started = started + 1 end))
  T.eq(started, 0, "not before the ramp ends")
  h:advance(0.2)
  T.eq(started, 1)
  T.eq(drawnName(h), "Second")
  h:advance(30)
  T.eq(started, 1)
  T.eq(announcer.IsShowing(), false)
end)

T.test("announcer: a second Hide(false) during the hide ramp changes nothing, Hide(true) in idle is harmless", function()
  local h = plainWorld()
  local announcer = h.ns.Announcer
  announcer.Hide(true)
  announcer.Hide(false)
  announcer.Show(payloadFor(h, "First"))
  h:advance(0.5)
  announcer.Hide(false)
  h:advance(0.05)
  announcer.Hide(false)
  h:advance(0.3)
  T.eq(announcer.IsShowing(), false)
  T.eq(h:onUpdateCount(), 0)
end)

T.test("announcer: Relayout in every state (before the first Show, play, dip, hide ramp, idle) raises nothing", function()
  local h = plainWorld()
  local announcer = h.ns.Announcer
  announcer.Relayout()
  announcer.Show(payloadFor(h, "First"))
  announcer.Relayout()
  h:advance(0.5)
  announcer.Relayout()
  announcer.Show(payloadFor(h, "Second"))
  announcer.Relayout()
  h:advance(0.1)
  announcer.Relayout()
  announcer.Hide(false)
  announcer.Relayout()
  h:advance(0.1)
  announcer.Relayout()
  h:advance(1)
  announcer.Relayout()
  T.eq(announcer.IsShowing(), false)
  T.eq(h:onUpdateCount(), 0)
end)

T.test("announcer: scale, opacity, position and text size changed in each phase take effect on what is drawn", function()
  local h = plainWorld()
  local announcer = h.ns.Announcer
  announcer.Show(payloadFor(h, "First"))
  local frame = announcer.Inspect().frame
  h:advance(2)
  h.ns.Set("opacity", 0.5)
  T.near(frame:GetAlpha(), 0.5, 1e-9, "opacity during the hold")
  local before = announcer.Inspect().parts.name.obj.fontSize
  h.ns.Set("textSize", 1.5)
  T.truthy(announcer.Inspect().parts.name.obj.fontSize > before, "text size during the hold")
  local beforeY = frame.points[1][5]
  h.ns.Set("posY", -30)
  T.truthy(frame.points[1][5] < beforeY, "vertical position during the hold")

  announcer.Show(payloadFor(h, "Second"))        -- dip
  h:advance(0.1)
  h.ns.Set("opacity", 1.0)
  T.truthy(frame:GetAlpha() <= 1 and frame:GetAlpha() >= 0, "alpha stays a valid number during the dip")
  h.ns.Set("scale", 0.6)
  h:advance(0.3)
  T.eq(drawnName(h), "Second")
  T.near(frame:GetAlpha(), 1.0, 1e-9, "opacity applies to the card that took over")
  h.ns.Set("posX", 25)
  T.truthy(frame.points[1][4] > 0, "horizontal position during the hold")
  h:advance(30)
  T.eq(announcer.IsShowing(), false)
end)

T.test("announcer: fadeIn / fadeOut / duration extremes in every variant finish on schedule with valid alpha", function()
  for _, mode in ipairs({ "cinematic", "minimal" }) do
    for _, kind in ipairs({ "zone", "subzone" }) do
      for _, fadeIn in ipairs({ 0.2, 2.0 }) do
        for _, fadeOut in ipairs({ 0.3, 3.0 }) do
          for _, hold in ipairs({ 1.5, 8 }) do
            local h = plainWorld()
            h.ns.Set("fadeIn", fadeIn); h.ns.Set("fadeOut", fadeOut); h.ns.Set("duration", hold); h.ns.Set("mode", mode)
            h.ns.Announcer.Show(h.ns.MakePayload({ zone = "Z", subzone = "S", territory = "contested", territoryLabel = "Contested",
              minLevel = 1, maxLevel = 10, danger = true }, kind, false))
            local frame, began = h.ns.Announcer.Inspect().frame, h.now
            while h.ns.Announcer.IsShowing() and h.now - began < 60 do
              h:advance(1 / 30, 1 / 30)
              local alpha = frame:GetAlpha()
              T.truthy(alpha == alpha and alpha >= 0 and alpha <= 1, "alpha in range")
            end
            local scale = (kind == "subzone" and mode == "cinematic") and 0.75 or 1
            local expected
            if mode == "cinematic" then
              expected = 1.15 * fadeIn * scale + hold * scale + fadeOut * scale
            else
              expected = 1.3 * math.max(0.2, 0.5 * fadeIn) + 0.6 * hold + math.max(0.3, 0.6 * fadeOut)
            end
            T.near(h.now - began, expected, 0.2, mode .. "/" .. kind .. " total time")
            T.eq(h:onUpdateCount(), 0)
          end
        end
      end
    end
  end
end)

T.test("announcer: a payload.onStart that raises, re-enters Show, or hides leaves a consistent state", function()
  local h = plainWorld()
  local announcer = h.ns.Announcer
  announcer.Show(payloadFor(h, "Raises", "zone", function() error("onStart failure") end))
  T.eq(announcer.IsShowing(), true, "an error in onStart does not stop the card")
  h:advance(30)

  local reentered = 0
  announcer.Show(payloadFor(h, "Outer", "zone", function()
    reentered = reentered + 1
    announcer.Show(payloadFor(h, "Inner", "zone", function() reentered = reentered + 10 end))
  end))
  h:advance(5)
  T.eq(reentered, 11, "the nested Show queued behind the dip and started once")
  T.eq(drawnName(h), "Inner")
  h:advance(30)

  announcer.Show(payloadFor(h, "Hides", "zone", function() announcer.Hide(true) end))
  T.eq(announcer.IsShowing(), false)
  T.eq(h:onUpdateCount(), 0)
  T.eq(#h.luaErrors, 0)
end)

T.test("announcer: a payload without a drawable name is refused and does not disturb the card in flight", function()
  local h = plainWorld()
  local announcer = h.ns.Announcer
  announcer.Show(payloadFor(h, "First"))
  h:advance(0.5)
  T.eq(announcer.Show({ kind = "zone", zone = "" }), false)
  T.eq(announcer.Show({ kind = "subzone", subzone = nil, zone = "Z" }), false)
  T.eq(announcer.Show("Westfall"), false)
  T.eq(announcer.Show(nil), false)
  h:advance(0.5)
  T.eq(drawnName(h), "First")
  T.eq(announcer.IsShowing(), true)
end)

T.test("announcer: preview over a real card, and two previews in a row, queue behind the dip like any card", function()
  local h = plainWorld()
  h:advance(30)
  h:visit("Westfall")
  h:advance(0.5)
  h.ns.Preview()
  h.ns.Preview()
  h:advance(0.4)
  T.eq(h.ns.Announcer.IsShowing(), true)
  h:advance(30)
  T.eq(h.ns.Announcer.IsShowing(), false)
  T.eq(h:onUpdateCount(), 0)
end)

T.test("announcer: nonsense values written into the saved file are repaired before the Announcer ever sees them", function()
  local account = { schema = 1, settings = { duration = 0 / 0, fadeIn = -5, fadeOut = 1 / 0, scale = "big", opacity = {}, mode = "cinematic" } }
  local h = plainWorld({ account = account })
  local settings = h.ns.GetSettings()
  T.near(settings.duration, 3.5, 1e-9, "NaN is unusable: the default, not a clamp")
  T.near(settings.fadeIn, 0.2, 1e-9)
  T.near(settings.fadeOut, 3.0, 1e-9)
  T.near(settings.scale, 1.0, 1e-9)
  T.near(settings.opacity, 1.0, 1e-9)
  h.ns.Announcer.Show(payloadFor(h, "Westfall"))
  h:advance(30)
  T.eq(h.ns.Announcer.IsShowing(), false)
end)

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
T.test("events: a PLAYER_ENTERING_WORLD storm inside the debounce makes exactly one decision", function()
  local h, spy = P.world(T)
  h:advance(30)
  spy:clear()
  h:setZone("Westfall")
  for index = 1, 30 do
    h:emit("PLAYER_ENTERING_WORLD", index % 2 == 0, false)
    h:advance(0.005)
  end
  h:advance(1)
  T.eq(#spy.decides, 1)
  T.eq(spy.decides[1].zone, "Westfall")
  T.eq(#h.timers, 0)
end)

T.test("events: a zone event during an empty-zone retry wins; the stale retry stays silent", function()
  local h, spy = P.world(T)
  h:advance(30)
  spy:clear()
  h:setZone("")
  h:emit("PLAYER_ENTERING_WORLD", false, false)
  h:advance(0.1)
  h:emit("ZONE_CHANGED_NEW_AREA")
  h:advance(0.05)
  h:setZone("Westfall")
  h:advance(1)
  T.eq(#spy.shows, 1, "one card, not one per timer")
  T.eq(spy.shows[1].zone, "Westfall")
  T.eq(#h.timers, 0)
end)

T.test("events: a retry that finds no zone text gives up silently and the next real zone is announced", function()
  local h, spy = P.world(T, { reload = true })
  h:advance(30)
  spy:clear()
  h:setZone("")
  h:emit("PLAYER_ENTERING_WORLD", false, true)
  h:advance(2)
  T.eq(#spy.shows, 0)
  h:visit("Duskwood")
  T.eq(#spy.shows, 1)
  T.eq(spy.shows[1].zone, "Duskwood")
end)

T.test("events: PLAYER_LEAVING_WORLD inside the debounce cancels the evaluation and leaves nothing queued", function()
  local h, spy = P.world(T)
  h:advance(30)
  spy:clear()
  h:setZone("Westfall")
  h:emit("ZONE_CHANGED_NEW_AREA")
  h:advance(0.1)
  h:emit("PLAYER_LEAVING_WORLD")
  h:advance(2)
  T.eq(#spy.decides, 0)
  T.eq(#h.timers, 0)
  T.eq(h:onUpdateCount(), 0)
end)

T.test("events: combat starting inside the debounce drops the zone; combat that ends inside it does not", function()
  local h, spy = P.world(T)
  h:advance(30)
  spy:clear()
  h:setZone("Westfall"); h:emit("ZONE_CHANGED_NEW_AREA")
  h:advance(0.1)
  h.combat = true; h:emit("PLAYER_REGEN_DISABLED")
  h:advance(0.5)
  T.eq(spy:lastReason(), "combat")
  T.eq(#spy.shows, 0)

  h.combat = false
  h:advance(30)
  h:setZone("Duskwood"); h:emit("ZONE_CHANGED_NEW_AREA")
  h.combat = true; h:emit("PLAYER_REGEN_DISABLED")
  h:advance(0.1)
  h.combat = false; h:emit("PLAYER_REGEN_ENABLED")
  h:advance(0.5)
  T.eq(spy:lastReason(), "ok")
  T.eq(spy.shows[#spy.shows].zone, "Duskwood")
end)

T.test("events: combat starting while a card plays hides it within the short ramp, unless suppressCombat is off", function()
  local h = P.world(T)
  h:advance(0.5)
  T.eq(h.ns.Announcer.IsShowing(), true)
  h.combat = true; h:emit("PLAYER_REGEN_DISABLED")
  h:advance(0.3)
  T.eq(h.ns.Announcer.IsShowing(), false)
  T.eq(h:onUpdateCount(), 0)

  h.combat = false
  h:advance(30)
  h.ns.Set("suppressCombat", false)
  h:visit("Westfall")
  h:advance(0.5)
  h.combat = true; h:emit("PLAYER_REGEN_DISABLED")
  h:advance(0.5)
  T.eq(h.ns.Announcer.IsShowing(), true, "combat is not suppressed: the card finishes")
end)

T.test("events: frequency changed between Decide and start does not stop the start from recording the visit everywhere", function()
  local h = P.world(T)
  h.ns.Set("cooldown", 0)
  h:visit("Westfall")      -- queued behind the login card
  h.ns.Set("frequency", "session")
  h:advance(0.4)
  h.ns.Set("frequency", "character")
  T.eq(h.ns.state.charVisited["n:Westfall"], true)
  T.eq(h.ns.state.session["n:Westfall"], true)
  T.truthy(h.ns.state.lastShown["n:Westfall"], "cooldown clock started")
end)

T.test("events: zone and subzone events interleaved never leave a stuck card, a stale timer or a wrong key", function()
  local h = P.world(T)
  h.ns.Set("subzones", true)
  h.ns.Set("cooldown", 0)
  h:advance(30)
  h:visit("Westfall", "Sentinel Hill")
  T.eq(drawnName(h), "Westfall")
  h:advance(0.5)
  h:visit("Westfall", "Moonbrook", "ZONE_CHANGED")
  h:advance(0.5)
  T.eq(drawnName(h), "Moonbrook")
  h:setZone("Duskwood", "Raven Hill"); h:emit("ZONE_CHANGED_NEW_AREA"); h:emit("ZONE_CHANGED"); h:emit("ZONE_CHANGED_INDOORS")
  h:advance(1)
  T.eq(drawnName(h), "Duskwood", "a burst of three events for a new zone is one zone entry, not zone + subzone")
  h:advance(30)
  T.eq(visitedKeys(h), "n:Duskwood,n:Elwynn Forest,n:Westfall,n:Westfall/Moonbrook")
  T.eq(h.ns.Announcer.IsShowing(), false)
  T.eq(#h.timers, 0)
end)

T.test("events: Restore defaults while a card is queued does not lose or duplicate the queued card", function()
  local h = P.world(T)
  h.ns.Set("cooldown", 0)
  h.ns.SetMode("minimal")
  h:visit("Westfall")
  h.ns.RestoreDefaults()
  h:advance(5)
  T.eq(drawnName(h), "Westfall")
  T.eq(h.ns.state.charVisited["n:Westfall"], true)
  h:advance(30)
  T.eq(h.ns.Announcer.IsShowing(), false)
end)

T.test("events: ResetVisits while a card is queued - the card that starts after the reset is recorded after it", function()
  local h = P.world(T)
  h:visit("Westfall")
  T.eq(h.ns.state.charVisited["n:Westfall"], nil)
  h.ns.ResetVisits()
  h:advance(1)
  T.eq(visitedKeys(h), "n:Westfall", "only what actually started after the reset")
  h:advance(30)
  T.eq(h.ns.Announcer.IsShowing(), false)
end)

T.test("events: mode toggled off and on again slower than the debounce behaves like any other change", function()
  local h, spy = P.world(T)
  h:advance(30)
  spy:clear()
  h:setZone("Westfall"); h:emit("ZONE_CHANGED_NEW_AREA")
  h:advance(0.25)
  h.ns.SetMode("disabled"); h.ns.SetMode("cinematic")
  h:advance(1)
  T.eq(#spy.shows, 1)
  T.eq(spy.shows[1].zone, "Westfall")
end)

T.test("events: every settled event with the mode disabled records the zone, so enabling later does not replay it", function()
  local h = P.world(T)
  h:advance(30)
  h.ns.SetMode("disabled")
  h:visit("Westfall")
  h.ns.SetMode("cinematic")
  h:advance(1)
  T.eq(h.ns.Announcer.IsShowing(), false)
  h:visit("Westfall", "Sentinel Hill", "ZONE_CHANGED")
  T.eq(h.ns.Announcer.IsShowing(), false, "same zone, subzones off")
end)

---------------------------------------------------------------------------
-- Core and Rules
---------------------------------------------------------------------------
T.test("core: saved-data repair of strings-as-numbers, nested extras, huge arrays and an over-cap history", function()
  local junk = {}
  for index = 1, 200000 do junk[index] = true end
  for index = 1, 3000 do junk["n:Zone" .. index] = true end
  junk[""] = true
  junk["n:NotTrue"] = 1
  local account = { schema = 99, settings = { mode = "minimal", cooldown = "30", duration = { 1 }, scale = 1e308, posX = -1 / 0,
    opacity = 0 / 0, subzones = 1, frequency = "session", extra = { nested = { deep = true } } }, extraTop = junk }
  local character = { visited = junk, schema = "x", stray = { 1, 2, 3 } }
  local h = plainWorld({ account = account, character = character })
  local settings = h.ns.GetSettings()
  T.eq(settings.mode, "minimal")
  T.eq(settings.lastActiveMode, "minimal")
  T.eq(settings.cooldown, 30, "string number replaced by the default")
  T.eq(settings.duration, 3.5)
  T.eq(settings.scale, 2.0, "clamped")
  T.eq(settings.posX, -40, "clamped")
  T.eq(settings.opacity, 1.0)
  T.eq(settings.subzones, false)
  T.eq(settings.frequency, "session")
  local topKeys, charKeys, visited = {}, {}, 0
  for key in pairs(h.env.ZonerDB) do topKeys[#topKeys + 1] = key end
  for key in pairs(h.env.ZonerCharDB) do charKeys[#charKeys + 1] = key end
  table.sort(topKeys); table.sort(charKeys)
  T.eq(topKeys, { "schema", "settings" })
  T.eq(charKeys, { "schema", "visited" })
  for key, value in pairs(h.ns.state.charVisited) do
    T.eq(type(key), "string"); T.eq(value, true); T.truthy(key ~= "" and key ~= "n:NotTrue")
    visited = visited + 1
  end
  T.eq(visited, h.ns.MAX_VISITED)
  T.eq(h.env.ZonerCharDB.visited, h.ns.state.charVisited, "the history that is mutated is the one that gets saved")
end)

T.test("core: Set and Validate refuse nil, tables, NaN and secrets, and clamp infinities", function()
  local h = plainWorld()
  for _, bad in ipairs({ 0 / 0, {}, "1", true }) do
    local ok, err = h.ns.Set("scale", bad)
    T.eq(ok, false); T.eq(err, "invalid value")
  end
  T.eq(h.ns.Set(nil, 1), false)
  T.eq(h.ns.Set("mode", nil), false)
  T.eq(h.ns.Set("nonsense", 1), false)
  T.eq(h.ns.Set("scale", math.huge), true); T.eq(h.ns.Get("scale"), 2.0)
  T.eq(h.ns.Set("scale", -math.huge), true); T.eq(h.ns.Get("scale"), 0.5)
  local secret = h:secret("number")
  T.eq(h.ns.Set("scale", secret), false)
  T.eq(h.ns.Get("scale"), 0.5)
end)

T.test("core: a listener that calls ns.Set re-entrantly ends on the last value written, with no error", function()
  local h = plainWorld()
  h.ns.RegisterCallback("SETTING_CHANGED", function(key, value) if key == "scale" and value == 1.5 then h.ns.Set("scale", 0.7) end end)
  h.ns.Set("scale", 1.5)
  T.eq(h.ns.Get("scale"), 0.7)
  T.eq(#h.luaErrors, 0)
end)

T.test("core: a failing listener is reported and does not stop the others or the write", function()
  local h = plainWorld()
  local reached = false
  h.ns.RegisterCallback("SETTING_CHANGED", function() error("listener failure") end)
  h.ns.RegisterCallback("SETTING_CHANGED", function() reached = true end)
  h.ns.Set("posY", 10)
  T.eq(reached, true)
  T.eq(h.ns.Get("posY"), 10)
  T.eq(#h.luaErrors, 1)
  h.luaErrors = {}
end)

T.test("core: Restore defaults with the window open and a card playing repaints the card and the window, leaves history", function()
  local h = P.world(T)
  h:advance(30)
  h.ns.Options.Open()
  h:advance(1)
  h.ns.Set("scale", 1.8); h.ns.Set("posX", 30); h.ns.Set("opacity", 0.4); h.ns.SetMode("minimal")
  h:visit("Westfall")
  h:advance(0.5)
  local frame = h.ns.Announcer.Inspect().frame
  T.near(frame:GetAlpha(), 0.4, 1e-9)
  h.ns.RestoreDefaults()
  T.near(frame:GetAlpha(), 1.0, 1e-9, "the card on screen follows the restored opacity")
  T.eq(h.ns.Get("mode"), "cinematic")
  T.eq(optionRow(h, "scale").valueText:GetText(), "100%", "the open window re-read its sliders")
  T.eq(h.ns.state.charVisited["n:Westfall"], true, "history untouched")
  h:advance(30)
  T.eq(h.ns.Announcer.IsShowing(), false)
  T.eq(h:onUpdateCount(), 0)
end)

T.test("rules: Decide is total over odd inputs (no info, no key, unknown kind, empty env, negative clock)", function()
  local h = plainWorld()
  local decide, settings, state = h.ns.Rules.Decide, h.ns.GetSettings(), h.ns.state
  T.eq({ decide(settings, nil, "zone", state, {}) }, { false, "no-info" })
  T.eq({ decide(settings, { key = "" }, "zone", state, {}) }, { false, "no-info" })
  T.eq({ decide(settings, { key = "n:A", zone = "A", subzone = "" }, "other", state, nil) }, { false, "no-info" })
  T.eq({ decide(settings, { key = "n:A", zone = "A", subzone = "" }, "zone", state, nil) }, { true, "ok" })
  state.lastShown["n:A"] = 100
  state.now = 50
  T.eq({ decide(settings, { key = "n:A", zone = "A", subzone = "" }, "zone", state, {}) }, { true, "ok" }, "a clock that went backwards never blocks")
end)

---------------------------------------------------------------------------
-- Options
---------------------------------------------------------------------------
T.test("options: open, close and re-open during the arrival tween leave alpha 1 and no OnUpdate behind", function()
  local h = P.world(T)
  h:advance(30)
  local options = h.ns.Options
  options.Open(); h:advance(0.05); options.Close(); h:advance(1)
  local window = options.Inspect().window
  T.near(window:GetAlpha(), 1, 1e-9)
  T.eq(window:IsShown(), false)
  options.Open(); h:advance(0.02)
  T.truthy(window:GetAlpha() < 1)
  h:advance(1)
  T.near(window:GetAlpha(), 1, 1e-9)
  T.eq(h:onUpdateCount(), 0)
  options.Toggle(); T.eq(options.IsOpen(), false)
  options.Toggle(); T.eq(options.IsOpen(), true)
end)

T.test("options: switching tabs during the underline glide, then hiding, lands on the active tab with no tween left", function()
  local h = P.world(T)
  h:advance(30)
  h.ns.Options.Open()
  h:advance(1)
  local parts = h.ns.Options.Inspect()
  for _, position in ipairs({ 3, 1, 2 }) do
    parts.tabs[position].scripts.OnClick(parts.tabs[position])
    h:advance(0.05)
  end
  h:advance(1)
  T.eq(parts.activeTab, 2)
  T.eq(parts.underlineLeft, 14 + 96 + 8)
  for index, page in ipairs(parts.pages) do T.eq(page.scroll:IsShown(), index == 2) end
  parts.tabs[3].scripts.OnClick(parts.tabs[3])
  h:advance(0.05)
  parts.window:Hide()
  T.eq(parts.underlineLeft, 14 + 192 + 8, "hiding mid-glide snaps to the active tab")
  h:advance(1)
  T.eq(h:onUpdateCount(), 0)
end)

T.test("options: a tooltip that is showing or pending when the window hides is gone and does not come back", function()
  local h = P.world(T)
  h:advance(30)
  h.ns.Options.Open()
  h:advance(1)
  local row = optionRow(h, "scale")
  row.frame.scripts.OnEnter(row.frame)
  h:advance(0.4)
  T.eq(h.env.GameTooltip:IsShown(), true)
  h.ns.Options.Close()
  T.eq(h.env.GameTooltip:IsShown(), false)

  h.ns.Options.Open()
  h:advance(1)
  row.frame.scripts.OnEnter(row.frame)
  h:advance(0.1)                     -- timer still pending
  h.ns.Options.Close()
  h:advance(1)
  T.eq(h.env.GameTooltip:IsShown(), false, "the pending tooltip timer found a newer token")
end)

T.test("options: both confirm buttons arm, disarm on timeout, on close and after performing, across Restore defaults", function()
  local h = P.world(T)
  h:advance(30)
  h.ns.Options.Open()
  h:advance(1)
  local parts = h.ns.Options.Inspect()
  local armed = "Click again to confirm"
  h.ns.Set("scale", 1.5)
  parts.restore.scripts.OnClick(parts.restore)
  T.eq(parts.restore.text:GetText(), armed)
  parts.restore.scripts.OnClick(parts.restore)
  T.eq(parts.restore.text:GetText(), "Restore defaults")
  T.eq(h.ns.Get("scale"), 1.0)
  parts.restore.scripts.OnClick(parts.restore)
  T.eq(parts.restore.text:GetText(), armed, "arms again from scratch")
  h:advance(5)
  T.eq(parts.restore.text:GetText(), "Restore defaults", "timed out")

  parts.restore.scripts.OnClick(parts.restore)
  h.ns.Options.Close()
  h.ns.Options.Open()
  h:advance(1)
  T.eq(parts.restore.text:GetText(), "Restore defaults", "closing disarmed it")
  parts.restore.scripts.OnClick(parts.restore)
  h:advance(3.9)
  parts.restore.scripts.OnClick(parts.restore)
  h:advance(0.5)
  T.eq(parts.restore.text:GetText(), "Restore defaults", "the old timer did not disarm a re-armed button early or late")

  h.ns.state.charVisited["n:Westfall"] = true
  local forget = optionRow(h, "forgetVisits") or nil
  for _, row in ipairs(parts.rows) do if row.kind == "button" and row.control ~= parts.restore and row.label:find("Forget") then forget = row end end
  forget.control.scripts.OnClick(forget.control)
  T.eq(h.ns.state.charVisited["n:Westfall"], true, "first click only arms")
  forget.control.scripts.OnClick(forget.control)
  T.eq(h.ns.state.charVisited["n:Westfall"], nil)
end)

T.test("options: the window follows Horizontal position until it is dragged, and a close forgets the drag", function()
  local h = P.world(T)
  h:advance(30)
  h.ns.Options.Open()
  h:advance(1)
  local parts = h.ns.Options.Inspect()
  local window = parts.window
  local function x() return window.points[1][4] end
  local startX = x()
  h.ns.Set("posX", -20)
  T.truthy(x() > 0 and startX < 0, "announcement moved left: the window moved right")
  window.scripts.OnDragStart(window)
  window.scripts.OnDragStop(window)
  local draggedX = x()
  h.ns.Set("posX", 20)
  T.eq(x(), draggedX, "dragged windows stay where the player put them")
  h.ns.RestoreDefaults()
  T.eq(x(), draggedX, "also across Restore defaults")
  window:Hide()
  h.ns.Options.Open()
  h:advance(1)
  T.eq(parts.dragged, false)
  T.eq(x(), startX)
end)

T.test("options: Escape (UISpecialFrames) closes the window, in combat too, and it opens again in combat", function()
  local h = P.world(T)
  h:advance(30)
  h.ns.Options.Open()
  h:advance(1)
  local listed = false
  for _, name in ipairs(h.env.UISpecialFrames) do if name == "ZonerSettingsFrame" then listed = true end end
  T.eq(listed, true)
  T.eq(#h.env.UISpecialFrames, 1, "listed once")
  h.combat = true; h:emit("PLAYER_REGEN_DISABLED")
  for _, name in ipairs(h.env.UISpecialFrames) do
    local frame = h.env[name]
    if frame and frame:IsShown() then frame:Hide() end
  end
  T.eq(h.ns.Options.IsOpen(), false)
  h.ns.Options.Open()
  T.eq(h.ns.Options.IsOpen(), true)
  h.ns.Options.Open()
  T.eq(#h.env.UISpecialFrames, 1)
end)

T.test("options: slider handlers survive NaN, infinities and absurd positions, ending inside the schema range", function()
  local h = P.world(T)
  h:advance(30)
  h.ns.Options.Open()
  h:advance(1)
  for _, key in ipairs({ "scale", "posX", "posY", "cooldown", "duration", "fadeIn", "fadeOut", "opacity", "textSize" }) do
    local row = optionRow(h, key)
    local spec = h.ns.schema[key]
    local factor = (key == "scale" or key == "opacity" or key == "textSize") and 100 or 1
    for _, value in ipairs({ 0 / 0, math.huge, -math.huge, 1e300, -1e300, 0 }) do
      row.control.scripts.OnValueChanged(row.control, value)
      local stored = h.ns.Get(key)
      T.truthy(stored >= spec.min and stored <= spec.max, key .. " stays in range")
      T.truthy(row.valueText:GetText() ~= nil)
    end
    T.truthy(factor >= 1)
  end
  h:advance(2)
  T.eq(#h.luaErrors, 0)
end)

T.test("options: the live preview waits out its debounce, once, and a toggle of the checkbox rows needs no preview limbo", function()
  local h = P.world(T)
  h:advance(30)
  h.ns.Options.Open()
  h:advance(1)
  local row = optionRow(h, "showDecor")
  row.frame.scripts.OnClick(row.frame)
  T.eq(optionRow(h, "showEmblem").disabled, true, "the dependent row is greyed")
  row.frame.scripts.OnClick(row.frame)
  T.eq(optionRow(h, "showEmblem").disabled, false)
  h:advance(0.7)
  T.eq(h.ns.Announcer.IsShowing(), true)
  h:advance(30)
  T.eq(h.ns.Announcer.IsShowing(), false)
  T.eq(#h.timers, 0)
end)

---------------------------------------------------------------------------
-- Slash
---------------------------------------------------------------------------
T.test("slash: every command, odd spacing and long arguments in uninitialised, disabled, combat and window-open states raise nothing", function()
  local commands = { "", "toggle", "preview", "minimal", "cinematic", "status", "reset", "reset confirm", "reset confirm", "help",
    "bogus", "  TOGGLE  ", "reset   confirm   extra", string.rep("x", 5000), "|cffff0000bad|r", "%s%d%", string.rep("a b ", 2000) }
  for _, state in ipairs({ "uninitialised", "disabled", "combat", "window" }) do
    local h = T.track(H.new())
    h:load()
    if state ~= "uninitialised" then h:boot(true); h:advance(2) end
    if state == "disabled" then h.ns.SetMode("disabled") end
    if state == "combat" then h.combat = true; h:emit("PLAYER_REGEN_DISABLED") end
    if state == "window" then h.ns.Options.Open() end
    for _, command in ipairs(commands) do
      T.eq(h:chat_command("/zoner " .. command), true)
      T.eq(h:chat_command("/zn " .. command), true)
      h:advance(0.5)
    end
    h:advance(30)
    T.eq(h.ns.Announcer.Inspect() == nil or h.ns.Announcer.IsShowing() == false, true, state)
  end
end)

T.test("slash: reset confirm twice forgets once, then reports an honest zero; an unknown word is echoed with pipes doubled", function()
  local h = P.world(T)
  h:advance(30)
  h:visit("Westfall")
  h.chat = {}
  h:chat_command("/zoner reset confirm")
  h:chat_command("/zoner reset confirm")
  T.truthy(h.chat[1]:find("Forgot 2 zones", 1, true), h.chat[1])
  T.truthy(h.chat[2]:find("Forgot 0 zones", 1, true), h.chat[2])
  h.chat = {}
  h:chat_command("/zoner |cffff0000red|r")
  T.truthy(h.chat[1]:find("||cffff0000red||r", 1, true), h.chat[1])
  h.chat = {}
  h:chat_command("/zoner reset")
  T.truthy(h.chat[1]:find("reset confirm", 1, true))
  T.eq(h.ns.state.charVisited["n:Westfall"], nil, "a bare reset forgot nothing further")
end)

T.test("slash: status stays well-formed when the client reports nothing, and with a zone name full of format characters", function()
  local h = P.world(T)
  h:advance(30)
  h.zone, h.pvp, h.levels, h.mapID = "100%s %d |n", nil, nil, nil
  h.chat = {}
  h:chat_command("/zoner status")
  T.eq(#h.chat, 2)
  T.truthy(h.chat[1]:find("100%s %d |n", 1, true), h.chat[1])
  h.zone = ""
  h.chat = {}
  h:chat_command("/zoner status")
  T.truthy(h.chat[1]:find("n/a", 1, true), h.chat[1])
end)

---------------------------------------------------------------------------
-- The native zone text hook, with Blizzard's real ZoneText.lua and FadingFrame.lua
---------------------------------------------------------------------------
local toasting = false

local function nativeWorld(opts)
  local h = T.track(H.new(opts))
  h.pvp = { "contested", false, nil } -- the model has no SetFormattedText for friendly/hostile labels
  local e = h.env
  for _, name in ipairs({ "ZoneTextString", "PVPInfoTextString", "SubZoneTextString", "PVPArenaTextString" }) do
    local onZoneFrame = name == "ZoneTextString" or name == "PVPInfoTextString"
    e[name] = (onZoneFrame and e.ZoneTextFrame or e.SubZoneTextFrame):CreateFontString(name, "ARTWORK")
  end
  toasting = false
  e.EventToastManagerFrame = { IsCurrentlyToasting = function() return toasting end }
  for _, path in ipairs({ BLIZZARD .. "Blizzard_FrameXMLUtil/FadingFrame.lua", BLIZZARD .. "Blizzard_FrameXML/Mainline/ZoneText.lua" }) do
    local chunk = assert(loadfile(path))
    setfenv(chunk, e)
    chunk()
  end
  e.ZoneText_OnLoad(e.ZoneTextFrame)
  e.SubZoneText_OnLoad(e.SubZoneTextFrame)
  e.ZoneTextFrame:SetScript("OnEvent", e.ZoneText_OnEvent)
  e.ZoneTextFrame:SetScript("OnUpdate", e.FadingFrame_OnUpdate)
  e.SubZoneTextFrame:SetScript("OnUpdate", e.FadingFrame_OnUpdate)
  h:load(); h:boot(true)
  h:advance(10)
  return h
end

local function bannersShown(h)
  return h.env.ZoneTextFrame:IsShown() == true, h.env.SubZoneTextFrame:IsShown() == true
end

T.test("native: Zoner enabled mid-banner lets the banner already on screen fade, and hides the next zone entry's", function()
  local h = nativeWorld()
  h.ns.SetMode("disabled")
  h:visit("Westfall", "Sentinel Hill")
  T.eq({ bannersShown(h) }, { true, true })
  h:setZone("Duskwood", "Raven Hill"); h:emit("ZONE_CHANGED_NEW_AREA")
  h.ns.SetMode("cinematic")
  h:advance(0.3)
  T.eq(h.ns.Announcer.IsShowing(), true)
  h:advance(10)
  T.eq({ bannersShown(h) }, { false, false }, "the banner that was already up faded out by itself")
  h:visit("Westfall", "Sentinel Hill")
  T.eq({ bannersShown(h) }, { false, false }, "and the next entry is hidden at once")
end)

T.test("native: while the game is toasting, Blizzard shows nothing and Zoner still draws its card", function()
  local h = nativeWorld()
  toasting = true
  h:visit("Westfall", "Sentinel Hill")
  T.eq({ bannersShown(h) }, { false, false })
  T.eq(h.ns.Announcer.IsShowing(), true)
  toasting = false
  h:advance(30)
  h:visit("Westfall", "Moonbrook", "ZONE_CHANGED")
  T.eq({ bannersShown(h) }, { false, true }, "a same-zone step with subzones off is Blizzard's again")
end)

T.test("native: an empty zone text leaves the subzone line to Blizzard, announces nothing, and recovers when text returns", function()
  local h = nativeWorld()
  local spy = P.spy(h)
  h:setZone("", "Goldshire"); h:emit("ZONE_CHANGED")
  T.eq({ bannersShown(h) }, { false, true })
  h:advance(2)
  T.eq(#spy.shows, 0)
  h:advance(20)
  h:visit("Westfall", "Sentinel Hill")
  T.eq(spy.shows[#spy.shows].zone, "Westfall")
  T.eq(#h.timers, 0)
end)

T.test("native: indoors events with a subzone change in the same zone keep Blizzard's subzone line", function()
  local h = nativeWorld()
  h:visit("Westfall", "Sentinel Hill")
  h:advance(30)
  h:visit("Westfall", "The Dagger Hills", "ZONE_CHANGED_INDOORS")
  T.eq({ bannersShown(h) }, { false, true })
  T.eq(h.ns.Announcer.IsShowing(), false)
end)

T.test("native: Hide raising on either banner, or GetZoneText raising, never reaches the error handler", function()
  local h = nativeWorld()
  h.env.ZoneTextFrame.Hide = function() error("zone hide failure") end
  h.env.SubZoneTextFrame.Hide = function() error("subzone hide failure") end
  h:visit("Westfall", "Sentinel Hill")
  T.eq({ bannersShown(h) }, { true, true }, "nothing could be hidden, nothing was raised")
  T.eq(#h.luaErrors, 0)

  local g = nativeWorld()
  g.env.GetZoneText = function() error("GetZoneText failure") end
  g.env.SubZoneTextFrame:Show()
  T.eq(g.env.SubZoneTextFrame:IsShown(), true, "an unreadable zone text means: do not hide")
  T.eq(#g.luaErrors, 0)
end)

T.test("native: when the first HookScript raises nothing is installed, the status says so and no banner is touched", function()
  local h = T.track(H.new())
  h.env.ZoneTextFrame.HookScript = function() error("HookScript refused") end
  h:load(); h:boot(true); h:advance(1)
  T.eq(h.ns.nativeHook, "unavailable")
  h.env.ZoneTextFrame:Show(); h.env.SubZoneTextFrame:Show()
  T.eq({ bannersShown(h) }, { true, true })
  h:visit("Westfall", "Sentinel Hill")
  T.eq(h.ns.Announcer.IsShowing(), true, "the add-on works without the hook")
end)

T.test("native: missing banner frames mean no hook, no error, and the card still plays", function()
  local h = T.track(H.new({ noNativeZoneText = true }))
  h:load(); h:boot(true); h:advance(1)
  T.eq(h.ns.nativeHook, "unavailable")
  h:visit("Westfall", "Sentinel Hill")
  T.eq(h.ns.Announcer.IsShowing(), true)
end)

T.finish("s96 adversarial state-sequence probes (T22)")
