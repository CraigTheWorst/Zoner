-- Audit probes intentionally violate the model; not release scenarios.
local H = dofile("tests/harness/client.lua")
local function probe(label, fn)
  local ok, result = pcall(fn)
  print(label .. ": " .. (ok and "RETURN " or "ERROR ") .. tostring(result))
end
local h = H.new()
probe("undocumented widget", function() h.env.CreateFrame("Frame"):UndocumentedMethod() end)
probe("nonexistent C_ API", function() return h.env.C_Map.QANonexistent() end)
probe("secret equality limitation", function() return h:secret("boolean") == true end)
probe("invalid anchor accepted", function()
  local frame = h.env.CreateFrame("Frame")
  frame:SetPoint("NOT_AN_ANCHOR", nil, "ALSO_INVALID", 0/0, math.huge)
  return frame:GetPoint()
end)
local order = {}
h.env.C_Timer.After(0, function()
  order[#order + 1] = "outer"
  h.env.C_Timer.After(0, function() order[#order + 1] = "inner" end)
end)
h:frame(0)
print("zero timers in same frame: " .. table.concat(order, ","))
local frame = h.env.CreateFrame("Frame")
h.env.C_Timer.After(0.09, function()
  frame:SetScript("OnUpdate", function(_, elapsed) print("installed at frame+0.09, OnUpdate elapsed=" .. elapsed) end)
end)
h:frame(0.1)
-- Explicitly simulate truly missing APIs. The normal __index deliberately rejects
-- documented-but-unmodelled lookups, so intercept ONLY these named omissions.
local function omit(client, names)
  local mt = getmetatable(client.env)
  local previous = mt.__index
  for name in pairs(names) do rawset(client.env, name, nil) end
  mt.__index = function(env, key)
    if names[key] then return nil end
    return previous(env, key)
  end
end
local optional = H.start({ noBoot = true })
omit(optional, { C_Map = true, C_PvP = true })
probe("C_Map/C_PvP nil boot", function() optional:boot(); return optional.ns.Announcer.IsShowing() end)
local required = H.start({ noBoot = true })
omit(required, { C_Timer = true })
probe("C_Timer nil boot", function() required:boot() end)
