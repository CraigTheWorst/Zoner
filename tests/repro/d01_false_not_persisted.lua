-- Defect repro D1 (major): a boolean setting saved as false comes back as its default
-- (true) after a save/reload cycle. Cause: addon/Zoner/Core.lua:158
--   clean[key] = ok and cleaned or ns.schema[key].default
-- evaluates `false or default` for a validated false. Run: luajit tests/repro/d01_false_not_persisted.lua
-- Expected: prints "false" twice. Actual: "false" then "true".
local H = dofile("tests/harness/client.lua")
local world = H.start({})
world.ns.Set("suppressCombat", false)
print("before reload  suppressCombat =", world.ns.Get("suppressCombat"))
local fresh = world:relaunch()
fresh:load(); fresh:boot()
print("after reload   suppressCombat =", fresh.ns.Get("suppressCombat"))
os.exit(fresh.ns.Get("suppressCombat") == false and 0 or 1)
