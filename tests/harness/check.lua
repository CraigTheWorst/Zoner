-- Minimal test runner for the QA scenarios (HARNESS-ONLY). Each test receives a
-- registry; every client it starts through T.start() is checked afterwards for
-- strictness violations and trapped Lua errors, so a test cannot pass while the
-- add-on raised something inside a handler or timer.
local H = dofile("tests/harness/client.lua")

local T = { passed = 0, failed = 0, pending = 0, names = {} }
local active

function T.start(opts)
  local client = H.start(opts)
  if active then active[#active + 1] = client end
  return client
end

-- Registers a client built another way (relaunch, noBoot) for the after-checks.
function T.track(client)
  if active then active[#active + 1] = client end
  return client
end

function T.test(name, fn)
  active = {}
  local ok, err = xpcall(fn, function(message)
    return debug.traceback(tostring(message), 2)
  end)
  if ok then
    for _, client in ipairs(active) do
      local clean, why = pcall(client.assertClean, client)
      if not clean then ok, err = false, why end
    end
  end
  active = nil
  T.names[#T.names + 1] = name
  if ok then
    T.passed = T.passed + 1
    print("PASS  " .. name)
  elseif tostring(err):find("cannot open reference/wow%-ui%-source", 1) then
    -- Public-repository reconciliation: a test that runs Blizzard's real ZoneText.lua cannot run when the local
    -- checkout of Blizzard's UI source (not redistributed) is absent. It is counted as pending, never as a pass.
    T.pending = T.pending + 1
    print("PEND  " .. name .. " (needs a local checkout of Blizzard's UI source at reference/wow-ui-source)")
  else
    T.failed = T.failed + 1
    print("FAIL  " .. name .. "\n      " .. (tostring(err):gsub("\n", "\n      ")))
  end
end

-- A test that cannot run yet because the add-on file it needs is missing.
function T.pendingTest(name, reason)
  T.pending = T.pending + 1
  print("PEND  " .. name .. " (" .. reason .. ")")
end

local function show(value)
  if type(value) ~= "table" then return tostring(value) end
  local parts = {}
  for key, item in pairs(value) do parts[#parts + 1] = tostring(key) .. "=" .. show(item) end
  table.sort(parts)
  return "{" .. table.concat(parts, ",") .. "}"
end

local function equal(actual, expected)
  if type(actual) ~= type(expected) then return false end
  if type(actual) ~= "table" then return actual == expected end
  for key, value in pairs(actual) do
    if not equal(value, expected[key]) then return false end
  end
  for key in pairs(expected) do if actual[key] == nil then return false end end
  return true
end

function T.eq(actual, expected, label)
  if not equal(actual, expected) then
    error((label or "values differ") .. ": expected " .. show(expected) .. ", got " .. show(actual), 2)
  end
end

function T.truthy(value, label)
  if not value then error((label or "expected a truthy value") .. ", got " .. show(value), 2) end
end

function T.falsy(value, label)
  if value then error((label or "expected a falsy value") .. ", got " .. show(value), 2) end
end

function T.near(actual, expected, tolerance, label)
  if type(actual) ~= "number" or actual ~= actual or actual == math.huge or actual == -math.huge
    or math.abs(actual - expected) > (tolerance or 1e-6) then
    error((label or "not near") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
  end
end

function T.raises(fn, pattern, label)
  local ok, err = pcall(fn)
  if ok then error((label or "expected an error") .. " but none was raised", 2) end
  if pattern and not tostring(err):find(pattern, 1, true) then
    error((label or "wrong error") .. ": expected to contain '" .. pattern .. "', got " .. tostring(err), 2)
  end
end

-- Prints the totals line and exits non-zero on any failure.
function T.finish(title)
  print(string.format("\n%s: %d passed, %d failed, %d pending", title, T.passed, T.failed, T.pending))
  os.exit(T.failed == 0 and 0 or 1)
end

return T
