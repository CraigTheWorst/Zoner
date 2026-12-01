-- Scenario: visual-contract checks the harness CAN make (no panel, fade profile,
-- palette classes, font/media files and licences), settings coverage, independence
-- from Baggler/libraries, and a static compliance scan of the add-on source.
-- AUTOMATED / STATIC. What it cannot judge (how it looks) is NEEDS-INGAME.
-- Run: luajit tests/scenarios/s70_requirements_extra.lua
local T = dofile("tests/harness/check.lua")
local P = dofile("tests/harness/probe.lua")

local ADDON = os.getenv("WF_ADDON") or "addon/Zoner"

local function readFile(path)
  local file = assert(io.open(path, "rb"))
  local text = file:read("*a")
  file:close()
  return text
end

local function exists(path)
  local file = io.open(path, "rb")
  if file then file:close() end
  return file ~= nil
end

local function addonPath(gamePath)
  return ADDON .. "/" .. gamePath:gsub("^Interface\\AddOns\\Zoner\\", ""):gsub("\\", "/")
end

local function sourceFiles()
  local list = {}
  local pipe = assert(io.popen("ls " .. ADDON .. "/*.lua"))
  for path in pipe:lines() do list[#list + 1] = path end
  pipe:close()
  return list
end

-- Source with comments and string literals removed, so scans see code only.
local function codeOnly(text)
  text = text:gsub("%-%-%[%[.-%]%]", ""):gsub("%-%-[^\n]*", "")
  return (text:gsub('"[^"\n]*"', '""'):gsub("'[^'\n]*'", "''"))
end

---------------------------------------------------------------------------
-- F2 / F3 / F4 / F6: what the model can see of the visual contract
---------------------------------------------------------------------------
T.test("F2: no solid-colour panel and no backdrop on the announcement; textures are shipped .tga files", function()
  local h = P.world(T)
  h.ns.Set("cooldown", 0)
  for _, territory in ipairs({ { "friendly", false, "Alliance" }, { "hostile", false, "Horde" }, { "contested" } }) do
    h.pvp = territory; h:advance(10); h:visit("Zone " .. territory[1])
  end
  local frame = P.announcerFrame(h)
  local textures = 0
  for _, child in ipairs(frame.children) do
    if child.kind == "Texture" then
      textures = textures + 1
      T.falsy(child.solid, "SetColorTexture panel on the announcement")
      if child.texture then
        T.truthy(child.texture:lower():match("%.tga$"), "texture " .. child.texture)
        T.truthy(exists(addonPath(child.texture)), "shipped file " .. child.texture)
      end
    end
  end
  T.truthy(textures >= 5, "decorative textures present: " .. textures)
  T.eq(frame.attrs.SetBackdrop, nil)
end)

T.test("F3: the name fades in smoothly, holds at full opacity and fades out smoothly, then hides", function()
  local h = P.world(T, { noBoot = true })
  h:boot()
  local frame = P.announcerFrame(h)
  local samples, name = {}, nil
  for _, child in ipairs(frame.children) do if child.text == "Elwynn Forest" then name = child end end
  T.truthy(name, "name text")
  for _ = 1, 60 * 12 do
    h:advance(1 / 60, 1 / 60)
    samples[#samples + 1] = frame:IsShown() and (frame.alpha * name.alpha) or 0
  end
  local peak, peakAt = 0, 0
  for index, alpha in ipairs(samples) do if alpha > peak then peak, peakAt = alpha, index end end
  T.truthy(peak >= 0.98, "reaches full opacity: " .. peak)
  local largestStep = 0
  for index = 2, #samples do largestStep = math.max(largestStep, math.abs(samples[index] - samples[index - 1])) end
  T.truthy(largestStep <= 0.12, ("largest per-frame alpha step %.3f (smooth if <= 0.12)"):format(largestStep))
  T.truthy(samples[1] < 0.2, "starts nearly transparent")
  for index = peakAt + 1, #samples do
    T.truthy(samples[index] <= peak + 1e-9, "never exceeds the peak after it")
  end
  T.eq(samples[#samples], 0, "hidden at the end")
  local risingFrames = 0
  for index = 2, peakAt do if samples[index] > samples[index - 1] + 1e-9 then risingFrames = risingFrames + 1 end end
  T.truthy(risingFrames >= 20, "fade-in spread over many frames: " .. risingFrames)
end)

T.test("F4: every font and media file the add-on draws exists, every font has a licence file", function()
  local h = P.world(T)
  h.ns.Set("cooldown", 0)
  local faces = {}
  for _, locale in ipairs({ "enUS", "ruRU" }) do
    h.locale = locale
    h:advance(10); h:visit("Zone " .. locale)
    for _, child in ipairs(P.announcerFrame(h).children) do
      if child.kind == "FontString" and child.face then faces[child.face] = true end
    end
  end
  local custom = 0
  for face in pairs(faces) do
    if face:find("Zoner", 1, true) then
      custom = custom + 1
      T.truthy(exists(addonPath(face)), "font file " .. face)
    end
  end
  T.truthy(custom >= 2, "custom faces used: " .. custom)
  for _, licence in ipairs({ "OFL-Cinzel.txt", "OFL-IMFellEnglish.txt", "FONTLOG-Cinzel.txt", "LICENSE.txt" }) do
    local path = licence == "LICENSE.txt" and (ADDON .. "/" .. licence) or (ADDON .. "/Fonts/" .. licence)
    T.truthy(exists(path), "licence file " .. path)
  end
end)

T.test("F6: territory palettes are distinct hue classes and the danger colour stays separate", function()
  local h = P.world(T)
  local theme = h.ns.Announcer.GetTheme
  local a, o, c, s, n = theme("alliance").primary, theme("horde").primary, theme("contested").primary,
    theme("sanctuary").primary, theme("neutral").primary
  T.truthy(a[3] > a[1] and a[3] > a[2] * 0.95, "alliance is blue")
  T.truthy(o[1] > o[2] * 1.5 and o[1] > o[3] * 1.5, "horde is red/crimson")
  T.truthy(c[1] > c[3] * 2 and c[2] > c[3] * 2 and c[1] >= c[2], "contested is amber")
  T.truthy(s[1] > 0.85 and s[2] > 0.85 and s[3] > 0.85, "sanctuary is silver/white")
  T.truthy(n[2] >= n[1] and n[2] >= n[3], "neutral is green")
  local seen = {}
  for _, territory in ipairs({ "alliance", "horde", "contested", "sanctuary", "neutral" }) do
    local key = table.concat(theme(territory).primary, ",")
    T.falsy(seen[key], "duplicate palette for " .. territory)
    seen[key] = true
  end
  -- The danger line colour must not change with the territory.
  local dangerColours = {}
  h.levels = { 40, 50, 0, 0, n = 4 }; h.ns.Set("cooldown", 0)
  for _, pvp in ipairs({ { "friendly", false, "Alliance" }, { "hostile", false, "Horde" }, { "sanctuary" } }) do
    h.pvp = pvp; h:advance(10); h:visit("Zone " .. pvp[1]); h:advance(2)
    for _, child in ipairs(P.announcerFrame(h).children) do
      if child.text == "Dangerous for your level" then dangerColours[#dangerColours + 1] = table.concat(child.colour, ",", 1, 3) end
    end
  end
  T.eq(#dangerColours, 3, "danger line drawn for each territory")
  T.eq(dangerColours[1], dangerColours[2]); T.eq(dangerColours[2], dangerColours[3])
  for _, territory in ipairs({ "alliance", "horde", "contested", "sanctuary", "neutral" }) do
    T.truthy(dangerColours[1] ~= table.concat(theme(territory).primary, ",", 1, 3), "danger differs from " .. territory)
  end
end)

---------------------------------------------------------------------------
-- F16: every schema setting has a control
---------------------------------------------------------------------------
T.test("F16: every user-facing setting has a control in the settings window", function()
  local h = P.world(T)
  h.ns.Options.Open(); h:advance(1)
  local controlled = {}
  for _, record in ipairs(h.ns.Options.Inspect().rows) do if record.key then controlled[record.key] = true end end
  local missing = {}
  for _, key in ipairs(h.ns.settingKeys) do
    if key ~= "lastActiveMode" and not controlled[key] then missing[#missing + 1] = key end
  end
  T.eq(missing, {}, "settings without a control")
end)

---------------------------------------------------------------------------
-- F20 / T3 / C1: independence and compliance, scanned statically
---------------------------------------------------------------------------
T.test("F20/T3: no Baggler reference, no dependencies, no embedded libraries", function()
  local toc = readFile(ADDON .. "/Zoner.toc")
  T.falsy(toc:match("##%s*Dependencies") or toc:match("##%s*RequiredDeps") or toc:match("##%s*OptionalDeps")
    or toc:match("##%s*LoadOnDemand"), "no dependency or load-on-demand directive")
  T.falsy(toc:lower():find("lib\\") or toc:lower():find("libs/"), "no library paths in the TOC")
  for _, path in ipairs(sourceFiles()) do
    local code = codeOnly(readFile(path))
    T.falsy(code:lower():find("baggler"), path .. " mentions Baggler in code")
    T.falsy(code:find("LibStub") or code:find("AceAddon") or code:find("CallbackHandler"), path .. " uses a library")
  end
  T.falsy(exists(ADDON .. "/Libs") and exists(ADDON .. "/libs"), "no Libs folder")
end)

local FORBIDDEN = {
  -- network / external communication
  "SendAddonMessage", "C_ChatInfo", "SendChatMessage", "BNSend", "C_BattleNet", "C_Club", "XMLHttpRequest",
  -- gameplay automation, simulated input, protected execution
  "CastSpellByName", "CastSpellByID", "UseAction", "UseItemByName", "RunMacro", "RunMacroText", "SecureCmdOptionParse",
  "SetBinding", "SetOverrideBinding", "SaveBindings", "TargetUnit", "TargetNearest", "AssistUnit", "ClickTargetTradeButton",
  "PickupAction", "SecureActionButtonTemplate", "SecureHandlerBaseTemplate", "RegisterStateDriver", "C_Spell", "C_Item",
  -- dynamic code and environment games
  "loadstring", "RunScript", "setfenv", "getfenv", "debug%.", "os%.", "io%.", "require", "dofile", "loadfile", "collectgarbage",
  -- registration changes the contract forbids
  "UnregisterEvent", "UnregisterAllEvents", "SetAttribute", "InCombatLockdown%s*=", "securecall", "issecurevariable",
  -- polling
  "NewTicker", "NewTimer", "C_Timer%.After%s*%(%s*0%s*,",
}
T.test("C1: no network, automation, protected or dynamic-code API appears in the add-on code", function()
  for _, path in ipairs(sourceFiles()) do
    local code = codeOnly(readFile(path))
    for _, name in ipairs(FORBIDDEN) do
      T.falsy(code:find(name), path .. " uses forbidden API pattern " .. name)
    end
  end
end)

T.test("C1: only layout/appearance methods ever hit protected-annotated widget calls, never on a protected frame", function()
  local h = P.world(T)
  h:visit("Westfall"); h.ns.Options.Open(); h:advance(1); h:chat_command("/zoner preview"); h:advance(10)
  local allowed = { ClearAllPoints = true, EnableMouse = true, EnableMouseWheel = true, Hide = true, Raise = true,
    RegisterForClicks = true, SetAllPoints = true, SetClampedToScreen = true, SetFrameLevel = true,
    SetFrameStrata = true, SetHeight = true, SetPoint = true, SetScrollChild = true, SetShown = true, SetSize = true,
    SetToplevel = true, SetVerticalScroll = true, SetWidth = true, Show = true, StartMoving = true,
    StopMovingOrSizing = true, SetMovable = true, RegisterForDrag = true, SetScale = true }
  for method in pairs(h.protectedCalls) do T.truthy(allowed[method], "unexpected protected-annotated method " .. method) end
  T.truthy(next(h.protectedCalls), "the counter works (otherwise this test proves nothing)")
end)

T.finish("s70 requirement extras and static compliance")
