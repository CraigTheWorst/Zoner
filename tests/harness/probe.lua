-- Observation helpers shared by the scenario files (HARNESS-ONLY). The spies call
-- through to the real add-on functions; they only record.
local P = {}

local function copy(source)
  local clone = {}
  for key, value in pairs(source) do clone[key] = value end
  return clone
end

-- Records every Announcer.Show/Hide and Rules.Decide call, then calls through.
function P.spy(client)
  local ns = client.ns
  local spy = { shows = {}, hides = {}, decides = {} }
  local show, hide, decide = ns.Announcer.Show, ns.Announcer.Hide, ns.Rules.Decide
  ns.Announcer.Show = function(payload)
    spy.shows[#spy.shows + 1] = copy(payload)
    return show(payload)
  end
  ns.Announcer.Hide = function(instant)
    spy.hides[#spy.hides + 1] = instant
    return hide(instant)
  end
  ns.Rules.Decide = function(settings, info, kind, state, env)
    local shown, reason = decide(settings, info, kind, state, env)
    spy.decides[#spy.decides + 1] = { zone = info and info.zone, kind = kind, show = shown, reason = reason,
      now = client.now, env = copy(env or {}) }
    return shown, reason
  end
  function spy:clear() self.shows, self.hides, self.decides = {}, {}, {} end
  function spy:lastReason() local last = self.decides[#self.decides]; return last and last.reason end
  return spy
end

-- Visible, non-empty FontString texts of the announcement frame, in creation order.
function P.texts(client)
  local list = {}
  local frame = P.announcerFrame(client)
  if not frame then return list end
  for _, child in ipairs(frame.children) do
    if child.kind == "FontString" and child.text ~= "" and child:IsVisible() then
      list[#list + 1] = child.text
    end
  end
  return list
end

function P.hasText(client, wanted)
  for _, text in ipairs(P.texts(client)) do
    if text == wanted then return true end
  end
  return false
end

-- The announcement frame: the add-on-owned Frame under UIParent with the most
-- FontString children (the Settings launcher canvas has only one).
function P.announcerFrame(client)
  local best, bestCount = nil, 0
  for _, object in ipairs(client.objects) do
    if object.kind == "Frame" and object.owned and object.parent == client.env.UIParent then
      local count = 0
      for _, child in ipairs(object.children) do
        if child.kind == "FontString" then count = count + 1 end
      end
      if count > bestCount then best, bestCount = object, count end
    end
  end
  if bestCount >= 4 then return best end
end

-- Runs a full announcement to completion and returns the clock it took.
function P.finishAnnouncement(client)
  local start = client.now
  client:advance(30)
  return client.now - start
end

-- Client with spies installed BEFORE the boot events, so the login announcement
-- is observed too. opts.noBoot leaves the boot to the caller.
function P.world(T, opts)
  opts = opts or {}
  local wantBoot = not opts.noBoot
  local options = {}
  for key, value in pairs(opts) do options[key] = value end
  options.noBoot = true
  local client = T.start(options)
  local spy = P.spy(client)
  if wantBoot then client:boot(opts.reload) end
  return client, spy
end

return P
