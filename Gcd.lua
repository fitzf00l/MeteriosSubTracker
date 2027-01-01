local _, addon = ...

local GCD_SPELL_ID = 61304
local DEFAULT_GCD = 1.0
local HASTE_RATING_INDEX = CR_HASTE_MELEE or 18

local cachedHastePercent = nil
local firstDanceReady = false

local function IsSecret(value)
  if type(issecretvalue) ~= "function" then
    return false
  end
  local ok, secret = pcall(issecretvalue, value)
  return ok and secret == true
end

local function ReadableNumber(value)
  if IsSecret(value) or type(value) ~= "number" then
    return nil
  end
  return value
end

local function NormalizeGcdDuration(duration)
  duration = ReadableNumber(duration)
  if not duration or duration <= 0 or duration >= 3 then
    return nil
  end
  return duration
end

local function ReadDurationObject(durationObject)
  if IsSecret(durationObject) then
    return nil
  end
  local kind = type(durationObject)
  if kind ~= "table" and kind ~= "userdata" then
    return nil
  end
  if durationObject.HasSecretValues then
    local ok, secret = pcall(durationObject.HasSecretValues, durationObject)
    if not ok or secret then
      return nil
    end
  end
  if not durationObject.GetTotalDuration then
    return nil
  end
  local ok, total = pcall(durationObject.GetTotalDuration, durationObject)
  if ok then
    return NormalizeGcdDuration(total)
  end
  return nil
end

function addon:GetGCDDuration()
  if C_Spell and C_Spell.GetSpellCooldownDuration then
    local ok, durationObject = pcall(C_Spell.GetSpellCooldownDuration, GCD_SPELL_ID)
    local duration = ok and ReadDurationObject(durationObject)
    if duration then
      return duration
    end
  end

  if C_Spell and C_Spell.GetSpellCooldown then
    local ok, info = pcall(C_Spell.GetSpellCooldown, GCD_SPELL_ID)
    if ok and not IsSecret(info) and info then
      local duration = NormalizeGcdDuration(info.duration)
      if duration then
        return duration
      end
    end
  end

  if GetSpellCooldown then
    local ok, _, duration = pcall(GetSpellCooldown, GCD_SPELL_ID)
    duration = ok and NormalizeGcdDuration(duration)
    if duration then
      return duration
    end
  end

  return DEFAULT_GCD
end

-- How many GCD slots fit in a window (first cast at t=0, then one every GCD).
-- A cast landing exactly when the window ends does not fit.
function addon:MaxGCDsInSeconds(seconds)
  seconds = tonumber(seconds) or 0
  if seconds <= 0 then
    return 0
  end
  local gcd = self:GetGCDDuration()
  return math.max(1, math.ceil(seconds / gcd - 1e-6))
end

local function CharacterKey()
  if not UnitGUID then
    return nil
  end
  local ok, guid = pcall(UnitGUID, "player")
  if ok and not IsSecret(guid) and type(guid) == "string" then
    return guid
  end
  return nil
end

local function ReadLiveHastePercent()
  if not GetCombatRatingBonus then
    return nil
  end
  local ok, bonus = pcall(GetCombatRatingBonus, HASTE_RATING_INDEX)
  bonus = ok and ReadableNumber(bonus)
  if not bonus then
    return nil
  end
  bonus = math.max(0, bonus)
  cachedHastePercent = bonus
  local key = CharacterKey()
  if key and MeteriosSubTrackerDB then
    MeteriosSubTrackerDB.hastePercentByCharacter = MeteriosSubTrackerDB.hastePercentByCharacter or {}
    MeteriosSubTrackerDB.hastePercentByCharacter[key] = bonus
  end
  return bonus
end

local function CachedHastePercent()
  if cachedHastePercent then
    return cachedHastePercent
  end
  local key = CharacterKey()
  local saved = key and MeteriosSubTrackerDB and MeteriosSubTrackerDB.hastePercentByCharacter
  return saved and ReadableNumber(saved[key]) or nil
end

local function ReadPlayerAura(spellID)
  if not (C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID) then
    return nil, false
  end
  local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, spellID)
  if not ok or IsSecret(aura) then
    return nil, false
  end
  if aura then
    return aura, true
  end
  if C_Secrets and C_Secrets.ShouldSpellAuraBeSecret then
    local okSecret, secret = pcall(C_Secrets.ShouldSpellAuraBeSecret, spellID)
    if not okSecret or IsSecret(secret) or secret then
      return nil, false
    end
  elseif C_Secrets and C_Secrets.ShouldAurasBeSecret then
    local okSecret, secret = pcall(C_Secrets.ShouldAurasBeSecret)
    if not okSecret or IsSecret(secret) or secret then
      return nil, false
    end
  end
  return nil, true
end

local function KnowsDeepeningShadows()
  local spellID = addon.Config.deepeningShadowsSpellID
  local check = (C_SpellBook and C_SpellBook.IsSpellKnown) or IsPlayerSpell
  if not check then
    return false
  end
  local ok, known = pcall(check, spellID)
  return ok and not IsSecret(known) and known == true
end

function addon:SampleDanceHaste()
  ReadLiveHastePercent()
end

-- Remember whether The First Dance is up before the next Shadow Dance consumes it.
function addon:TrackFirstDance()
  local aura, readable = ReadPlayerAura(addon.Config.firstDanceBuffSpellID)
  if readable then
    firstDanceReady = aura ~= nil
  end
end

function addon:ConsumeFirstDance()
  -- The buff may already be gone if the dance was detected after it started.
  local ready = firstDanceReady or ReadPlayerAura(addon.Config.firstDanceBuffSpellID) ~= nil
  firstDanceReady = false
  return ready
end

-- Haste is secret during restricted combat, so reuse the last readable value.
function addon:GetDanceHastePercent()
  return ReadLiveHastePercent() or CachedHastePercent() or 0
end

function addon:EstimateDanceSeconds(withFirstDance)
  local C = addon.Config
  local seconds = C.shadowDanceDurationSec
  if withFirstDance then
    seconds = seconds + C.firstDanceBonusSec
  end
  if KnowsDeepeningShadows() then
    seconds = seconds * (1 + C.deepeningShadowsHasteScale * self:GetDanceHastePercent() / 100)
  end
  return seconds
end

-- Exact Shadow Dance length when the aura can be read.
function addon:ReadDanceAuraSeconds()
  for spellID in pairs(addon.Config.shadowDanceSpellIDs) do
    local aura = ReadPlayerAura(spellID)
    local duration = aura and ReadableNumber(aura.duration)
    if duration and duration >= addon.Config.shadowDanceDurationSec - 0.01 then
      return duration
    end
  end
  return nil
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
