-- HARNESS-ONLY performance measurements (LuaJIT, mock client). These numbers are NOT
-- in-game numbers: they bound the add-on's Lua cost under a model that renders
-- nothing. Run from the project root:  luajit tests/perf/perf_harness.lua
-- Writes tests/reports/perf-harness.md. Exit non-zero if a budget below is broken.
local H = dofile("tests/harness/client.lua")
local P = dofile("tests/harness/probe.lua")

local BUDGET = {
  loadKB = 600,           -- heap growth for loading all TOC files + boot
  growthAfter1000KB = 64, -- heap growth across 1000 announcements (after warm-up)
  steadyBytesPerFrame = 16, -- average bytes allocated by one steady-state OnUpdate frame
  evaluationMicros = 2000,  -- one settled evaluation including Announcer.Show
}

local rows, failures = {}, {}
local function note(name, value, unit, budget)
  rows[#rows + 1] = { name = name, value = value, unit = unit, budget = budget }
  if budget and value > budget then failures[#failures + 1] = ("%s %.2f %s exceeds budget %s"):format(name, value, unit, budget) end
end

local function collect()
  collectgarbage("collect"); collectgarbage("collect")
  return collectgarbage("count")
end

local function boot(opts)
  local client = H.new(opts or {})
  client.opts = opts or {}
  return client
end

-- 1. Memory delta of loading the add-on and booting it --------------------------
local client = boot()
local before = collect()
client:load(); client:boot()
client:advance(10)
local afterLoad = collect()
note("memory: load all TOC files + boot + first announcement", afterLoad - before, "KB", BUDGET.loadKB)

-- 2. Memory after 1000 announcements ---------------------------------------------
client.ns.Set("cooldown", 0)
local zones = { "Westfall", "Duskwood", "Elwynn Forest", "Redridge Mountains" }
local function announce(index)
  client:setZone(zones[index % #zones + 1])
  client:emit("ZONE_CHANGED_NEW_AREA")
  client:advance(6.5, 0.05)
end
for index = 1, 100 do announce(index) end -- warm up caches, font tables, string interning
local baseline = collect()
local announcements = 0
for index = 1, 1000 do announce(index); announcements = announcements + 1 end
local afterMany = collect()
note("memory: heap growth across 1000 announcements", afterMany - baseline, "KB", BUDGET.growthAfter1000KB)
note("memory: growth per announcement", (afterMany - baseline) * 1024 / announcements, "bytes")
client:idle()
note("OnUpdate scripts installed after the 1000th timeline", client:onUpdateCount(), "count", 0)

-- 3. CPU per call -------------------------------------------------------------------------
local ns = client.ns
local function microsPerCall(iterations, fn)
  collect()
  local start = os.clock()
  for _ = 1, iterations do fn() end
  return (os.clock() - start) / iterations * 1e6
end

note("cpu: Zone.Get()", microsPerCall(100000, function() ns.Zone.Get() end), "us/call")
local info = ns.Zone.Get()
local settings = ns.GetSettings()
local state = { now = 100, session = {}, lastShown = {}, charVisited = {} }
local env = { inCombat = false, instanceType = "none" }
note("cpu: Rules.Decide()", microsPerCall(200000, function() ns.Rules.Decide(settings, info, "zone", state, env) end), "us/call")
note("cpu: Announcer.Timeline() (cinematic, mid-hold)", microsPerCall(1000000, function()
  ns.Announcer.Timeline("cinematic", 0.8, 3.5, 1.2, 2.0)
end), "us/call")
local payload = ns.MakePayload(info, "zone", false)
note("cpu: Announcer.Show() from idle (full cinematic layout) + Hide(true)", microsPerCall(20000, function()
  ns.Announcer.Hide(true)
  ns.Announcer.Show(payload)
end), "us/call")
ns.Announcer.Hide(true)
local flip = 0
note("cpu: one settled evaluation (event, debounce timer, Zone.Get, Rules, Show)", microsPerCall(5000, function()
  flip = flip + 1
  client:setZone(zones[flip % #zones + 1])
  client:emit("ZONE_CHANGED_NEW_AREA")
  client:frame(0.25)
end), "us/call", BUDGET.evaluationMicros)
ns.Announcer.Hide(true)

-- 4. Allocation per animation frame (steady state) ---------------------------------------
local frame = P.announcerFrame(client)
local function framesAllocation(label, startAt, frames)
  ns.Announcer.Hide(true)
  client:advance(0.01)
  ns.Announcer.Show(payload)
  client:advance(startAt, 1 / 60)
  local onUpdate = frame.scripts.OnUpdate
  assert(onUpdate, "announcement finished before the " .. label .. " measurement")
  collect()
  collectgarbage("stop")
  local start = collectgarbage("count")
  for _ = 1, frames do onUpdate(frame, 1 / 60) end
  local used = (collectgarbage("count") - start) * 1024 / frames
  collectgarbage("restart")
  return used
end
note("alloc: OnUpdate during fade-in (frames 5..35)", framesAllocation("fade-in", 5 / 60, 30), "bytes/frame")
local steady = framesAllocation("hold", 2.0, 60)
note("alloc: OnUpdate in steady-state hold", steady, "bytes/frame", BUDGET.steadyBytesPerFrame)
note("alloc: OnUpdate during fade-out", framesAllocation("fade-out", 4.9, 30), "bytes/frame")
ns.Announcer.Hide(true)

-- 5. Counts ------------------------------------------------------------------------------------
local events = client:registeredEvents()
note("count: registered events (all frames)", #events, "events")
local owned = 0
for _, object in ipairs(client.objects) do if object.owned then owned = owned + 1 end end
note("count: add-on-owned widgets after boot+announce (no settings window)", owned, "objects")
note("count: OnUpdate installs over the whole run (1100 announcements)", client.updateInstalls, "installs")
note("count: OnUpdate scripts installed now (idle)", client:onUpdateCount(), "count", 0)
note("count: pending timers now (idle)", #client.timers, "timers", 0)
note("count: HookScript hooks installed", client.hookCount, "hooks")

local fresh = boot()
fresh:load(); fresh:boot(); fresh:advance(10)
fresh.ns.Options.Open(); fresh:advance(1)
local ownedWithOptions = 0
for _, object in ipairs(fresh.objects) do if object.owned then ownedWithOptions = ownedWithOptions + 1 end end
note("count: add-on-owned widgets with the settings window built", ownedWithOptions, "objects")
fresh.ns.Options.Close(); fresh:advance(2)
note("count: OnUpdate scripts installed after closing the window", fresh:onUpdateCount(), "count", 0)

-- Report ------------------------------------------------------------------------------------------
local lines = {
  "# Zoner harness performance measurements", "",
  "**Evidence class: AUTOMATED, HARNESS-ONLY.** Measured under LuaJIT with the strict mock client in",
  "`tests/harness/`. Nothing is rendered; fonts have a fake width model. These figures bound the add-on's Lua",
  "cost in this model and are NOT in-game measurements (in-game CPU/memory: NEEDS-INGAME).", "",
  "Command (from the project root): `luajit tests/perf/perf_harness.lua`", "",
  "Interpreter: " .. (jit and jit.version or _VERSION) .. ", os.clock CPU time, `collectgarbage(\"count\")` heap.", "",
  "| Measurement | Result | Budget |", "|---|---|---|",
}
for _, row in ipairs(rows) do
  local result = row.unit == "count" or row.unit == "events" or row.unit == "objects" or row.unit == "installs"
    or row.unit == "timers" or row.unit == "hooks"
    and ("%d %s"):format(row.value, row.unit) or ("%.2f %s"):format(row.value, row.unit)
  if row.unit == "count" or row.unit == "events" or row.unit == "objects" or row.unit == "installs" or row.unit == "timers" or row.unit == "hooks" then
    result = ("%d %s"):format(row.value, row.unit)
  end
  lines[#lines + 1] = ("| %s | %s | %s |"):format(row.name, result, row.budget and ("<= " .. row.budget) or "-")
end
lines[#lines + 1] = ""
lines[#lines + 1] = #failures == 0 and "All budgets met." or ("BUDGET FAILURES: " .. table.concat(failures, "; "))
local file = assert(io.open("tests/reports/perf-harness.md", "w"))
file:write(table.concat(lines, "\n"), "\n")
file:close()
for _, row in ipairs(rows) do print(("%-82s %12.2f %s"):format(row.name, row.value, row.unit)) end
print(#failures == 0 and "perf: all budgets met" or ("perf: FAILED " .. table.concat(failures, "; ")))
os.exit(#failures == 0 and 0 or 1)
