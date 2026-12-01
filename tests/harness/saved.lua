-- SavedVariables simulation (HARNESS-ONLY). The real client writes the saved
-- globals to a Lua file at logout and executes it before ADDON_LOADED. This
-- module serialises a value to Lua source and reads it back in an EMPTY
-- environment, so anything that does not survive that round trip (functions,
-- cycles, NaN, userdata, metatables) fails here the way it would lose data there.
local Saved = {}

local function serialise(value, seen, path)
  local kind = type(value)
  if kind == "number" then
    if value ~= value or value == math.huge or value == -math.huge then
      error("non-finite number in saved variables at " .. path, 0)
    end
    return string.format("%.17g", value)
  elseif kind == "string" then
    return string.format("%q", value)
  elseif kind == "boolean" then
    return tostring(value)
  elseif kind == "table" then
    if seen[value] then error("cyclic table in saved variables at " .. path, 0) end
    if getmetatable(value) ~= nil then error("metatable in saved variables at " .. path, 0) end
    seen[value] = true
    local keys = {}
    for key in pairs(value) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b)
      return (type(a) .. tostring(a)) < (type(b) .. tostring(b))
    end)
    local parts = {}
    for _, key in ipairs(keys) do
      local keyKind = type(key)
      if keyKind ~= "string" and keyKind ~= "number" and keyKind ~= "boolean" then
        error("unserialisable key type " .. keyKind .. " at " .. path, 0)
      end
      parts[#parts + 1] = "[" .. serialise(key, {}, path) .. "]=" .. serialise(value[key], seen, path .. "." .. tostring(key))
    end
    seen[value] = nil
    return "{" .. table.concat(parts, ",") .. "}"
  end
  error("unserialisable " .. kind .. " in saved variables at " .. path, 0)
end

-- Returns Lua source "return <value>"; nil values serialise as nil.
function Saved.encode(value)
  if value == nil then return "return nil" end
  return "return " .. serialise(value, {}, "root")
end

-- Executes saved source in an empty environment (no globals reachable).
function Saved.decode(source)
  local chunk = assert(loadstring(source, "=SavedVariables"))
  setfenv(chunk, {})
  return chunk()
end

function Saved.roundTrip(value)
  return Saved.decode(Saved.encode(value))
end

return Saved
