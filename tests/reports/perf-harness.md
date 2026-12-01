# Zoner harness performance measurements

**Evidence class: AUTOMATED, HARNESS-ONLY.** Measured under LuaJIT with the strict mock client in
`tests/harness/`. Nothing is rendered; fonts have a fake width model. These figures bound the add-on's Lua
cost in this model and are NOT in-game measurements (in-game CPU/memory: NEEDS-INGAME).

Command (from the project root): `luajit tests/perf/perf_harness.lua`

Interpreter: LuaJIT 2.1.1792588164, os.clock CPU time, `collectgarbage("count")` heap.

| Measurement | Result | Budget |
|---|---|---|
| memory: load all TOC files + boot + first announcement | 276.92 KB | <= 600 |
| memory: heap growth across 1000 announcements | 27.97 KB | <= 64 |
| memory: growth per announcement | 28.64 bytes | - |
| OnUpdate scripts installed after the 1000th timeline | 0 count | <= 0 |
| cpu: Zone.Get() | 0.38 us/call | - |
| cpu: Rules.Decide() | 0.03 us/call | - |
| cpu: Announcer.Timeline() (cinematic, mid-hold) | 0.18 us/call | - |
| cpu: Announcer.Show() from idle (full cinematic layout) + Hide(true) | 12.58 us/call | - |
| cpu: one settled evaluation (event, debounce timer, Zone.Get, Rules, Show) | 7.94 us/call | <= 2000 |
| alloc: OnUpdate during fade-in (frames 5..35) | 8.80 bytes/frame | - |
| alloc: OnUpdate in steady-state hold | 0.00 bytes/frame | <= 16 |
| alloc: OnUpdate during fade-out | 7.87 bytes/frame | - |
| count: registered events (all frames) | 10 events | - |
| count: add-on-owned widgets after boot+announce (no settings window) | 18 objects | - |
| count: OnUpdate installs over the whole run (1100 announcements) | 22771 installs | - |
| count: OnUpdate scripts installed now (idle) | 0 count | <= 0 |
| count: pending timers now (idle) | 0 timers | <= 0 |
| count: HookScript hooks installed | 2 hooks | - |
| count: add-on-owned widgets with the settings window built | 378 objects | - |
| count: OnUpdate scripts installed after closing the window | 0 count | <= 0 |

All budgets met.
