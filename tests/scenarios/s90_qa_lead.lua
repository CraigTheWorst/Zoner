-- Independent QA lead boundary checks. AUTOMATED, model-only; no addon edits.
local T = dofile("tests/harness/check.lua")
local P = dofile("tests/harness/probe.lua")
local H = dofile("tests/harness/client.lua")

T.test("QA: assertion helpers reject type collisions and NaN", function()
  T.raises(function() T.eq(false, "false") end)
  T.raises(function() T.eq({ [1] = true }, { ["1"] = true }) end)
  T.raises(function() T.near(0/0, 1) end)
end)

T.test("QA: exact global whitelist rejects prefixed leaks", function()
  local h = H.new()
  h.env.SLASH_INTRUDER1 = "/intruder"
  h.env.ZonerFontUnexpected = {}
  T.eq(h:leaks(), { "SLASH_INTRUDER1", "ZonerFontUnexpected" })
end)

T.test("QA: gradient and texture arguments cannot silently disappear", function()
  local h = H.new()
  local texture = h.env.CreateFrame("Frame"):CreateTexture()
  local colour = h.env.CreateColor(1, 1, 1, 1)
  T.raises(function() texture:SetGradient("VERTICAL", colour, nil) end)
  T.raises(function() texture:SetGradient("VERTICAL", nil, colour) end)
  T.raises(function() texture:SetTexCoord(0, 1, 0/0, 1) end)
  T.raises(function() texture:SetTexCoord(0, 1, 0) end)
  texture:SetTexCoord(1, 0, 0, 1)
  T.eq(texture.texCoord, { 1, 0, 0, 1 })
end)

T.test("QA: 60 events in 0.1 seconds evaluate only the last zone", function()
  local h, spy = P.world(T)
  spy:clear()
  for i = 1, 60 do
    h:setZone("Burst " .. i); h:emit("ZONE_CHANGED_NEW_AREA"); h:advance(0.1/60)
  end
  T.eq(#spy.decides, 0)
  h:advance(0.21)
  T.eq(#spy.decides, 1); T.eq(#spy.shows, 1)
  T.eq(spy.shows[1].zone, "Burst 60")
end)

T.test("QA: subzone flapping back to the settled name is silent", function()
  local h, spy = P.world(T)
  h.ns.Set("subzones", true); h.ns.Set("cooldown", 0)
  h:visit("Elwynn Forest", "Goldshire"); spy:clear()
  h:setZone("Elwynn Forest", "Northshire"); h:emit("ZONE_CHANGED"); h:advance(0.05)
  h:setZone("Elwynn Forest", "Goldshire"); h:emit("ZONE_CHANGED"); h:advance(0.3)
  T.eq(#spy.decides, 0); T.eq(#spy.shows, 0)
end)

T.test("QA: suppression expiry at debounce tests both tie orders", function()
  for _, endFirst in ipairs({ true, false }) do
    local h, spy = P.world(T)
    h.combat = true; spy:clear(); h:setZone("Boundary Vale")
    local function release() h.combat = false end
    if endFirst then h.env.C_Timer.After(0.2, release) end
    h:emit("ZONE_CHANGED_NEW_AREA")
    if not endFirst then h.env.C_Timer.After(0.2, release) end
    h:advance(0.2)
    T.eq(spy:lastReason(), endFirst and "ok" or "combat")
    T.eq(#spy.shows, endFirst and 1 or 0)
    h:advance(10)
    T.eq(#spy.shows, endFirst and 1 or 0, "no replay after suppressed tie")
  end
end)

T.test("QA: switching always to session retains visits and reset clears them", function()
  local h, spy = P.world(T)
  h.ns.Set("cooldown", 0); h:visit("Westfall"); h.ns.Set("frequency", "session")
  spy:clear(); h:visit("Elwynn Forest")
  T.eq(spy:lastReason(), "frequency-session"); T.eq(#spy.shows, 0)
  h.ns.ResetVisits(); h:visit("Westfall")
  T.eq(spy:lastReason(), "ok"); T.eq(#spy.shows, 1)
end)

T.test("QA: restore defaults while open restores every setting and preserves history", function()
  local h = P.world(T)
  h.ns.Options.Open(); h:advance(1)
  h.ns.Set("posX", -30); h.ns.Set("opacity", 0.2); h.ns.Set("scale", 2)
  local restore = h.ns.Options.Inspect().restore
  restore.scripts.OnClick(restore); restore.scripts.OnClick(restore)
  T.truthy(h.ns.Options.IsOpen())
  for key, spec in pairs(h.ns.schema) do T.eq(h.ns.Get(key), spec.default, key) end
  T.truthy(h.env.ZonerCharDB.visited["n:Elwynn Forest"])
  h.ns.Options.Close(); h:advance(30); h:idle()
end)

T.test("QA: toggling off during dip cancels replacement and reenable uses next arrival", function()
  local h, spy = P.world(T)
  h:advance(1); h:visit("Westfall")
  h.ns.ToggleEnabled(); h.ns.ToggleEnabled()
  spy:clear(); h:advance(1)
  T.falsy(h.ns.Announcer.IsShowing()); T.eq(#spy.shows, 0)
  h:visit("Duskwood"); T.eq(spy.shows[1].zone, "Duskwood")
end)

T.test("QA: Hide(false) during dip never resurrects pending payload", function()
  local h = P.world(T)
  h:advance(1); h:visit("Westfall"); h.ns.Announcer.Hide(false)
  h:advance(1); T.falsy(h.ns.Announcer.IsShowing()); h:idle()
  h:advance(10); T.falsy(h.ns.Announcer.IsShowing())
end)

T.test("QA: opacity and scale extremes apply at full hold", function()
  for _, scale in ipairs({ 0.5, 2 }) do
    for _, opacity in ipairs({ 0.2, 1 }) do
      local h = P.world(T)
      h.ns.Set("scale", scale); h.ns.Set("opacity", opacity); h:advance(2)
      T.near(P.announcerFrame(h):GetAlpha(), opacity)
      local frame = P.announcerFrame(h)
      for _, child in ipairs(frame.children) do
        T.truthy(child.width >= 0 and child.height >= 0)
        if child.kind == "FontString" and child.text ~= "" then T.truthy(child.fontSize >= 12) end
      end
      h:advance(20); h:idle()
    end
  end
end)

T.test("QA: two characters share changed account settings but isolated saved history", function()
  local a = P.world(T)
  a.ns.Set("frequency", "character"); a.ns.Set("opacity", 0.35); a:visit("Westfall")
  -- MOD-approved timing adjustment: visit state is committed when the announcement starts (onStart), T19
  a:advance(0.5)
  local account, characterA = a:logout()
  local b = T.track(a:relaunch({}, account, "return nil"))
  b:setZone("Elwynn Forest"); b:load(); b:boot()
  T.eq(b.ns.Get("opacity"), 0.35); T.falsy(b.ns.state.charVisited["n:Westfall"])
  b:visit("Duskwood"); b.ns.Set("opacity", 0.7)
  local accountB = b:logout()
  local back = T.track(b:relaunch({}, accountB, characterA)); back:load(); back:boot(true)
  T.eq(back.ns.Get("opacity"), 0.7)
  T.truthy(back.ns.state.charVisited["n:Westfall"])
  T.falsy(back.ns.state.charVisited["n:Duskwood"])
end)

T.test("QA: apostrophes accents and long names survive drawing and saving verbatim", function()
  local h = P.world(T)
  for _, name in ipairs({ "Zul'Gurub", "Küstenstraße", string.rep("Étoile's Vale ", 20) .. "End" }) do
    h:visit(name); h:advance(1)
    T.truthy(P.hasText(h, name)); T.truthy(h.ns.state.charVisited["n:" .. name])
    local _, character = h:logout()
    T.truthy(H.Saved.decode(character).visited["n:" .. name])
  end
end)

T.test("QA: nil territory payload draws name without inventing a label", function()
  local h = P.world(T)
  h.ns.Announcer.Hide(true)
  T.truthy(h.ns.Announcer.Show({ kind = "zone", mode = "cinematic", zone = "Unknown Vale" }))
  h:advance(2); T.truthy(P.hasText(h, "Unknown Vale"))
  T.falsy(P.hasText(h, "Neutral Territory")); T.falsy(P.hasText(h, "Alliance Territory"))
end)

T.test("QA: relayout storm allocates no widgets and does not restart lifetime", function()
  local h = P.world(T)
  h:advance(1); local count = #h.objects
  for i = 1, 100 do h:emit("UI_SCALE_CHANGED"); h:emit("DISPLAY_SIZE_CHANGED") end
  T.eq(#h.objects, count)
  h:advance(5); T.falsy(h.ns.Announcer.IsShowing()); h:idle()
end)

T.test("QA: PEW before own ADDON_LOADED does nothing then next PEW works", function()
  local h, spy = P.world(T, { noBoot = true })
  h:emit("PLAYER_ENTERING_WORLD", true, false); h:advance(1)
  T.eq(#h.timers, 0); T.eq(#spy.shows, 0)
  h:emit("ADDON_LOADED", "Other"); T.eq(rawget(h.env, "ZonerDB"), nil)
  h:emit("ADDON_LOADED", "Zoner")
  h:emit("PLAYER_ENTERING_WORLD", true, false); h:advance(0.25)
  T.eq(#spy.shows, 1)
end)

T.test("QA: LeavingWorld during empty-zone retry cancels all later work", function()
  local h, spy = P.world(T)
  spy:clear(); h:setZone(""); h:emit("ZONE_CHANGED_NEW_AREA"); h:advance(0.21)
  h:emit("PLAYER_LEAVING_WORLD"); h:setZone("Westfall"); h:advance(1)
  T.eq(#spy.shows, 0); T.eq(#h.timers, 0); h:idle()
  h:emit("PLAYER_ENTERING_WORLD", false, false); h:advance(0.25)
  T.eq(spy.shows[1].zone, "Westfall")
end)

T.test("QA: minimal name is actually opaque during hold, not merely shown", function()
  local h = P.world(T)
  h.ns.SetMode("minimal"); h.ns.Announcer.Hide(true); h.ns.Preview(true)
  h:advance(1.5)
  local name
  for _, child in ipairs(P.announcerFrame(h).children) do
    if child.kind == "FontString" and child.text == h.zone then name = child end
  end
  T.truthy(name); T.near(name:GetAlpha(), 1)
  h:advance(1); T.near(name:GetAlpha(), 1)
  h:advance(1); T.falsy(h.ns.Announcer.IsShowing()); h:idle()
end)

T.finish("s90 independent QA lead")
