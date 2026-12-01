Baseline on an unmutated copy: exit 0, failing tests: 0; 390 tests passed, 0 failed, 0 pending (harness tests + scenarios + author unit tests)

| ID | Behaviour broken | Result | New failing tests |
|---|---|---|---|
| M1 | cooldown never applies | CAUGHT | 6 |
| M2 | cooldown boundary off by one (<= instead of <) | CAUGHT | 1 |
| M3 | no-backlog rule broken: combat-suppressed arrivals are retried later | CAUGHT | 7 |
| M4 | frequency=character reads the session memory instead of the saved history | CAUGHT | 1 |
| M5 | debounce: stale evaluations are no longer cancelled | CAUGHT | 5 |
| M6 | raid suppression checks the wrong instance type | CAUGHT | 4 |
| M7 | PEW after /reload announces | CAUGHT | 5 |
| M8 | announcement frame takes mouse input | CAUGHT | 1 |
| M9 | OnUpdate is not removed when the animation ends | CAUGHT | 31 |
| M10 | native zone text hook ignores disabled mode | CAUGHT | 4 |
| M11 | danger gap off by one | CAUGHT | 1 |
| M12 | secret values are not rejected as levels | CAUGHT | 2 |
| M13 | vertical position uses width instead of height | CAUGHT | 31 |
| M14 | suppressed visits burn the first-visit record (Commit before the decision) | CAUGHT | 139 |
| M15 | disabling no longer clears the card on screen (fix wave 6 F-02 replaced the cancel-pending-evaluation rule) | CAUGHT | 5 |

15 of 15 mutations caught.
