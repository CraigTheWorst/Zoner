> **STALE (kept for history): produced by T7b before the fix waves. Its baseline row (one failing test, D1) no longer holds and M10's pattern
> stopped matching after fix wave 4. The re-run of all 15 mutations (15 of 15 caught, baseline 0 failing, 360 tests) is in
> [mutation-rerun-t20.md](mutation-rerun-t20.md); the analysis is in section 5 of [QA-REPORT.md](QA-REPORT.md).**

# Mutation sanity results (AUTOMATED)

Each row breaks ONE behaviour in a COPY of the add-on (`/tmp/zn-mut/Zoner`; the real source is never edited)
and runs `WF_ADDON=/tmp/zn-mut/Zoner bash tests/run_all.sh --scenarios`. CAUGHT means at least one test
that passes on the unmutated copy now fails.

Command: `/usr/bin/python3 tests/mutation/mutate.py`

Baseline on an unmutated copy: exit 1, failing tests: 1 (persistent settings survive a save/reload cycle (every setting key))

| ID | Behaviour broken | Result | New failing tests (count: first 3) |
|---|---|---|---|
| M1 | cooldown never applies | CAUGHT | 5: repeated visits: cooldown blocks a quick return, a later return shows; cooldown boundary is strict: 29.99 s blocks, 30.01 s shows (full path); cooldown boundary on the pure rule: exactly 30 s shows, 29.999 blocks, negative never blocks |
| M2 | cooldown boundary off by one (<= instead of <) | CAUGHT | 1: cooldown boundary on the pure rule: exactly 30 s shows, 29.999 blocks, negative never blocks |
| M3 | no-backlog rule broken: combat-suppressed arrivals are retried later | CAUGHT | 1: no backlog: a suppressed arrival is dropped and nothing replays when suppression ends |
| M4 | frequency=character reads the session memory instead of the saved history | CAUGHT | 1: frequency character: persisted through a saved-variables round trip |
| M5 | debounce: stale evaluations are no longer cancelled | CAUGHT | 3: a burst keeps rescheduling: nothing is evaluated until it settles; PLAYER_LEAVING_WORLD cancels the pending evaluation; disabling cancels a pending evaluation |
| M6 | raid suppression checks the wrong instance type | CAUGHT | 4: suppression raid: on blocks, off allows; suppression dungeon: on blocks, off allows; combined suppression reports the first rule in contract order |
| M7 | PEW after /reload announces | CAUGHT | 2: PEW after /reload does not announce, the next real zone does; reload with no zone text yet: the first settled evaluation stays silent (contract), the next one announces |
| M8 | announcement frame takes mouse input | CAUGHT | 1: Announcer never enables mouse or keyboard on any of its frames |
| M9 | OnUpdate is not removed when the animation ends | CAUGHT | 11: disabling mid-announcement hides it at once and leaves no OnUpdate; entering combat hides an announcement in flight (Hide(false)), only when combat suppression is on; settings window opens and closes cleanly, repeatedly, leaving no OnUpdate |
| M10 | native zone text hook ignores disabled mode | CAUGHT | 1: native hook leaves the banner alone when the mode is disabled, and again after re-enabling |
| M11 | danger gap off by one | CAUGHT | 1: danger: only when the minimum level is 5 or more above the player |
| M12 | secret values are not rejected as levels | CAUGHT | 2: levels that are secret values are rejected without being compared; danger needs a valid player level: -1, 0, nil, secret are all not dangerous |
| M13 | vertical position uses width instead of height | CAUGHT | 31: layout fits the screen and is anchored by percent: units768 1280x720 ui0.64; layout fits the screen and is anchored by percent: units768 1280x720 ui1.00; layout fits the screen and is anchored by percent: units768 1280x720 ui1.20 |
| M14 | suppressed visits burn the first-visit record (Commit before the decision) | CAUGHT | 96: initial login announces the settled zone exactly once; PEW after /reload does not announce, the next real zone does; reload with no zone text yet: the first settled evaluation stays silent (contract), the next one announces |
| M15 | disabled mode no longer cancels the pending evaluation | CAUGHT | 1: disabling cancels a pending evaluation |

15 of 15 mutations caught.
