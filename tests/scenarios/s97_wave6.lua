-- Scenario: fix wave 6 regression tests (task T24). One group per finding of an internal review record
-- (F-01..F-10), plus the preview-after-close observation and the audit N2 comment. The scripts in
-- tests/repro/adversarial/ stay in place; each of them exits 0 since this wave.
-- AUTOMATED (harness-only). Run: luajit tests/scenarios/s97_wave6.lua
local T = dofile("tests/harness/check.lua")
local P = dofile("tests/harness/probe.lua")
local H = dofile("tests/harness/client.lua")

local function drawnName(h) return h.ns.Announcer.Inspect().parts.name.obj:GetText() end

local function readFile(path)
  local file = assert(io.open(path, "r"))
  local text = file:read("*a")
  file:close()
  return text
end

local function optionRow(h, key)
  for _, row in ipairs(h.ns.Options.Inspect().rows) do
    if row.key == key then return row end
  end
end

---------------------------------------------------------------------------
-- F-01: a queued card for a zone the player has left does not play
---------------------------------------------------------------------------
T.test("F-01: Westfall, into Duskwood, back to Westfall inside the dip: no Duskwood card, Duskwood not visited", function()
  local h = P.world(T)
  h:advance(30)
  h:visit("Westfall")
  h:setZone("Duskwood"); h:emit("ZONE_CHANGED_NEW_AREA"); h:advance(0.2)
  h:setZone("Westfall"); h:emit("ZONE_CHANGED_NEW_AREA"); h:advance(0.25)
  T.eq(h.ns.Events.GetLastDecision().reason, "cooldown", "the return was dropped by Rules")
  h:advance(0.5)
  T.truthy(drawnName(h) ~= "Duskwood", "the card for the zone the player left is gone")
  T.eq(h.ns.state.charVisited["n:Duskwood"], nil, "Duskwood was never on screen")
  h:advance(30)
  T.eq(h.ns.Announcer.IsShowing(), false)
end)

T.test("F-01: a same-zone subzone event that Rules drops (subzones off) keeps the queued zone card", function()
  local h = P.world(T)
  h:advance(30)
  h:visit("Westfall")
  h:setZone("Duskwood"); h:emit("ZONE_CHANGED_NEW_AREA"); h:advance(0.2)
  h:setZone("Duskwood", "Raven Hill"); h:emit("ZONE_CHANGED"); h:advance(0.2)
  h:advance(0.5)
  T.eq(drawnName(h), "Duskwood", "the zone card the player is still in plays")
  T.eq(h.ns.state.charVisited["n:Duskwood"], true)
end)

T.test("F-01: DropQueued keeps the card that is on screen and does nothing when nothing is queued", function()
  local h = P.world(T)
  h:advance(30)
  local announcer = h.ns.Announcer
  announcer.DropQueued("Anywhere")
  announcer.Show(h.ns.MakePayload({ zone = "First", subzone = "" }, "zone", false))
  announcer.DropQueued("Anywhere")
  T.eq(drawnName(h), "First")
  T.eq(announcer.IsShowing(), true)
  announcer.Show(h.ns.MakePayload({ zone = "Second", subzone = "" }, "zone", false))
  announcer.DropQueued("Second")
  h:advance(0.4)
  T.eq(drawnName(h), "Second", "queued card for the named zone survives")
end)

---------------------------------------------------------------------------
-- F-02: toggling off and on inside the debounce still announces the zone
---------------------------------------------------------------------------
T.test("F-02: off and on inside the 0.2 s debounce still announces the zone", function()
  local h = P.world(T)
  h:advance(30)
  h:setZone("Westfall"); h:emit("ZONE_CHANGED_NEW_AREA")
  h.ns.SetMode("disabled"); h.ns.SetMode("cinematic")
  h:advance(2)
  T.truthy(P.hasText(h, "Westfall"), "Westfall was entered while Zoner was on before and after the toggle")
end)

T.test("F-02: the next subzone step after such a toggle is a subzone entry, not a zone entry", function()
  local h = P.world(T)
  h.ns.Set("subzones", true)
  h:advance(30)
  h:setZone("Westfall"); h:emit("ZONE_CHANGED_NEW_AREA")
  h.ns.SetMode("disabled"); h.ns.SetMode("cinematic")
  h:advance(2)
  h:setZone("Westfall", "Sentinel Hill"); h:emit("ZONE_CHANGED"); h:advance(0.3)
  T.eq(h.ns.Events.GetLastDecision().kind, "subzone")
end)

T.test("F-02: switching off still clears the screen at once and the evaluation that follows is dropped as disabled", function()
  local h, spy = P.world(T)
  h:advance(30)
  h:visit("Westfall")
  T.eq(h.ns.Announcer.IsShowing(), true)
  h:setZone("Duskwood"); h:emit("ZONE_CHANGED_NEW_AREA")
  h.ns.SetMode("disabled")
  T.eq(h.ns.Announcer.IsShowing(), false, "Hide(true) ran")
  spy:clear()
  h:advance(1)
  T.eq(spy:lastReason(), "disabled")
  T.eq(h.ns.Announcer.IsShowing(), false)
  T.eq(h.ns.state.charVisited["n:Duskwood"], nil)
end)

T.test("F-02: PLAYER_LEAVING_WORLD still cancels the pending evaluation", function()
  local h, spy = P.world(T)
  h:advance(30)
  spy:clear()
  h:setZone("Westfall"); h:emit("ZONE_CHANGED_NEW_AREA")
  h:emit("PLAYER_LEAVING_WORLD")
  h:advance(1)
  T.eq(#spy.decides, 0)
end)

---------------------------------------------------------------------------
-- F-03: a preview never replaces a queued real card
---------------------------------------------------------------------------
T.test("F-03: a preview inside the dip leaves the zone visited and the cooldown started", function()
  local h = P.world(T)
  h.ns.Set("frequency", "character")
  h:advance(1)
  h:visit("Westfall")
  h.ns.Preview(true)
  h:advance(1)
  T.eq(drawnName(h), "Westfall")
  T.eq(h.ns.state.charVisited["n:Westfall"], true, "visit committed with frequency character")
  T.truthy(h.ns.state.lastShown["n:Westfall"] ~= nil, "cooldown started")
end)

T.test("F-03: Show answers false for a preview while a real card is queued, true for a real one", function()
  local h = P.world(T)
  h:advance(30)
  local announcer = h.ns.Announcer
  announcer.Show(h.ns.MakePayload({ zone = "First", subzone = "" }, "zone", false))
  announcer.Show(h.ns.MakePayload({ zone = "Real", subzone = "" }, "zone", false))
  T.eq(announcer.Show(h.ns.MakePayload({ zone = "Sample", subzone = "" }, "zone", true)), false)
  T.eq(announcer.Show(h.ns.MakePayload({ zone = "Real two", subzone = "" }, "zone", false)), true)
  h:advance(0.4)
  T.eq(drawnName(h), "Real two")
end)

T.test("F-03: a preview over a playing real card still dips it and plays, and a later preview replaces a queued preview", function()
  local h = P.world(T)
  h:advance(30)
  local announcer = h.ns.Announcer
  announcer.Show(h.ns.MakePayload({ zone = "Real", subzone = "" }, "zone", false))
  T.eq(announcer.Show(h.ns.MakePayload({ zone = "Sample one", subzone = "" }, "zone", true)), true)
  T.eq(announcer.Show(h.ns.MakePayload({ zone = "Sample two", subzone = "" }, "zone", true)), true)
  h:advance(0.4)
  T.eq(drawnName(h), "Sample two")
end)

---------------------------------------------------------------------------
-- F-04: the native hooks are installed as a pair or not at all
---------------------------------------------------------------------------
T.test("F-04: a second HookScript that raises leaves nothing hidden and the status unavailable", function()
  local h = T.track(H.new())
  h.env.SubZoneTextFrame.HookScript = function() error("HookScript refused") end
  h:load(); h:boot(true); h:advance(1)
  h.env.ZoneTextFrame:Show()
  T.eq(h.ns.nativeHook, "unavailable")
  T.eq(h.env.ZoneTextFrame:IsShown(), true, "Blizzard's zone banner is left alone")
  h.env.SubZoneTextFrame:Show()
  T.eq(h.env.SubZoneTextFrame:IsShown(), true)
  h:advance(30)
  h:visit("Westfall")
  T.eq(h.ns.Announcer.IsShowing(), true, "the card still plays")
end)

T.test("F-04: both hooks installed: status ok and the zone banner is hidden", function()
  local h = T.track(H.new())
  h:load(); h:boot(true); h:advance(1)
  h.env.ZoneTextFrame:Show()
  T.eq(h.ns.nativeHook, "ok")
  T.eq(h.env.ZoneTextFrame:IsShown(), false)
end)

---------------------------------------------------------------------------
-- F-05: the mode in force when the card starts draws it
---------------------------------------------------------------------------
T.test("F-05: /zoner minimal inside the dip plays the queued card minimal", function()
  local h = P.world(T)
  h:advance(1)
  h:visit("Westfall")
  h.ns.SetMode("minimal")
  h:advance(0.4)
  T.eq(h.ns.Announcer.Inspect().elements.welcome.active, false)
  T.eq(drawnName(h), "Westfall")
end)

T.test("F-05: cinematic inside the dip plays the queued card cinematic", function()
  local h = P.world(T)
  h.ns.SetMode("minimal")
  h:advance(1)
  h:visit("Westfall")
  h.ns.SetMode("cinematic")
  h:advance(0.4)
  T.eq(h.ns.Announcer.Inspect().elements.welcome.active, true)
end)

T.test("F-05: disabled inside the dip uses the last active mode, and a mode change while a card plays does not redraw it", function()
  local h = P.world(T)
  T.eq(h.ns.EffectiveMode(), "cinematic")
  h.ns.SetMode("minimal"); h.ns.SetMode("disabled")
  T.eq(h.ns.EffectiveMode(), "minimal")
  h.ns.SetMode("cinematic")
  h:advance(30)
  h.ns.Announcer.Show(h.ns.MakePayload({ zone = "Westfall", subzone = "" }, "zone", false))
  T.eq(h.ns.Announcer.Inspect().elements.welcome.active, true)
  h.ns.SetMode("minimal")
  h.ns.Set("scale", 1.2) -- relayout of the card on screen
  T.eq(h.ns.Announcer.Inspect().elements.welcome.active, true, "the card that is playing keeps its look")
end)

---------------------------------------------------------------------------
-- F-06: a bad number behind ns.Set cannot raise inside Show
---------------------------------------------------------------------------
T.test("F-06: NaN written into any live number does not raise in Show or Relayout", function()
  local keys = { "fadeIn", "duration", "fadeOut", "opacity", "scale", "textSize", "posX", "posY" }
  for _, key in ipairs(keys) do
    local h = T.track(H.new())
    h:load(); h:boot(true); h:advance(2)
    h.ns.db.settings[key] = 0 / 0
    local ok, err = pcall(h.ns.Announcer.Show, h.ns.MakePayload({ zone = "Westfall", subzone = "" }, "zone", false))
    T.truthy(ok, key .. ": Show raised " .. tostring(err))
    local relaid, relayErr = pcall(h.ns.Announcer.Relayout)
    T.truthy(relaid, key .. ": Relayout raised " .. tostring(relayErr))
    h:advance(10)
  end
end)

T.test("F-06: a wrong type or an out-of-range live number is replaced by the default or clamped", function()
  local h = T.track(H.new())
  h:load(); h:boot(true); h:advance(10)
  h.ns.db.settings.fadeIn = "slow"
  h.ns.db.settings.scale = 99
  T.truthy(pcall(h.ns.Announcer.Show, h.ns.MakePayload({ zone = "Westfall", subzone = "" }, "zone", false)))
  h:advance(10)
  T.eq(h.ns.Announcer.IsShowing(), false)
end)

---------------------------------------------------------------------------
-- F-07: nested events reach every listener in the order the values were stored
---------------------------------------------------------------------------
T.test("F-07: a listener that sets the same key again leaves later listeners on the stored value", function()
  local h = T.track(H.new())
  h:load(); h:boot(true)
  local ns, seen = h.ns, {}
  ns.RegisterCallback("SETTING_CHANGED", function(key, value) if key == "scale" and value == 1.5 then ns.Set("scale", 0.7) end end)
  ns.RegisterCallback("SETTING_CHANGED", function(key, value) if key == "scale" then seen[#seen + 1] = value end end)
  ns.Set("scale", 1.5)
  T.eq(seen, { 1.5, 0.7 })
  T.eq(ns.Get("scale"), 0.7)
end)

T.test("F-07: a failing listener goes to the error handler, later listeners and nested events still run, delivery recovers", function()
  local h = T.track(H.new())
  h:load(); h:boot(true)
  local ns, seen = h.ns, {}
  ns.RegisterCallback("SETTING_CHANGED", function(key, value)
    if key == "textSize" and value == 1.2 then
      ns.Set("textSize", 1.1)
      error("listener failed")
    end
  end)
  ns.RegisterCallback("SETTING_CHANGED", function(key, value) if key == "textSize" then seen[#seen + 1] = value end end)
  ns.Set("textSize", 1.2)
  T.eq(seen, { 1.2, 1.1 })
  T.eq(#h.luaErrors, 1)
  h.luaErrors = {}
  ns.Set("textSize", 1.3)
  T.eq(seen, { 1.2, 1.1, 1.3 }, "delivery works again after a failure")
end)

T.test("F-07: events with several arguments and nil holes arrive intact, and Fire from outside a listener is still synchronous", function()
  local h = T.track(H.new())
  h:load(); h:boot(true)
  local got
  h.ns.RegisterCallback("WAVE6_PROBE", function(...) got = { n = select("#", ...), ... } end)
  h.ns:Fire("WAVE6_PROBE", "a", nil, "c")
  T.eq(got.n, 3)
  T.eq(got[1], "a")
  T.eq(got[3], "c")
end)

---------------------------------------------------------------------------
-- F-08: slash commands before the saved variables exist
---------------------------------------------------------------------------
T.test("F-08: every command except help prints one not-ready line and changes nothing", function()
  for _, command in ipairs({ "", "toggle", "preview", "minimal", "cinematic", "status", "reset", "reset confirm", "nonsense" }) do
    local h = T.track(H.new())
    h:load()
    h:chat_command("/zoner " .. command)
    T.eq(#h.chat, 1, "one line for '" .. command .. "'")
    T.truthy(h.chat[1]:find("Zoner is not ready yet.", 1, true), "text for '" .. command .. "'")
    T.eq(h.ns.Get("mode"), "cinematic")
    T.falsy(h.ns.Options and h.ns.Options.IsOpen(), "no window for '" .. command .. "'")
  end
end)

T.test("F-08: help works before init, and everything works after it", function()
  local h = T.track(H.new())
  h:load()
  h:chat_command("/zoner help")
  T.eq(#h.chat, 8)
  h:boot(true)
  h.chat = {}
  h:chat_command("/zoner minimal")
  T.truthy(h:chatText():find("Minimal mode.", 1, true))
  T.eq(h.ns.Get("mode"), "minimal")
end)

---------------------------------------------------------------------------
-- F-09: the contract says payloads are not changed after Show and names the seams
---------------------------------------------------------------------------
T.test("F-09: CONTRACT states the payload rule and lists the test and tooling seams, which exist", function()
  local contract = readFile("docs/CONTRACT.md")
  T.truthy(contract:find("is copied by Show", 1, true), "payload sentence")
  for _, seam in ipairs({ "Announcer.IsShowing", "Announcer.Inspect", "Options.Toggle", "Options.IsOpen", "Options.Inspect" }) do
    T.truthy(contract:find(seam, 1, true), seam .. " listed")
  end
  local h = T.track(H.new())
  h:load(); h:boot(true)
  for _, name in ipairs({ "IsShowing", "Inspect", "DropQueued" }) do T.eq(type(h.ns.Announcer[name]), "function", name) end
  for _, name in ipairs({ "Toggle", "IsOpen", "Inspect", "Resnap" }) do T.eq(type(h.ns.Options[name]), "function", name) end
end)

T.test("F-09: a payload mutated after Show does not change what is drawn", function()
  local h = P.world(T)
  h:advance(30)
  local announcer = h.ns.Announcer
  announcer.Show(h.ns.MakePayload({ zone = "First", subzone = "" }, "zone", true))
  local queued = h.ns.MakePayload({ zone = "Second", subzone = "" }, "zone", true)
  announcer.Show(queued)
  queued.zone = "Mutated"
  h:advance(0.3)
  T.eq(drawnName(h), "Second")
end)

T.test("F-09: onStart runs once on the copied payload, and DropQueued works on the copy", function()
  local h = P.world(T)
  h:advance(30)
  local announcer = h.ns.Announcer
  local started = 0
  announcer.Show(h.ns.MakePayload({ zone = "First", subzone = "" }, "zone", true))
  local queued = h.ns.MakePayload({ zone = "Second", subzone = "" }, "zone", true)
  queued.onStart = function() started = started + 1 end
  announcer.Show(queued)
  announcer.DropQueued("Second")
  h:advance(0.3)
  T.eq(drawnName(h), "Second")
  T.eq(started, 1)
  announcer.Show(h.ns.MakePayload({ zone = "Third", subzone = "" }, "zone", true))
  announcer.DropQueued("Elsewhere")
  h:advance(3)
  T.eq(started, 1)
end)

---------------------------------------------------------------------------
-- F-10: the settings window re-snaps its borders when the screen scale changes
---------------------------------------------------------------------------
T.test("F-10: border width in UI units follows a UI scale change while the window is open", function()
  local h = P.world(T)
  h:advance(30)
  h.ns.Options.Open()
  h:advance(1)
  local window = h.ns.Options.Inspect().window
  local function borderWidth()
    for _, object in ipairs(h.objects) do
      if object.kind == "Texture" and object.parent == window and object.width and object.width > 0 and object.width < 3 then
        return object.width
      end
    end
  end
  for _, event in ipairs({ "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" }) do
    h:setScreen(1920, 1080, 0.6)
    h:emit(event)
    h:advance(0.1)
    T.near(borderWidth(), (768 / 1080) / window:GetEffectiveScale(), 1e-6, event .. " at 0.6")
    h:setScreen(2560, 1440, 1.0)
    h:emit(event)
    h:advance(0.1)
    T.near(borderWidth(), (768 / 1440) / window:GetEffectiveScale(), 1e-6, event .. " at 1.0")
  end
end)

T.test("F-10: Resnap before the window was ever built does nothing and does not raise", function()
  local h = P.world(T)
  T.eq(h.ns.Options.Inspect(), nil)
  h:emit("UI_SCALE_CHANGED")
  T.truthy(pcall(h.ns.Options.Resnap))
end)

---------------------------------------------------------------------------
-- Extra 1: the debounced live preview does not outlive the settings window
---------------------------------------------------------------------------
T.test("EXTRA 1: a preview waiting out its debounce is cancelled when the window closes", function()
  local h, spy = P.world(T)
  h:advance(30)
  h.ns.Options.Open()
  h:advance(1)
  local row = optionRow(h, "showDecor")
  spy:clear()
  row.frame.scripts.OnClick(row.frame)
  h.ns.Options.Close()
  h:advance(2)
  T.eq(#spy.shows, 0, "no card handed over after close")
  T.eq(h.ns.Announcer.IsShowing(), false)
end)

T.test("EXTRA 1: with the window kept open the same change still previews once", function()
  local h, spy = P.world(T)
  h:advance(30)
  h.ns.Options.Open()
  h:advance(1)
  local row = optionRow(h, "showDecor")
  spy:clear()
  row.frame.scripts.OnClick(row.frame)
  h:advance(2)
  T.eq(#spy.shows, 1)
end)

---------------------------------------------------------------------------
-- Extra 2: audit N2, the comment in Options.lua does not name the reference add-on
---------------------------------------------------------------------------
T.test("EXTRA 2: no add-on file names Baggler, comments included", function()
  for _, file in ipairs({ "Options", "Announcer", "Events", "Core", "Slash", "Locale", "Design", "Rules", "Zone" }) do
    T.falsy(readFile("addon/Zoner/" .. file .. ".lua"):lower():find("baggler", 1, true), file .. ".lua")
  end
end)

T.finish("s97 fix wave 6 (T24)")
