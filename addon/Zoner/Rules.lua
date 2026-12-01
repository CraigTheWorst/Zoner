local ADDON, ns = ...

-- Pure decision logic: no frames, no client calls, no globals. Everything it
-- needs arrives as arguments, which keeps every branch unit-testable.
local Rules = {}
ns.Rules = Rules

-- Visit key for an announcement: the zone key, extended by the subzone name for
-- subzone announcements so each subzone has its own history and cooldown.
function Rules.Key(info, kind)
  if kind == "subzone" then
    return info.key .. "/" .. info.subzone
  end
  return info.key
end

local function hasKey(info)
  return type(info) == "table" and type(info.key) == "string" and info.key ~= ""
end

-- Decide(settings, info, kind, state, env) -> show, reason
-- Checks run in the order of the reason list in docs/CONTRACT.md, so the reason
-- reported by /zoner status is always the first rule that stopped the
-- announcement. Suppressed announcements are dropped, never queued.
function Rules.Decide(settings, info, kind, state, env)
  if settings.mode == "disabled" then
    return false, "disabled"
  end
  if not hasKey(info) or (kind ~= "zone" and kind ~= "subzone") then
    return false, "no-info"
  end
  if kind == "subzone" then
    if not settings.subzones then
      return false, "subzones-off"
    end
    if type(info.subzone) ~= "string" or info.subzone == "" then
      return false, "no-info"
    end
  end

  env = env or {}
  local instanceType = env.instanceType
  if settings.suppressCombat and env.inCombat then
    return false, "combat"
  end
  if settings.suppressRaid and instanceType == "raid" then
    return false, "raid"
  end
  if settings.suppressDungeon and instanceType == "party" then
    return false, "dungeon"
  end
  -- instanceType "pvp"/"arena" backs up the activity flags: if the two disagree
  -- mid-transition, the safer answer is to stay quiet.
  if settings.suppressBattleground and (env.isBattleground or instanceType == "pvp") then
    return false, "battleground"
  end
  if settings.suppressArena and (env.isArena or instanceType == "arena") then
    return false, "arena"
  end

  local key = Rules.Key(info, kind)
  if settings.frequency == "session" and state.session and state.session[key] then
    return false, "frequency-session"
  end
  if settings.frequency == "character" and state.charVisited and state.charVisited[key] then
    return false, "frequency-character"
  end

  local cooldown = settings.cooldown
  local lastShown = state.lastShown and state.lastShown[key]
  if cooldown and cooldown > 0 and lastShown then
    local elapsed = state.now - lastShown
    -- A negative elapsed time (clock reset) must not freeze the zone forever.
    if elapsed >= 0 and elapsed < cooldown then
      return false, "cooldown"
    end
  end

  return true, "ok"
end

-- Records that an announcement was actually shown. Called only after the
-- Announcer accepted it, so a suppressed or dropped announcement never burns a
-- "first visit". All three memories are always written, so changing the
-- frequency setting later still sees an honest history.
function Rules.Commit(settings, info, kind, state)
  local key = Rules.Key(info, kind)
  state.session = state.session or {}
  state.lastShown = state.lastShown or {}
  state.charVisited = state.charVisited or {}
  state.session[key] = true
  state.charVisited[key] = true
  state.lastShown[key] = state.now
end

-- Forgets what this session has seen, including cooldown timestamps. The
-- persisted per-character history is not touched here.
function Rules.ResetSession(state)
  state.session = {}
  state.lastShown = {}
end
