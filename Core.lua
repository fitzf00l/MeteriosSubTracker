local addonName, addon = ...
local C = addon.Config

local inShadowDance = false
local currentDance = nil
local danceEndsAt = 0
local danceArmedUntil = 0
local lastDanceCastAt = -100
local pollTicker = nil
local debugMode = false
local lastGcdIncrementAt = 0

local session = {
  danceCount = 0,
  totalGcdUsed = 0,
  totalGcdCap = 0,
  history = {},
}

local MAX_HISTORY = 20
local DANCE_CAST_DEDUP_SEC = 0.2

function addon:IsDebug()
  return debugMode
end

function addon:DebugPrint(...)
  if not debugMode then
    return
  end
  print("|cff9462ffMST debug:|r", ...)
end

local function DebugPrint(...)
  addon:DebugPrint(...)
end

local function NormalizeSpellID(spellID)
  if type(spellID) == "number" then
    return spellID > 0 and spellID or nil
  end
  if type(spellID) == "string" then
    return tonumber(spellID)
  end
  if type(issecretvalue) == "function" then
    local ok, secret = pcall(issecretvalue, spellID)
    if ok and secret then
      return nil
    end
  end
  return tonumber(spellID)
end

local function SpellDisplayName(spellID)
  if C_Spell and C_Spell.GetSpellName then
    local ok, name = pcall(C_Spell.GetSpellName, spellID)
    if ok and type(name) == "string" then
      return name
    end
  end
  if GetSpellInfo then
    return GetSpellInfo(spellID)
  end
  return nil
end

local function ClassifySpell(spellID)
  spellID = NormalizeSpellID(spellID)
  if not spellID or C.ignoreSpellIDs[spellID] then
    return nil
  end
  if C.generatorSpellIDs[spellID] then
    return "generator"
  end
  if C.spenderSpellIDs[spellID] then
    return "spender"
  end

  return nil
end

local function PushHistory(entry)
  table.insert(session.history, 1, entry)
  while #session.history > MAX_HISTORY do
    table.remove(session.history)
  end
end

local function GetShapeshiftFormIndex()
  if not GetShapeshiftForm then
    return nil
  end
  local ok, form = pcall(GetShapeshiftForm)
  if ok and type(form) == "number" then
    return form
  end
  return nil
end

local function IsShadowDanceFormActive()
  local form = GetShapeshiftFormIndex()
  return form == C.shadowDanceShapeshiftForm
end

local function PlayerHasShadowDanceAura()
  if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
    for spellID in pairs(C.shadowDanceSpellIDs) do
      if C_UnitAuras.GetPlayerAuraBySpellID(spellID) then
        return true
      end
    end
  end
  return false
end

local function IsShadowDanceBuffActive()
  return IsShadowDanceFormActive() or PlayerHasShadowDanceAura()
end

local function IsDanceWindowOpen()
  if not inShadowDance or not currentDance then
    return false
  end
  if IsShadowDanceBuffActive() then
    return true
  end
  return GetTime() <= danceArmedUntil
end

local function CanCountRotationGCD()
  return IsDanceWindowOpen()
end

local function StartDance(reason)
  if inShadowDance and currentDance then
    danceEndsAt = math.max(danceEndsAt, GetTime() + 1)
    RefreshCurrentDanceGcdCap()
    DebugPrint("extend dance", reason)
    addon.UI:OnCastUpdate(currentDance, session)
    return
  end

  inShadowDance = true
  danceEndsAt = GetTime() + C.shadowDanceDurationSec
  lastGcdIncrementAt = 0
  currentDance = {
    gcdUsed = 0,
    casts = {},
    startedAt = GetTime(),
    reason = reason,
    maxGCDs = addon:MaxGCDsInSeconds(C.shadowDanceDurationSec),
  }
  DebugPrint("dance started", reason, "form", GetShapeshiftFormIndex(), "maxGCD", currentDance.maxGCDs)
  addon.UI:OnDanceStart()
end

local function PlannedDanceSeconds()
  if not currentDance then
    return C.shadowDanceDurationSec
  end
  return math.max(C.shadowDanceDurationSec, danceEndsAt - currentDance.startedAt)
end

local function RefreshCurrentDanceGcdCap()
  if not currentDance then
    return
  end
  local elapsed = GetTime() - (currentDance.startedAt or GetTime())
  local planned = math.max(elapsed, C.shadowDanceDurationSec)
  currentDance.maxGCDs = addon:MaxGCDsInSeconds(planned)
  local cap = currentDance.maxGCDs
  if currentDance.gcdUsed and currentDance.gcdUsed > cap then
    currentDance.gcdUsed = cap
  end
end

local function EndDance()
  if not inShadowDance or not currentDance then
    inShadowDance = false
    currentDance = nil
    danceEndsAt = 0
    danceArmedUntil = 0
    return
  end

  inShadowDance = false
  danceEndsAt = 0
  danceArmedUntil = 0
  session.danceCount = session.danceCount + 1
  local duration = GetTime() - (currentDance.startedAt or GetTime())
  local maxGCDs = addon:MaxGCDsInSeconds(duration)
  local gcdUsed = math.min(addon:GetDanceGcdUsed(currentDance), maxGCDs)
  currentDance.gcdUsed = gcdUsed

  session.totalGcdUsed = session.totalGcdUsed + gcdUsed
  session.totalGcdCap = session.totalGcdCap + maxGCDs

  local entry = {
    index = session.danceCount,
    gcdUsed = gcdUsed,
    maxGCDs = maxGCDs,
    duration = duration,
    casts = currentDance.casts,
  }
  PushHistory(entry)
  addon.UI:OnDanceEnd(entry, session)

  if C.chatSummaryOnDanceEnd and debugMode then
    DebugPrint(
      string.format(
        "Shadow Dance #%d — %d/%d GCDs",
        entry.index,
        entry.gcdUsed,
        entry.maxGCDs
      )
    )
  end

  DebugPrint("dance ended", entry.gcdUsed, entry.maxGCDs)
  currentDance = nil
end

local function SyncDanceState(reason)
  local now = GetTime()
  local buffActive = IsShadowDanceBuffActive()

  if buffActive then
    if not inShadowDance then
      StartDance(reason or "shapeshift-form")
    else
      danceArmedUntil = 0
      danceEndsAt = math.max(danceEndsAt, now + 0.5)
      RefreshCurrentDanceGcdCap()
    end
    return
  end

  if inShadowDance then
    if now <= danceArmedUntil then
      return
    end
    EndDance()
  end
end

local function ArmShadowDanceCast(spellID)
  local now = GetTime()
  if now - lastDanceCastAt <= DANCE_CAST_DEDUP_SEC then
    return
  end
  lastDanceCastAt = now
  danceArmedUntil = now + C.shadowDanceArmSec
  if not inShadowDance or not currentDance then
    StartDance("dance-cast")
  end
  danceEndsAt = math.max(danceEndsAt, now + C.shadowDanceDurationSec)
  DebugPrint("dance cast armed", spellID, "form", GetShapeshiftFormIndex())
  SyncDanceState("dance-cast")
end

local function RecordDanceCast(spellID, source)
  if not CanCountRotationGCD() then
    DebugPrint("ignored outside SD buff", source, spellID, SpellDisplayName(spellID) or "")
    return
  end

  local kind = ClassifySpell(spellID)
  if not kind then
    DebugPrint("unclassified", source, spellID, SpellDisplayName(spellID) or "")
    return
  end

  local now = GetTime()
  local minGap = math.max(0.4, addon:GetGCDDuration() * 0.92)
  if now - lastGcdIncrementAt < minGap then
    DebugPrint("gcd dedupe (<1 GCD)", source, spellID, minGap, SpellDisplayName(spellID) or "")
    return
  end
  lastGcdIncrementAt = now

  currentDance.gcdUsed = (currentDance.gcdUsed or 0) + 1

  danceEndsAt = math.max(danceEndsAt, now + 2)
  RefreshCurrentDanceGcdCap()
  table.insert(currentDance.casts, { kind = kind, spellID = spellID })
  addon.UI:OnCastUpdate(currentDance, session)
end

local function ApplyClassifiedCast(spellID, castGUID, source)
  if source ~= "sent" then
    return
  end

  spellID = NormalizeSpellID(spellID)
  if not spellID then
    DebugPrint("cast missing spellID", source, castGUID)
    return
  end

  DebugPrint(source, spellID, SpellDisplayName(spellID) or "")

  if spellID == C.shadowDanceCastSpellID or C.shadowDanceSpellIDs[spellID] then
    ArmShadowDanceCast(spellID)
    return
  end

  if not CanCountRotationGCD() then
    return
  end

  RecordDanceCast(spellID, source)
end

local function OnUnitSpellcastSent(unit, _, castGUID, spellID)
  if unit ~= "player" then
    return
  end
  spellID = NormalizeSpellID(spellID)
  ApplyClassifiedCast(spellID, castGUID, "sent")
end

local function StartPoller()
  if pollTicker or not C_Timer or not C_Timer.NewTicker then
    return
  end

  pollTicker = C_Timer.NewTicker(C.auraPollIntervalSec, function()
    SyncDanceState("poll")
    if inShadowDance then
      RefreshCurrentDanceGcdCap()
    end
  end)
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterUnitEvent("UNIT_SPELLCAST_SENT", "player")
eventFrame:RegisterUnitEvent("UNIT_AURA", "player")
eventFrame:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
eventFrame:RegisterEvent("UPDATE_SHAPESHIFT_FORMS")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
eventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")

local function OnAddonReady()
  addon.UI:EnsureInitialized()
  StartPoller()
  SyncDanceState("ready")
  addon.UI:Refresh(session, currentDance)
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
  if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
    OnAddonReady()
    addon.UI:OnEditModeLayoutsUpdated()
    return
  end

  if event == "EDIT_MODE_LAYOUTS_UPDATED" then
    addon.UI:OnEditModeLayoutsUpdated()
    return
  end

  if event == "UNIT_SPELLCAST_SENT" then
    OnUnitSpellcastSent(...)
    return
  end

  if event == "UNIT_AURA" then
    local unit = ...
    if unit == "player" then
      SyncDanceState("unit-aura")
    end
    return
  end

  if event == "UPDATE_SHAPESHIFT_FORM" or event == "UPDATE_SHAPESHIFT_FORMS" then
    SyncDanceState(event)
    return
  end

  if event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
    SyncDanceState(event)
  end
end)

function addon:ResetSession()
  session.danceCount = 0
  session.totalGcdUsed = 0
  session.totalGcdCap = 0
  session.history = {}
  inShadowDance = false
  currentDance = nil
  danceEndsAt = 0
  danceArmedUntil = 0
  lastDanceCastAt = -100
  lastGcdIncrementAt = 0
  self.UI:Refresh(session, nil)
end

function addon:GetSession()
  return session
end

function addon:GetCurrentDance()
  return currentDance
end

function addon:IsInShadowDance()
  return IsDanceWindowOpen()
end

function addon:SetDebug(enabled)
  debugMode = enabled
  if not enabled then
    return
  end
  DebugPrint("debug on")
  DebugPrint(
    "form:",
    GetShapeshiftFormIndex(),
    "aura:",
    PlayerHasShadowDanceAura(),
    "armed:",
    GetTime() <= danceArmedUntil,
    "timer:",
    GetTime() < danceEndsAt
  )
end

SLASH_METERIOSSUBTRACKER1 = "/sdt"
SLASH_METERIOSSUBTRACKER2 = "/meteriossubtracker"
local function TrimMsg(msg)
  return (msg or ""):match("^%s*(.-)%s*$"):lower()
end

SlashCmdList["METERIOSSUBTRACKER"] = function(msg)
  msg = TrimMsg(msg)
  if msg == "reset" then
    addon:ResetSession()
    addon:DebugPrint("session reset")
    return
  end
  if msg == "debug" then
    addon:SetDebug(not debugMode)
    return
  end
  if msg == "lock" then
    addon.UI:SetLocked(true)
    return
  end
  if msg == "unlock" then
    addon.UI:SetLocked(false)
    return
  end
  if msg == "toggle" then
    addon.UI:Toggle()
    return
  end
  addon:DebugPrint("commands: lock, unlock, toggle, reset, debug")
end
