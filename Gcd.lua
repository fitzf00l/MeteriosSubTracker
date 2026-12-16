local _, addon = ...

local GCD_SPELL_ID = 61304
local DEFAULT_GCD = 1.5

local function NormalizeGcdDuration(duration)
  if type(duration) ~= "number" or duration <= 0 or duration >= 3 then
    return nil
  end
  return duration
end

function addon:GetGCDDuration()
  if C_Spell and C_Spell.GetSpellCooldownDuration then
    local ok, duration = pcall(C_Spell.GetSpellCooldownDuration, GCD_SPELL_ID)
    duration = NormalizeGcdDuration(duration)
    if duration then
      return duration
    end
  end

  if C_Spell and C_Spell.GetSpellCooldown then
    local ok, info = pcall(C_Spell.GetSpellCooldown, GCD_SPELL_ID)
    if ok and info then
      local duration = info.duration or info.rechargeDuration
      duration = NormalizeGcdDuration(duration)
      if duration then
        return duration
      end
    end
  end

  if GetSpellCooldown then
    local _, duration = GetSpellCooldown(GCD_SPELL_ID)
    duration = NormalizeGcdDuration(duration)
    if duration then
      return duration
    end
  end

  return DEFAULT_GCD
end

-- How many GCD slots fit in a window (first cast at t=0, then one every GCD).
function addon:MaxGCDsInSeconds(seconds)
  seconds = tonumber(seconds) or 0
  if seconds <= 0 then
    return 0
  end
  local gcd = self:GetGCDDuration()
  return math.max(1, math.floor(seconds / gcd + 1e-6) + 1)
end

function addon:GetDanceGcdUsed(dance)
  if not dance then
    return 0
  end
  if dance.gcdUsed ~= nil then
    return dance.gcdUsed
  end
  return (dance.generators or 0) + (dance.spenders or 0)
end

function addon:RefreshDanceGcdCap(dance, plannedSeconds)
  if not dance then
    return 0, 0
  end
  plannedSeconds = plannedSeconds or addon.Config.shadowDanceDurationSec
  dance.maxGCDs = self:MaxGCDsInSeconds(plannedSeconds)
  local used = self:GetDanceGcdUsed(dance)
  return used, dance.maxGCDs
end
