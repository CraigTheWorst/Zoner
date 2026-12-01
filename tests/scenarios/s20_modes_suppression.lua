-- Scenario: display modes, manual disable/enable, suppression, subzones.
-- AUTOMATED (harness-only). Run: luajit tests/scenarios/s20_modes_suppression.lua
local T = dofile("tests/harness/check.lua")
local P = dofile("tests/harness/probe.lua")

local function zones(spy)
  local list = {}
  for _, payload in ipairs(spy.shows) do list[#list + 1] = payload.zone end
  return list
end

local function contains(list, wanted)
  for _, item in ipairs(list) do if item == wanted then return true end end
  return false
end

---------------------------------------------------------------------------
-- Cinematic and minimal
---------------------------------------------------------------------------
T.test("cinematic draws Welcome to, name, territory and level lines", function()
  local h = P.world(T)
  local texts = P.texts(h)
  T.truthy(contains(texts, "Welcome to") and contains(texts, "Elwynn Forest"))
  T.truthy(contains(texts, "Alliance Territory") and contains(texts, "Level 1–10"))
end)

T.test("minimal draws the name and territory only, no Welcome to", function()
  local h, spy = P.world(T)
  h.ns.SetMode("minimal"); h:advance(10); spy:clear()
  h:visit("Westfall")
  T.eq(spy.shows[1].mode, "minimal")
  local texts = P.texts(h)
  T.truthy(contains(texts, "Westfall") and contains(texts, "Alliance Territory"))
  T.falsy(contains(texts, "Welcome to"), "no welcome line in minimal")
end)

T.test("minimal is shorter than cinematic (timeline length)", function()
  local lengths = {}
  for _, mode in ipairs({ "cinematic", "minimal" }) do
    local h = P.world(T, { noBoot = true })
    h:boot()
    h.ns.SetMode(mode); h:advance(10)
    h:visit("Westfall")
    local started = h.now
    local frame = P.announcerFrame(h)
    while frame:IsShown() and h.now - started < 30 do h:advance(0.1) end
    lengths[mode] = h.now - started
  end
  T.truthy(lengths.minimal < lengths.cinematic, "minimal " .. lengths.minimal .. " < cinematic " .. lengths.cinematic)
end)

T.test("duration, fadeIn and fadeOut settings change the announcement length", function()
  local function runtime(duration)
    local h = P.world(T)
    h.ns.Set("duration", duration); h.ns.Set("cooldown", 0); h:advance(10)
    h:visit("Westfall")
    local started = h.now
    while P.announcerFrame(h):IsShown() and h.now - started < 60 do h:advance(0.1) end
    return h.now - started
  end
  local short, long = runtime(1.5), runtime(8)
  T.near(long - short, 6.5, 0.4, "hold time difference shows up in the total")
end)

---------------------------------------------------------------------------
-- Manual disable / enable
---------------------------------------------------------------------------
T.test("mode disabled: nothing announces, reason is disabled", function()
  local h, spy = P.world(T)
  h.ns.SetMode("disabled"); spy:clear()
  h:visit("Westfall")
  T.eq(#spy.shows, 0)
  T.eq(spy:lastReason(), "disabled")
end)

T.test("disabling mid-announcement hides it at once and leaves no OnUpdate", function()
  local h, spy = P.world(T)
  h:advance(1)
  T.truthy(P.announcerFrame(h):IsShown())
  h.ns.SetMode("disabled")
  T.falsy(P.announcerFrame(h):IsShown())
  T.eq(spy.hides[#spy.hides], true, "Hide(true), instant")
  h:idle()
end)

-- MOD reconciliation (fix wave 6, adversarial finding F-02): disabling no longer cancels the pending evaluation
-- (it keeps settledZone honest, so re-enabling inside the debounce still announces the zone and the next subzone
-- step is not misclassified). The INTENT of this test is unchanged: after disabling, no card is ever drawn.
T.test("disabling inside the debounce never draws a card (the evaluation, if it runs, says disabled)", function()
  local h, spy = P.world(T)
  spy:clear()
  h:setZone("Westfall"); h:emit("ZONE_CHANGED_NEW_AREA")
  h.ns.SetMode("disabled")
  h:advance(1)
  T.eq(#spy.shows, 0, "no card while disabled")
  T.truthy(#spy.decides == 0 or spy:lastReason() == "disabled", "any decision taken says disabled")
  h:idle()
end)

T.test("toggle via ns.ToggleEnabled round-trips through lastActiveMode", function()
  local h = P.world(T)
  h.ns.SetMode("minimal")
  T.eq(h.ns.ToggleEnabled(), "disabled")
  T.eq(h.ns.Get("lastActiveMode"), "minimal")
  T.eq(h.ns.ToggleEnabled(), "minimal")
  h.ns.SetMode("cinematic")
  h.ns.ToggleEnabled()
  T.eq(h.ns.ToggleEnabled(), "cinematic")
end)

T.test("slash paths: toggle, minimal, cinematic keep lastActiveMode", function()
  local h = P.world(T)
  T.truthy(h:chat_command("/zoner minimal"))
  T.eq(h.ns.Get("mode"), "minimal")
  h:chat_command("/zoner toggle")
  T.eq(h.ns.Get("mode"), "disabled")
  T.truthy(h:chatText():find("Announcements off", 1, true))
  h:chat_command("/zoner toggle")
  T.eq(h.ns.Get("mode"), "minimal", "restored to the last ACTIVE mode, not the default")
  h:chat_command("/zoner cinematic")
  h:chat_command("/zn toggle"); h:chat_command("/zn toggle")
  T.eq(h.ns.Get("mode"), "cinematic")
end)

T.test("mode set directly to disabled then enabled through Set restores the right mode", function()
  local h = P.world(T)
  h.ns.Set("mode", "minimal"); h.ns.Set("mode", "disabled")
  T.eq(h.ns.Get("lastActiveMode"), "minimal")
  h.ns.Set("mode", h.ns.Get("lastActiveMode"))
  T.eq(h.ns.Get("mode"), "minimal")
end)

T.test("lastActiveMode survives a save/reload and toggle uses it", function()
  local h = P.world(T)
  h.ns.SetMode("minimal"); h.ns.SetMode("disabled")
  local fresh = T.track(h:relaunch())
  fresh:load(); fresh:boot()
  T.eq(fresh.ns.Get("mode"), "disabled")
  T.eq(fresh.ns.ToggleEnabled(), "minimal")
end)

T.test("a disabled-at-login add-on stays silent and re-enabling needs no reload", function()
  local h, spy = P.world(T, { noBoot = true, account = { schema = 1, settings = { mode = "disabled" } } })
  h:boot()
  T.eq(#spy.shows, 0)
  h.ns.ToggleEnabled()
  h:visit("Westfall")
  T.eq(zones(spy), { "Westfall" })
end)

---------------------------------------------------------------------------
-- Suppression, one type at a time and combined
---------------------------------------------------------------------------
local SUPPRESSION = {
  { name = "combat", setting = "suppressCombat", reason = "combat", arm = function(h) h.combat = true end },
  { name = "combat via UnitAffectingCombat", setting = "suppressCombat", reason = "combat", arm = function(h) h.affecting = true end },
  { name = "raid", setting = "suppressRaid", reason = "raid", arm = function(h) h.instance = "raid" end },
  { name = "dungeon", setting = "suppressDungeon", reason = "dungeon", arm = function(h) h.instance = "party" end },
  { name = "battleground via C_PvP.IsBattleground", setting = "suppressBattleground", reason = "battleground", arm = function(h) h.battleground = true end },
  { name = "battleground via instance type pvp", setting = "suppressBattleground", reason = "battleground", arm = function(h) h.instance = "pvp" end },
  { name = "arena via C_PvP.IsArena", setting = "suppressArena", reason = "arena", arm = function(h) h.arena = true end },
  { name = "arena via instance type arena", setting = "suppressArena", reason = "arena", arm = function(h) h.instance = "arena" end },
}

for _, case in ipairs(SUPPRESSION) do
  T.test("suppression " .. case.name .. ": on blocks, off allows", function()
    for _, enabled in ipairs({ true, false }) do
      local h, spy = P.world(T)
      h.ns.Set("cooldown", 0); h.ns.Set(case.setting, enabled)
      case.arm(h); spy:clear()
      h:visit("Westfall")
      if enabled then
        T.eq(#spy.shows, 0, case.name .. " suppressed")
        T.eq(spy:lastReason(), case.reason)
      else
        T.eq(zones(spy), { "Westfall" }, case.name .. " allowed when the toggle is off")
      end
    end
  end)
end

T.test("each suppression toggle is independent of the others", function()
  local h, spy = P.world(T)
  h.ns.Set("cooldown", 0)
  h.ns.Set("suppressRaid", false)
  h.instance = "raid"; h.combat = false
  spy:clear(); h:visit("Westfall")
  T.eq(zones(spy), { "Westfall" }, "raid off, combat toggle irrelevant")
  h.ns.Set("suppressDungeon", true); h.instance = "party"
  spy:clear(); h:visit("Duskwood")
  T.eq(spy:lastReason(), "dungeon")
  h.instance = "raid"
  spy:clear(); h:visit("Redridge Mountains")
  T.eq(zones(spy), { "Redridge Mountains" }, "dungeon on does not block a raid when raid is off")
end)

T.test("combined suppression reports the first rule in contract order", function()
  local h, spy = P.world(T)
  h.ns.Set("cooldown", 0); h.ns.Set("suppressDungeon", true)
  h.combat, h.instance, h.battleground, h.arena = true, "raid", true, true
  spy:clear(); h:visit("Westfall")
  T.eq(spy:lastReason(), "combat")
  h.combat = false
  spy:clear(); h:visit("Duskwood")
  T.eq(spy:lastReason(), "raid")
  h.instance = "none"
  spy:clear(); h:visit("Redridge Mountains")
  T.eq(spy:lastReason(), "battleground")
  h.battleground = false
  spy:clear(); h:visit("Stranglethorn Vale")
  T.eq(spy:lastReason(), "arena")
  h.arena = false
  spy:clear(); h:visit("Loch Modan")
  T.eq(spy:lastReason(), "ok")
end)

T.test("unknown instance types (scenario, neutral) are not suppressed", function()
  local h, spy = P.world(T)
  h.ns.Set("cooldown", 0); spy:clear()
  h.instance = "scenario"; h:visit("Westfall")
  h.instance = "something-new"; h:visit("Duskwood")
  T.eq(zones(spy), { "Westfall", "Duskwood" })
end)

T.test("no backlog: a suppressed arrival is dropped and nothing replays when suppression ends", function()
  local h, spy = P.world(T)
  h.ns.Set("cooldown", 0); spy:clear()
  h.combat = true
  h:visit("Westfall")
  h:visit("Duskwood")
  T.eq(#spy.shows, 0)
  h.combat = false
  h:emit("PLAYER_REGEN_ENABLED")
  h:advance(120)
  T.eq(#spy.shows, 0, "nothing replayed")
  T.eq(#h.timers, 0, "nothing queued")
  h:visit("Redridge Mountains")
  T.eq(zones(spy), { "Redridge Mountains" }, "only the new arrival announces")
end)

T.test("no backlog for instance suppression either", function()
  local h, spy = P.world(T)
  spy:clear()
  h.instance = "raid"; h:visit("Molten Core")
  h.instance = "none"; h:advance(200)
  T.eq(#spy.shows, 0)
end)

T.test("entering combat hides an announcement in flight (Hide(false)), only when combat suppression is on", function()
  local h, spy = P.world(T)
  h:advance(1); spy:clear()
  h:emit("PLAYER_REGEN_DISABLED")
  T.eq(spy.hides, { false })
  h:advance(5)
  T.falsy(P.announcerFrame(h):IsShown(), "faded out")
  h:idle()

  local h2, spy2 = P.world(T)
  h2.ns.Set("suppressCombat", false); h2:advance(1); spy2:clear()
  h2:emit("PLAYER_REGEN_DISABLED")
  T.eq(#spy2.hides, 0)
end)

T.test("a suppressed visit does not burn the first-visit record", function()
  local h, spy = P.world(T)
  h.ns.Set("frequency", "character"); h.ns.Set("cooldown", 0); spy:clear()
  h.combat = true; h:visit("Westfall")
  T.falsy(h.env.ZonerCharDB.visited["n:Westfall"])
  h.combat = false; h:visit("Duskwood"); h:visit("Westfall")
  T.eq(zones(spy), { "Duskwood", "Westfall" })
end)

---------------------------------------------------------------------------
-- Subzones
---------------------------------------------------------------------------
T.test("subzones off by default: a subzone change is evaluated but not shown", function()
  local h, spy = P.world(T)
  spy:clear()
  h:visit("Elwynn Forest", "Goldshire", "ZONE_CHANGED")
  T.eq(#spy.shows, 0)
  T.eq(spy:lastReason(), "subzones-off")
end)

T.test("subzones on: a subzone change shows the subzone name, once, with its own history", function()
  local h, spy = P.world(T)
  h.ns.Set("subzones", true); h.ns.Set("cooldown", 0); spy:clear()
  h:visit("Elwynn Forest", "Goldshire", "ZONE_CHANGED")
  T.eq(#spy.shows, 1)
  T.eq(spy.shows[1].kind, "subzone"); T.eq(spy.shows[1].subzone, "Goldshire")
  h:advance(1)
  T.truthy(P.hasText(h, "Goldshire"), "the subzone name is the drawn name (after the cross-fade dip)")
  h:visit("Elwynn Forest", "Goldshire", "ZONE_CHANGED_INDOORS")
  T.eq(#spy.shows, 1, "same subzone again is no change")
  h:visit("Elwynn Forest", "")
  T.eq(#spy.shows, 1, "leaving into the open does not announce an empty subzone")
  T.truthy(h.env.ZonerCharDB.visited["n:Elwynn Forest/Goldshire"])
end)

T.test("subzones respect frequency and cooldown on their own keys", function()
  local h, spy = P.world(T)
  h.ns.Set("subzones", true); spy:clear()
  -- MOD-approved timing adjustment: visit state is committed when the announcement starts (onStart), T19
  h:visit("Elwynn Forest", "Goldshire", "ZONE_CHANGED"); h:advance(0.5)
  h:visit("Elwynn Forest", "Northshire Valley", "ZONE_CHANGED"); h:advance(0.5)
  h:visit("Elwynn Forest", "Goldshire", "ZONE_CHANGED"); h:advance(0.5)
  T.eq(#spy.shows, 2)
  T.eq(spy:lastReason(), "cooldown")
end)

T.test("a subzone entered together with a new zone announces the zone only", function()
  local h, spy = P.world(T)
  h.ns.Set("subzones", true); spy:clear()
  h:visit("Westfall", "Sentinel Hill")
  T.eq(#spy.shows, 1); T.eq(spy.shows[1].kind, "zone")
end)

T.finish("s20 modes and suppression")
