local _, addon = ...
local C = addon.Config

-- Tracks whether the Ancient Arts buff is up while its aura is hidden in combat.
-- Only positive readings are used. A missing reading falls through to the combo-point check.

local alertShownAt = nil
local alertHiddenAt = nil
local cooldownManagerWasActive = false
local cooldownManagerDroppedAt = nil
local cooldownManagerMatches = {}
-- Counts buff changes so a change after a cast was sent is found even within the same frame.
local changeCount, alertChange, cooldownManagerChange = 0, 0, 0

local function NextChange()
  changeCount = changeCount + 1
  return changeCount
end

local COOLDOWN_VIEWERS = { "BuffIconCooldownViewer", "BuffBarCooldownViewer" }

local function IsSecret(value)
  if type(issecretvalue) ~= "function" then
    return false
  end
  local ok, secret = pcall(issecretvalue, value)
  return ok and secret == true
end

local function PlainNumber(value)
  if IsSecret(value) or type(value) ~= "number" then
    return nil
  end
  return value
end

local function PlainTable(value)
  if IsSecret(value) or type(value) ~= "table" then
    return nil
  end
  if type(canaccesstable) == "function" then
    local ok, accessible = pcall(canaccesstable, value)
    if not ok or not accessible then
      return nil
    end
  end
  return value
end

local function IsAlertActive()
  if not alertShownAt then
    return false
  end
  -- The buff lasts 12 seconds. Expire a stale alert in case its hide event was missed.
  if GetTime() - alertShownAt > (C.ancientArtsBuffDurationSec or 12) + 0.5 then
    alertShownAt = nil
    return false
  end
  return true
end

function addon:OnSpellAlertShown(spellID)
  if PlainNumber(spellID) ~= C.ancientArtsBuffSpellID then
    return
  end
  alertShownAt = GetTime()
  alertChange = NextChange()
  alertHiddenAt = nil
  addon:DebugPrint("Ancient Arts alert shown")
end

function addon:OnSpellAlertHidden(spellID)
  if IsSecret(spellID) then
    return
  end
  -- A nil spell ID hides every alert.
  if spellID ~= nil and spellID ~= C.ancientArtsBuffSpellID then
    return
  end
  if alertShownAt then
    alertShownAt = nil
    alertHiddenAt = GetTime()
    alertChange = NextChange()
    addon:DebugPrint("Ancient Arts alert hidden")
  end
end

local function IsAncientArtsID(spellID)
  spellID = PlainNumber(spellID)
  return spellID ~= nil and (spellID == C.ancientArtsBuffSpellID or spellID == C.ancientArtsTalentSpellID)
end

local function IsAncientArtsCooldown(cooldownID, item)
  if cooldownManagerMatches[cooldownID] then
    return true
  end
  local info
  if C_CooldownViewer and C_CooldownViewer.GetCooldownViewerCooldownInfo then
    local ok, result = pcall(C_CooldownViewer.GetCooldownViewerCooldownInfo, cooldownID)
    info = ok and PlainTable(result)
  end
  if not info and item.GetCooldownInfo then
    local ok, result = pcall(item.GetCooldownInfo, item)
    info = ok and PlainTable(result)
  end
  if not info then
    return false
  end
  local match = IsAncientArtsID(info.spellID) or IsAncientArtsID(info.overrideSpellID) or IsAncientArtsID(info.overrideTooltipSpellID)
  local linked = PlainTable(info.linkedSpellIDs)
  if not match and linked then
    for _, spellID in ipairs(linked) do
      if IsAncientArtsID(spellID) then
        match = true
        break
      end
    end
  end
  -- Only matches are cached, because cooldown info can be incomplete right after login.
  if match then
    cooldownManagerMatches[cooldownID] = true
  end
  return match
end

local hookedItems = setmetatable({}, { __mode = "k" })

-- Record each change as it happens so a buff that comes and goes between polls is still seen.
local function WatchCooldownItem(item)
  if hookedItems[item] or type(hooksecurefunc) ~= "function" or type(item.OnActiveStateChanged) ~= "function" then
    return
  end
  hookedItems[item] = true
  pcall(hooksecurefunc, item, "OnActiveStateChanged", function()
    addon:TrackCooldownManager()
  end)
end

local function ReadCooldownViewer(viewer)
  -- A hidden viewer stops listening for aura changes, so its state can be stale.
  if not viewer:IsVisible() then
    return nil
  end
  if viewer.IsEditing and viewer:IsEditing() then
    return nil
  end
  local pool = viewer.itemFramePool
  if not pool then
    return nil
  end
  local state = nil
  for item in pool:EnumerateActive() do
    local cooldownID = PlainNumber(item:GetCooldownID())
    if cooldownID and IsAncientArtsCooldown(cooldownID, item) then
      WatchCooldownItem(item)
      local active = item:IsActive()
      if not IsSecret(active) then
        if active == true then
          return true
        end
        state = false
      end
    end
  end
  return state
end

-- true or false when a visible Cooldown Manager buff entry tracks Ancient Arts, otherwise nil.
local function ReadCooldownManager()
  local state = nil
  for _, name in ipairs(COOLDOWN_VIEWERS) do
    local viewer = _G[name]
    if viewer then
      local ok, active = pcall(ReadCooldownViewer, viewer)
      if ok and active == true then
        return true
      elseif ok and active == false then
        state = false
      end
    end
  end
  return state
end

function addon:TrackCooldownManager()
  local active = ReadCooldownManager() == true
  if cooldownManagerWasActive and not active then
    cooldownManagerDroppedAt = GetTime()
    cooldownManagerChange = NextChange()
  elseif active then
    cooldownManagerDroppedAt = nil
  end
  cooldownManagerWasActive = active
  return active
end

-- Returns the name of a signal showing Ancient Arts is up right now, or nil.
function addon:ReadAncientArtsSignal()
  if IsAlertActive() then
    return "ancient-arts-alert"
  end
  if self:TrackCooldownManager() then
    return "cooldown-manager"
  end
  return nil
end

function addon:MarkAncientArtsSignals()
  return changeCount
end

-- Finds a buff that was up after the cast was sent, even if the cast consumed it before
-- UNIT_SPELLCAST_SUCCEEDED arrived. Without a mark, a recent drop counts.
function addon:ReadRecentAncientArtsSignal(mark)
  local current = self:ReadAncientArtsSignal()
  if current then
    return current
  end
  local earliest = GetTime() - (C.ancientArtsConsumedGraceSec or 0.5)
  local function Consumed(at, change)
    return at ~= nil and at >= earliest and (mark == nil or change > mark)
  end
  if Consumed(alertHiddenAt, alertChange) then
    return "ancient-arts-alert"
  end
  if Consumed(cooldownManagerDroppedAt, cooldownManagerChange) then
    return "cooldown-manager"
  end
  return nil
end

function addon:DescribeAncientArtsSignals()
  return IsAlertActive(), ReadCooldownManager()
end
