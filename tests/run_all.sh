#!/usr/bin/env bash
# Runs every automated check for Zoner from the project root and exits non-zero on
# any failure. Evidence class of every step: AUTOMATED or STATIC (no in-game testing).
#   bash tests/run_all.sh                 full run (writes tests/reports/api-audit.md, perf-harness.md)
#   bash tests/run_all.sh --scenarios     only the harness self-test and scenarios (used for mutation runs)
# WF_ADDON=/path/to/Zoner points the scenarios at another copy of the add-on folder.
set -u
cd "$(dirname "$0")/.." || exit 2

scenarios_only=0
[ "${1:-}" = "--scenarios" ] && scenarios_only=1

failed_steps=()
total_passed=0 total_failed=0 total_pending=0

tally() { # $1 = captured output of a test file; adds its "N passed, M failed, K pending" line
  local line passed failed pending
  line=$(printf '%s\n' "$1" | grep -E '[0-9]+ passed, [0-9]+ failed' | tail -1)
  [ -z "$line" ] && return
  passed=$(printf '%s' "$line" | sed -E 's/.*: ([0-9]+) passed.*/\1/;t;s/^([0-9]+) passed.*/\1/')
  failed=$(printf '%s' "$line" | sed -E 's/.* ([0-9]+) failed.*/\1/')
  pending=$(printf '%s' "$line" | sed -nE 's/.* ([0-9]+) pending.*/\1/p')
  total_passed=$((total_passed + passed))
  total_failed=$((total_failed + failed))
  total_pending=$((total_pending + ${pending:-0}))
}

step() { # $1 = label, rest = command; prints output, records failure
  local label=$1 output status
  shift
  echo "=== $label"
  output=$("$@" 2>&1)
  status=$?
  printf '%s\n' "$output"
  tally "$output"
  if [ $status -ne 0 ]; then
    failed_steps+=("$label (exit $status)")
  fi
}

ADDON_DIR=${WF_ADDON:-addon/Zoner}

# Three steps read Blizzard's own UI source from a local checkout of Gethe/wow-ui-source (branch "forever"),
# which is not redistributed with this repository. Without it they are SKIPPED and say so; everything else runs.
REF=reference/wow-ui-source
have_ref=0
[ -d "$REF" ] && have_ref=1
skip() { echo "=== $1"; echo "SKIPPED: needs files that are not in the repository (see docs/DEVELOPMENT.md)"; }

if [ $scenarios_only -eq 0 ]; then
  echo "=== luac5.1 -p on every add-on Lua file (STATIC, syntax of Lua 5.1)"
  for file in "$ADDON_DIR"/*.lua; do
    if ! luac5.1 -p "$file"; then failed_steps+=("luac5.1 -p $file"); fi
  done
  echo "checked $(ls "$ADDON_DIR"/*.lua | wc -l) files"

  if [ $have_ref -eq 1 ]; then
    step "regenerate tests/harness/widget_api.lua from the API documentation (STATIC)" /usr/bin/python3 tools/gen_widget_api.py
  else
    skip "regenerate tests/harness/widget_api.lua (the committed copy is used)"
  fi
  step "author unit tests (tests/unit, NOT trusted as QA evidence, run for completeness)" luajit tests/unit/run_unit.lua
fi

# The strict mock client needs tests/harness/widget_api.lua, a generated inventory of the game's documented widget
# methods that is not published with this repository (docs/DEVELOPMENT.md explains how to generate it locally).
if [ -f tests/harness/widget_api.lua ]; then
  have_api=1
else
  have_api=0
fi

if [ $have_api -eq 1 ]; then
  step "harness self-test (proves the strictness rules fire)" luajit tests/scenarios/s00_harness_selftest.lua
  for scenario in tests/scenarios/s[1-9]*.lua; do
    step "scenario $scenario (AUTOMATED)" luajit "$scenario"
  done
else
  skip "harness self-test and all scenarios (tests/harness/widget_api.lua is missing)"
fi

if [ $scenarios_only -eq 0 ]; then
  if [ $have_ref -eq 1 ]; then
    step "static API audit (STATIC)" /usr/bin/python3 tools/api_audit.py
  else
    skip "static API audit"
  fi
  if [ $have_api -eq 1 ]; then
  step "performance measurements (AUTOMATED, HARNESS-ONLY)" luajit tests/perf/perf_harness.lua
  # MOD soak: 150 random sessions x 250 actions through the strict harness; fails on any Lua error,
  # undocumented API call, leaked OnUpdate/timer, object growth or invalid stored setting.
  step "randomised soak / fuzz (AUTOMATED, HARNESS-ONLY)" luajit tests/fuzz/fuzz_session.lua 1 150 250
  else
    skip "performance measurements and randomised soak (tests/harness/widget_api.lua is missing)"
  fi
  # MOD differential fuzz: the add-on beside Blizzard's REAL ZoneText.lua/FadingFrame.lua versus a client without
  # the add-on; checks the native-banner policy invariants (NOT mutation-validated by the MOD; see QA report).
  if [ $have_ref -eq 1 ]; then
    step "native-banner differential fuzz (AUTOMATED, HARNESS-ONLY, real Blizzard Lua)" luajit tests/fuzz/fuzz_native.lua 1 150 150
  else
    skip "native-banner differential fuzz"
  fi
fi

echo
echo "=== SUMMARY: ${total_passed} tests passed, ${total_failed} failed, ${total_pending} pending (harness tests + scenarios + author unit tests)"
if [ ${#failed_steps[@]} -gt 0 ]; then
  echo "FAILED STEPS:"
  printf '  - %s\n' "${failed_steps[@]}"
  exit 1
fi
echo "ALL STEPS PASSED"
