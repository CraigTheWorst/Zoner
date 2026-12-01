#!/bin/sh
# Compliance greps for docs/COMPLIANCE.md. Prints, per category, the number of matching
# lines in the shipped Lua files and TOC, followed by the matches. Run from anywhere:
#   sh tools/compliance_grep.sh
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT/addon/Zoner" || exit 1
FILES="*.lua Zoner.toc"

check() {
  label="$1"
  pattern="$2"
  count=$(grep -nE "$pattern" $FILES 2>/dev/null | wc -l)
  echo "$count  $label   /$pattern/"
  grep -nE "$pattern" $FILES 2>/dev/null | cut -c1-140 | sed 's/^/      /'
}

check "network: urls and sockets" 'https?:|ftp:|socket|LibCurl'
check "os, io, package, file loading" '(^|[^A-Za-z_])(os|io)\.|package\.|require[ (]|dofile|loadfile'
check "dynamic code" 'loadstring|[^A-Za-z_]load\(|RunScript|setfenv|getfenv|RunMacro|debug\.'
check "chat or network sending" 'SendChatMessage|SendAddonMessage|C_ChatInfo|C_Club|BNSend'
check "gameplay actions and input" 'CastSpellByName|UseAction|TargetUnit|AttackTarget|JumpOrAscendStart|MoveForward|SetBinding|SaveBindings|RunBinding|PickupAction|SecureActionButton|SecureHandler|SetOverrideBinding|securecall|AddSecureCmd|ChatEdit_SendText'
check "event unregistering, secure hooks, attributes" 'UnregisterEvent|UnregisterAllEvents|hooksecurefunc|SetAttribute'
check "memory or native access" 'ReadProcess|(^|[^A-Za-z])ffi([^A-Za-z]|$)|(^|[^A-Za-z])bit\.'
check "writes to Blizzard zone text frames" 'ZoneTextFrame *=|SubZoneTextFrame *=|ZoneTextFrame:Set|SubZoneTextFrame:Set'

echo "--- SavedVariables directives"
grep -n "SavedVariables" Zoner.toc

echo "--- non-ASCII bytes in Lua files (0 expected)"
grep -nP '[^\x00-\x7F]' *.lua | wc -l

echo "--- global slash and debug-handle assignments"
grep -nE '^ *(SLASH_[A-Z0-9]+ *=|SlashCmdList\[|_G\.Zoner *=)' *.lua

echo "--- HookScript calls"
grep -nE ':HookScript\(' *.lua | cut -c1-120

echo "--- calls to the protected frame methods EnableMouse and SetFrameStrata"
grep -nE ':(EnableMouse|SetFrameStrata)\(' *.lua | cut -c1-120
