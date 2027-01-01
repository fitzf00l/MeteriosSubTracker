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
  apexCount = 0,
  secretTechniqueCount = 0,
  apexWindowActive = false,
  apexWindowKind = nil,
  apexWindowName = nil,
}

local pendingSecretTechnique = nil
local apexResolveToken = 0
local lastCountedSecretTechniqueGUID = nil
local mythicDungeonInstanceID = nil
local mythicWindowClosed = false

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
  if type(issecretvalue) == "function" then
    local ok, secret = pcall(issecretvalue, spellID)
    if ok and secret then
      return nil
    end
  end
  if type(spellID) == "number" then
    return spellID > 0 and spellID or nil
  end
  if type(spellID) == "string" then
    return tonumber(spellID)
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

local function IsSecret(value)
  if type(issecretvalue) ~= "function" then
    return false
  end
  local ok, secret = pcall(issecretvalue, value)
  return ok and secret == true
end

local function ComboPointPowerType()
  if Enum and Enum.PowerType and Enum.PowerType.ComboPoints then
    return Enum.PowerType.ComboPoints
  end
  return 4
end

local function ReadPlayerComboPoints()
  if not UnitPower then
    return nil, nil
  end
  local powerType = ComboPointPowerType()
  local ok, current = pcall(UnitPower, "player", powerType)
  if not ok or type(current) ~= "number" or IsSecret(current) then
    return nil, nil
  end
  local maxPoints = nil
  if UnitPowerMax then
    local okMax, maxValue = pcall(UnitPowerMax, "player", powerType)
    if okMax and type(maxValue) == "number" and not IsSecret(maxValue) and maxValue > 0 then
      maxPoints = maxValue
    end
  end
  return current, maxPoints
end

-- true = buff present, false = buff absent, nil = aura state is not readable right now.
local function AncientArtsAuraMayBeSecret()
  local spellID = C.ancientArtsBuffSpellID
  if C_Secrets and C_Secrets.ShouldSpellAuraBeSecret then
    local ok, spellSecret = pcall(C_Secrets.ShouldSpellAuraBeSecret, spellID)
    if ok and spellSecret == true and not IsSecret(spellSecret) then
      return true
    end
    if ok and spellSecret == false then
      return false
    end
  end
  if C_Secrets and C_Secrets.ShouldAurasBeSecret then
    local ok, aurasSecret = pcall(C_Secrets.ShouldAurasBeSecret)
    if ok and aurasSecret == true and not IsSecret(aurasSecret) then
      return true
    end
  end
  return false
end

local function AncientArtsBuffState()
  local spellID = C.ancientArtsBuffSpellID
  if not (C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID) then
    return nil
  end
  local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, spellID)
  if not ok or IsSecret(aura) then
    return nil
  end
  if aura ~= nil then
    return true
  end
  -- A nil result is only trustworthy when this aura is allowed to be read.
  if AncientArtsAuraMayBeSecret() then
    return nil
  end
  return false
end

local function SafeInstanceInfo()
  if not GetInstanceInfo then
    return nil, nil, nil, nil
  end
  local ok, name, instanceType, difficultyID, _, _, _, _, instanceID = pcall(GetInstanceInfo)
  if not ok then
    return nil, nil, nil, nil
  end
  if IsSecret(name) then
    name = nil
  end
  if IsSecret(instanceType) then
    instanceType = nil
  end
  if IsSecret(difficultyID) then
    difficultyID = nil
  end
  if IsSecret(instanceID) then
    instanceID = nil
  end
  return instanceType, difficultyID, instanceID, name
end

local function IsChallengeModeActive()
  if not (C_ChallengeMode and C_ChallengeMode.IsChallengeModeActive) then
    return false
  end
  local ok, active = pcall(C_ChallengeMode.IsChallengeModeActive)
  return ok and active == true and not IsSecret(active)
end

local function IsMythicDungeonDifficulty(difficultyID)
  return difficultyID ~= nil and C.mythicDungeonDifficultyIDs[difficultyID] == true
end

local function RefreshApexHUD()
  if addon.UI and addon.UI.Refresh then
    addon.UI:Refresh(session, currentDance)
  end
end

local function BeginApexWindow(kind, name)
  session.apexCount = 0
  session.secretTechniqueCount = 0
  session.apexWindowActive = true
  session.apexWindowKind = kind
  session.apexWindowName = name
  pendingSecretTechnique = nil
  lastCountedSecretTechniqueGUID = nil
  DebugPrint("apex window start", kind, name or "")
  RefreshApexHUD()
end

local function EndApexWindow(reason)
  if not session.apexWindowActive then
    return
  end
  session.apexWindowActive = false
  pendingSecretTechnique = nil
  DebugPrint("apex window end", reason or "", session.apexCount, session.secretTechniqueCount)
  RefreshApexHUD()
end

local function FlashApexResult(apexed)
  if addon.UI and addon.UI.FlashApex then
    addon.UI:FlashApex(apexed)
  end
end

local function CountApexedSecretTechnique(source)
  if not session.apexWindowActive then
    return
  end
  session.apexCount = (session.apexCount or 0) + 1
  DebugPrint(
    "apexed Secret Technique",
    source or "",
    session.apexCount,
    session.secretTechniqueCount
  )
  RefreshApexHUD()
  FlashApexResult(true)
end

local function CountSecretTechniqueCast(castGUID)
  if not session.apexWindowActive then
    return
  end
  if castGUID and castGUID == lastCountedSecretTechniqueGUID then
    return
  end
  if castGUID then
    lastCountedSecretTechniqueGUID = castGUID
  end
  session.secretTechniqueCount = (session.secretTechniqueCount or 0) + 1
  DebugPrint("Secret Technique cast", session.apexCount, session.secretTechniqueCount)
  RefreshApexHUD()
end

local function FinishPendingSecretTechnique(pending)
  pending.resolved = true
  if pendingSecretTechnique == pending then
    pendingSecretTechnique = nil
  end
end

local function ResolvePendingSecretTechnique(token, isFinal)
  local pending = pendingSecretTechnique
  if not pending or pending.token ~= token or pending.resolved then
    return
  end

  if pending.buffSignal then
    FinishPendingSecretTechnique(pending)
    CountApexedSecretTechnique(pending.buffSignal)
    return
  end

  -- A successful Secret Technique spends all combo points unless Ancient Arts refills them.
  -- The spend can show up before the refill, so a miss is only called once the wait ends.
  local comboPoints = ReadPlayerComboPoints()
  if comboPoints == nil then
    if isFinal then
      FinishPendingSecretTechnique(pending)
      DebugPrint("apex unresolved: combo points unreadable")
    end
    return
  end

  if comboPoints == 0 then
    pending.sawSpend = true
  end
  local refilled = comboPoints > 0 and (pending.sawSpend or (pending.comboBefore ~= nil and comboPoints ~= pending.comboBefore))
  if not refilled and not isFinal then
    return
  end

  FinishPendingSecretTechnique(pending)
  if comboPoints > 0 then
    CountApexedSecretTechnique("combo-point-refill")
  else
    DebugPrint("Secret Technique spent combo points", "cp", comboPoints)
    FlashApexResult(false)
  end
end

local function ScheduleApexResolve(token)
  local delays = C.apexResolveDelaysSec or { 0, 0.05, 0.1, 0.2, 0.3, 0.4, 0.5 }
  for index, delay in ipairs(delays) do
    local isFinal = index == #delays
    if delay <= 0 or not (C_Timer and C_Timer.After) then
      ResolvePendingSecretTechnique(token, isFinal or not (C_Timer and C_Timer.After))
    else
      C_Timer.After(delay, function()
        ResolvePendingSecretTechnique(token, isFinal)
      end)
    end
  end
end

local function ReadAncientArtsSignal()
  local signal = addon:ReadAncientArtsSignal()
  if signal then
    return signal
  end
  if AncientArtsBuffState() == true then
    return "ancient-arts-buff"
  end
  return nil
end

local function NoteSecretTechniqueSent(spellID, castGUID)
  if spellID ~= C.secretTechniqueSpellID or not session.apexWindowActive then
    return
  end
  if pendingSecretTechnique and pendingSecretTechnique.succeeded then
    ResolvePendingSecretTechnique(pendingSecretTechnique.token, true)
  end
  local comboBefore = ReadPlayerComboPoints()
  apexResolveToken = apexResolveToken + 1
  pendingSecretTechnique = {
    token = apexResolveToken,
    castGUID = castGUID,
    buffSignal = ReadAncientArtsSignal(),
    signalMark = addon:MarkAncientArtsSignals(),
    comboBefore = comboBefore,
    resolved = false,
    succeeded = false,
  }
  DebugPrint("Secret Technique sent", "buff", pendingSecretTechnique.buffSignal or "none", "cp", comboBefore)
end

local function NoteSecretTechniqueSucceeded(spellID, castGUID)
  if spellID ~= C.secretTechniqueSpellID or not session.apexWindowActive then
    return
  end
  if castGUID and castGUID == lastCountedSecretTechniqueGUID then
    return
  end
  CountSecretTechniqueCast(castGUID)
  if pendingSecretTechnique and pendingSecretTechnique.succeeded then
    ResolvePendingSecretTechnique(pendingSecretTechnique.token, true)
  end
  if not pendingSecretTechnique or pendingSecretTechnique.resolved then
    apexResolveToken = apexResolveToken + 1
    pendingSecretTechnique = {
      token = apexResolveToken,
      castGUID = castGUID,
      comboBefore = nil,
      resolved = false,
    }
  end
  local pending = pendingSecretTechnique
  pending.succeeded = true
  if castGUID then
    pending.castGUID = castGUID
  end
  -- A queued cast can be sent before the previous builder applies Ancient Arts.
  if not pending.buffSignal then
    pending.buffSignal = addon:ReadRecentAncientArtsSignal(pending.signalMark) or ReadAncientArtsSignal()
  end
  DebugPrint("Secret Technique succeeded", "buff", pending.buffSignal or "none", "cp", (ReadPlayerComboPoints()))
  ScheduleApexResolve(pending.token)
end

local function ObservePendingComboPoints()
  local pending = pendingSecretTechnique
  if pending and pending.succeeded then
    ResolvePendingSecretTechnique(pending.token, false)
  end
end

local function IsEncounterInProgress()
  if C_InstanceEncounter and C_InstanceEncounter.IsEncounterInProgress then
    local ok, inProgress = pcall(C_InstanceEncounter.IsEncounterInProgress)
    if ok and inProgress == true and not IsSecret(inProgress) then
      return true
    end
  end
  local globalIsEncounterInProgress = _G.IsEncounterInProgress
  if type(globalIsEncounterInProgress) == "function" then
    local ok, inProgress = pcall(globalIsEncounterInProgress)
    return ok and inProgress == true and not IsSecret(inProgress)
  end
  return false
end

local function IsRaidEncounterDifficulty(difficultyID)
  return difficultyID ~= nil and C.raidEncounterDifficultyIDs[difficultyID] == true
end

local function SyncRaidEncounterWindow()
  local instanceType, difficultyID = SafeInstanceInfo()
  if instanceType ~= "raid" and not IsRaidEncounterDifficulty(difficultyID) then
    return
  end
  if IsEncounterInProgress() and not session.apexWindowActive then
    -- Reload mid-pull: resume counting. Earlier casts in this pull cannot be reconstructed.
    if session.apexWindowKind ~= "raid-encounter" then
      BeginApexWindow("raid-encounter", "Raid encounter")
    else
      session.apexWindowActive = true
      RefreshApexHUD()
    end
  end
end

local function SyncMythicDungeonWindow(reason)
  local instanceType, difficultyID, instanceID = SafeInstanceInfo()
  local challengeActive = IsChallengeModeActive()

  -- Keystone runs start counting at CHALLENGE_MODE_START, not while the key is being set.
  if challengeActive then
    if mythicWindowClosed then
      return
    end
    if not session.apexWindowActive or session.apexWindowKind ~= "mythic-dungeon" then
      -- Reload or zoning mid-key: start a fresh count. Earlier casts cannot be reconstructed.
      BeginApexWindow("mythic-dungeon", "Mythic+")
    end
    mythicDungeonInstanceID = instanceID
    return
  end

  if instanceType == "party" and difficultyID == 23 then
    if mythicDungeonInstanceID ~= instanceID or session.apexWindowKind ~= "mythic-dungeon" then
      mythicWindowClosed = false
      BeginApexWindow("mythic-dungeon", "Mythic dungeon")
    elseif not session.apexWindowActive and not mythicWindowClosed then
      session.apexWindowActive = true
      RefreshApexHUD()
    end
    mythicDungeonInstanceID = instanceID
    return
  end

  if session.apexWindowKind == "mythic-dungeon" and session.apexWindowActive then
    mythicDungeonInstanceID = nil
    mythicWindowClosed = true
    EndApexWindow(reason or "left-mythic-dungeon")
  elseif instanceType ~= "party" then
    mythicDungeonInstanceID = nil
    mythicWindowClosed = false
  end
end

local DUMMY_WINDOW_KIND = "training-dummy"
local DUMMY_OPENER_GRACE_SEC = 1.5
local playerInCombat = false
local dummyOpener = nil

local function UnitFlag(fn, ...)
  if type(fn) ~= "function" then
    return false
  end
  local ok, value = pcall(fn, ...)
  return ok and not IsSecret(value) and value == true
end

local function ReadUnitNpcID(unit)
  if type(UnitCreatureID) == "function" then
    local ok, creatureID = pcall(UnitCreatureID, unit)
    if ok and not IsSecret(creatureID) and type(creatureID) == "number" and creatureID > 0 then
      return creatureID
    end
  end
  if type(UnitGUID) ~= "function" then
    return nil
  end
  local ok, guid = pcall(UnitGUID, unit)
  if not ok or IsSecret(guid) or type(guid) ~= "string" then
    return nil
  end
  -- Creature-0-server-instance-zone-npcID-spawn. 12.1.7 leaves the NPC ID field readable.
  local unitType, npcID = guid:match("^(%a+)%-[^%-]*%-[^%-]*%-[^%-]*%-[^%-]*%-(%d+)%-")
  if unitType ~= "Creature" and unitType ~= "Vehicle" then
    return nil
  end
  return tonumber(npcID)
end

local function IsTrainingDummy(unit)
  if not UnitFlag(UnitExists, unit) then
    return false
  end
  if UnitFlag(UnitIsPlayer, unit) or UnitFlag(UnitPlayerControlled, unit) then
    return false
  end
  local npcID = ReadUnitNpcID(unit)
  if not npcID then
    return false
  end
  if C.trainingDummyNpcIDs and C.trainingDummyNpcIDs[npcID] then
    return true
  end
  if type(UnitName) ~= "function" or not C.trainingDummyNamePatterns then
    return false
  end
  local ok, name = pcall(UnitName, unit)
  if not ok or IsSecret(name) or type(name) ~= "string" then
    return false
  end
  name = name:lower()
  for _, pattern in ipairs(C.trainingDummyNamePatterns) do
    if name:find(pattern, 1, true) then
      return true
    end
  end
  return false
end

local function CurrentTrainingDummy()
  if UnitFlag(UnitExists, "target") then
    return IsTrainingDummy("target") and "target" or nil
  end
  -- Action targeting can attack a soft enemy without a hard target.
  if IsTrainingDummy("softenemy") then
    return "softenemy"
  end
  return nil
end

local function CanUseDummyWindow()
  if session.apexWindowActive then
    return false
  end
  if IsChallengeModeActive() then
    return false
  end
  local instanceType, difficultyID = SafeInstanceInfo()
  if instanceType == "raid" or instanceType == "party" or instanceType == "pvp" or instanceType == "arena" then
    return false
  end
  return not IsRaidEncounterDifficulty(difficultyID)
end

local function IsPlayerInCombat()
  if type(UnitAffectingCombat) == "function" then
    return UnitFlag(UnitAffectingCombat, "player")
  end
  return playerInCombat
end

local AdoptDummyOpener

local function TryBeginDummyWindow()
  if not CanUseDummyWindow() then
    return false
  end
  local unit = CurrentTrainingDummy()
  if not unit then
    return false
  end
  BeginApexWindow(DUMMY_WINDOW_KIND, "Training dummy")
  DebugPrint("training dummy detected", ReadUnitNpcID(unit))
  AdoptDummyOpener()
  return true
end

local function RememberDummyOpener(spellID, castGUID)
  if spellID ~= C.secretTechniqueSpellID or IsPlayerInCombat() then
    return
  end
  if not CanUseDummyWindow() or not CurrentTrainingDummy() then
    return
  end
  dummyOpener = {
    castGUID = castGUID,
    buffSignal = ReadAncientArtsSignal(),
    signalMark = addon:MarkAncientArtsSignals(),
    comboBefore = ReadPlayerComboPoints(),
    at = GetTime(),
    succeeded = false,
  }
end

local function NoteDummyOpenerSucceeded(spellID, castGUID)
  if spellID ~= C.secretTechniqueSpellID or not dummyOpener or session.apexWindowActive then
    return
  end
  if dummyOpener.castGUID and castGUID and dummyOpener.castGUID ~= castGUID then
    return
  end
  dummyOpener.succeeded = true
  dummyOpener.castGUID = castGUID or dummyOpener.castGUID
  if not dummyOpener.buffSignal then
    dummyOpener.buffSignal = addon:ReadRecentAncientArtsSignal(dummyOpener.signalMark) or ReadAncientArtsSignal()
  end
  dummyOpener.at = GetTime()
end

-- A Secret Technique that opens combat can be sent, and even succeed, before PLAYER_REGEN_DISABLED.
function AdoptDummyOpener()
  local opener = dummyOpener
  dummyOpener = nil
  if not opener or GetTime() - opener.at > DUMMY_OPENER_GRACE_SEC then
    return
  end
  apexResolveToken = apexResolveToken + 1
  pendingSecretTechnique = {
    token = apexResolveToken,
    castGUID = opener.castGUID,
    signalMark = opener.signalMark,
    buffSignal = opener.buffSignal,
    comboBefore = opener.comboBefore,
    resolved = false,
    succeeded = false,
  }
  if opener.succeeded then
    NoteSecretTechniqueSucceeded(C.secretTechniqueSpellID, opener.castGUID)
  end
end

local function OnPlayerEnterCombat()
  playerInCombat = true
  TryBeginDummyWindow()
  dummyOpener = nil
end

local function OnPlayerLeaveCombat()
  playerInCombat = false
  dummyOpener = nil
  if session.apexWindowKind == DUMMY_WINDOW_KIND and session.apexWindowActive then
    -- Finish classifying a cast that landed just before combat ended.
    if pendingSecretTechnique and pendingSecretTechnique.succeeded then
      ResolvePendingSecretTechnique(pendingSecretTechnique.token, true)
    end
    EndApexWindow("left-combat")
  end
end

local function SyncDummyWindow()
  if IsPlayerInCombat() then
    TryBeginDummyWindow()
  end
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

local function RefreshCurrentDanceGcdCap()
  if not currentDance then
    return
  end
  local auraSeconds = addon:ReadDanceAuraSeconds()
  if auraSeconds then
    currentDance.plannedSeconds = auraSeconds
  else
    -- Gaining haste during a dance can extend it, but losing haste does not shorten it.
    local estimate = addon:EstimateDanceSeconds(currentDance.firstDance)
    currentDance.plannedSeconds = math.max(currentDance.plannedSeconds, estimate)
  end
  local elapsed = GetTime() - (currentDance.startedAt or GetTime())
  local planned = math.max(elapsed, currentDance.plannedSeconds)
  currentDance.maxGCDs = addon:MaxGCDsInSeconds(planned)
  local cap = currentDance.maxGCDs
  if currentDance.gcdUsed and currentDance.gcdUsed > cap then
    currentDance.gcdUsed = cap
  end
end

local function StartDance(reason)
  if inShadowDance and currentDance then
    danceEndsAt = math.max(danceEndsAt, GetTime() + 1)
    RefreshCurrentDanceGcdCap()
    DebugPrint("extend dance", reason)
    addon.UI:OnCastUpdate(currentDance, session)
    return
  end

  local firstDance = addon:ConsumeFirstDance()
  local plannedSeconds = addon:ReadDanceAuraSeconds() or addon:EstimateDanceSeconds(firstDance)
  inShadowDance = true
  danceEndsAt = GetTime() + plannedSeconds
  lastGcdIncrementAt = 0
  currentDance = {
    gcdUsed = 0,
    casts = {},
    startedAt = GetTime(),
    reason = reason,
    firstDance = firstDance,
    plannedSeconds = plannedSeconds,
    maxGCDs = addon:MaxGCDsInSeconds(plannedSeconds),
  }
  DebugPrint(
    "dance started",
    reason,
    "form",
    GetShapeshiftFormIndex(),
    "seconds",
    string.format("%.2f", plannedSeconds),
    "maxGCD",
    currentDance.maxGCDs
  )
  addon.UI:OnDanceStart()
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
  danceEndsAt = math.max(danceEndsAt, now + currentDance.plannedSeconds)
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
  SyncDummyWindow()
  RememberDummyOpener(spellID, castGUID)
  NoteSecretTechniqueSent(spellID, castGUID)
  ApplyClassifiedCast(spellID, castGUID, "sent")
end

local function OnUnitSpellcastSucceeded(unit, castGUID, spellID)
  if unit ~= "player" then
    return
  end
  spellID = NormalizeSpellID(spellID)
  if not spellID then
    return
  end
  SyncDummyWindow()
  NoteDummyOpenerSucceeded(spellID, castGUID)
  NoteSecretTechniqueSucceeded(spellID, castGUID)
end

local function OnEncounterStart(_, encounterName, difficultyID)
  local instanceType, instanceDifficulty = SafeInstanceInfo()
  if IsSecret(difficultyID) then
    difficultyID = instanceDifficulty
  end
  local inRaid = instanceType == "raid" or IsRaidEncounterDifficulty(difficultyID) or IsRaidEncounterDifficulty(instanceDifficulty)
  if not inRaid then
    DebugPrint("encounter start ignored outside raid", encounterName or "", instanceType or "", difficultyID or "")
    return
  end
  if IsSecret(encounterName) then
    encounterName = nil
  end
  BeginApexWindow("raid-encounter", encounterName)
end

local function OnEncounterEnd()
  if session.apexWindowKind == "raid-encounter" then
    EndApexWindow("encounter-end")
  end
end

local function OnChallengeModeStart()
  mythicWindowClosed = false
  mythicDungeonInstanceID = select(3, SafeInstanceInfo())
  BeginApexWindow("mythic-dungeon", "Mythic+")
end

local function OnChallengeModeStop(reason)
  if session.apexWindowKind == "mythic-dungeon" then
    mythicWindowClosed = true
    EndApexWindow(reason)
  end
end

local function StartPoller()
  if pollTicker or not C_Timer or not C_Timer.NewTicker then
    return
  end

  local lastHasteSampleAt = 0
  pollTicker = C_Timer.NewTicker(C.auraPollIntervalSec, function()
    local shownCap = currentDance and currentDance.maxGCDs
    addon:TrackCooldownManager()
    SyncDanceState("poll")
    if inShadowDance and currentDance then
      RefreshCurrentDanceGcdCap()
      if shownCap and shownCap ~= currentDance.maxGCDs then
        addon.UI:OnCastUpdate(currentDance, session)
      end
    else
      local now = GetTime()
      if now - lastHasteSampleAt >= 1 then
        lastHasteSampleAt = now
        addon:SampleDanceHaste()
        addon:TrackFirstDance()
      end
    end
  end)
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterUnitEvent("UNIT_SPELLCAST_SENT", "player")
eventFrame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
eventFrame:RegisterUnitEvent("UNIT_AURA", "player")
eventFrame:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
eventFrame:RegisterEvent("UPDATE_SHAPESHIFT_FORMS")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
eventFrame:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
eventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
eventFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
eventFrame:RegisterEvent("ENCOUNTER_START")
eventFrame:RegisterEvent("ENCOUNTER_END")
eventFrame:RegisterEvent("CHALLENGE_MODE_START")
eventFrame:RegisterEvent("CHALLENGE_MODE_COMPLETED")
eventFrame:RegisterEvent("CHALLENGE_MODE_RESET")
eventFrame:RegisterEvent("SPELL_ACTIVATION_OVERLAY_SHOW")
eventFrame:RegisterEvent("SPELL_ACTIVATION_OVERLAY_HIDE")
eventFrame:RegisterUnitEvent("UNIT_POWER_UPDATE", "player")

local loadedAnnounced = false

local function OnAddonReady()
  addon.UI:EnsureInitialized()
  addon:SampleDanceHaste()
  addon:TrackFirstDance()
  StartPoller()
  SyncDanceState("ready")
  SyncMythicDungeonWindow("ready")
  SyncRaidEncounterWindow()
  playerInCombat = UnitFlag(UnitAffectingCombat, "player")
  if not playerInCombat and session.apexWindowKind == DUMMY_WINDOW_KIND and session.apexWindowActive then
    OnPlayerLeaveCombat()
  end
  SyncDummyWindow()
  addon.UI:Refresh(session, currentDance)
  if not loadedAnnounced then
    loadedAnnounced = true
    print("|cff9462ffMeteriosSubTracker|r loaded. Type /sdt for commands.")
  end
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
  if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
    OnAddonReady()
    addon.UI:OnEditModeLayoutsUpdated()
    return
  end

  if event == "ZONE_CHANGED_NEW_AREA" then
    SyncMythicDungeonWindow(event)
    return
  end

  if event == "UNIT_POWER_UPDATE" then
    local unit, powerType = ...
    if pendingSecretTechnique and unit == "player" and (IsSecret(powerType) or powerType == "COMBO_POINTS") then
      ObservePendingComboPoints()
    end
    return
  end

  if event == "SPELL_ACTIVATION_OVERLAY_SHOW" then
    addon:OnSpellAlertShown(...)
    return
  end

  if event == "SPELL_ACTIVATION_OVERLAY_HIDE" then
    addon:OnSpellAlertHidden(...)
    return
  end

  if event == "UNIT_SPELLCAST_SUCCEEDED" then
    OnUnitSpellcastSucceeded(...)
    return
  end

  if event == "ENCOUNTER_START" then
    OnEncounterStart(...)
    return
  end

  if event == "ENCOUNTER_END" then
    OnEncounterEnd(...)
    return
  end

  if event == "CHALLENGE_MODE_START" then
    OnChallengeModeStart(...)
    return
  end

  if event == "CHALLENGE_MODE_COMPLETED" then
    OnChallengeModeStop("challenge-completed")
    return
  end

  if event == "CHALLENGE_MODE_RESET" then
    OnChallengeModeStop("challenge-reset")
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
      if not inShadowDance and not IsShadowDanceBuffActive() then
        addon:TrackFirstDance()
      end
      SyncDanceState("unit-aura")
    end
    return
  end

  if event == "UPDATE_SHAPESHIFT_FORM" or event == "UPDATE_SHAPESHIFT_FORMS" then
    SyncDanceState(event)
    return
  end

  if event == "PLAYER_TARGET_CHANGED" then
    SyncDummyWindow()
    return
  end

  if event == "PLAYER_REGEN_DISABLED" then
    OnPlayerEnterCombat()
    SyncDanceState(event)
    return
  end

  if event == "PLAYER_REGEN_ENABLED" then
    OnPlayerLeaveCombat()
    SyncDanceState(event)
  end
end)

function addon:ResetSession()
  session.danceCount = 0
  session.totalGcdUsed = 0
  session.totalGcdCap = 0
  session.history = {}
  session.apexCount = 0
  session.secretTechniqueCount = 0
  session.apexWindowActive = false
  session.apexWindowKind = nil
  session.apexWindowName = nil
  pendingSecretTechnique = nil
  lastCountedSecretTechniqueGUID = nil
  mythicDungeonInstanceID = nil
  mythicWindowClosed = false
  inShadowDance = false
  currentDance = nil
  danceEndsAt = 0
  danceArmedUntil = 0
  lastDanceCastAt = -100
  lastGcdIncrementAt = 0
  dummyOpener = nil
  SyncMythicDungeonWindow("reset")
  SyncRaidEncounterWindow()
  SyncDummyWindow()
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
  DebugPrint(
    "apex:",
    "window:",
    session.apexWindowActive and (session.apexWindowKind or "") or "none",
    "target npc:",
    ReadUnitNpcID("target") or "unreadable",
    "dummy:",
    IsTrainingDummy("target")
  )
  local alert, cooldownManager = addon:DescribeAncientArtsSignals()
  DebugPrint(
    "Ancient Arts alert:",
    alert,
    "cooldown manager:",
    cooldownManager == nil and "unavailable" or cooldownManager,
    "aura:",
    tostring(AncientArtsBuffState())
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
  print("|cff9462ffMeteriosSubTracker|r commands: lock, unlock, toggle, reset, debug")
  local danceSeconds = addon:EstimateDanceSeconds(false)
  print(
    string.format(
      "Shadow Dance: GCDs used / GCDs that fit. Your estimated dance is %.2f sec, which fits %d GCDs.",
      danceSeconds,
      addon:MaxGCDsInSeconds(danceSeconds)
    )
  )
  print("Apex: apexed Secret Techniques / total Secret Techniques in the current raid encounter, Mythic dungeon, or training dummy session, shown like 5/6.")
  print("A training dummy session starts when you enter combat with a training dummy and resets the ratio. Leaving combat ends it and keeps the last ratio visible.")
  print("The Apex cell flashes green when a Secret Technique is apexed and red when it is not, then returns to its normal color.")
  if session.apexWindowName or (session.secretTechniqueCount or 0) > 0 or (session.apexCount or 0) > 0 then
    print(
      string.format(
        "Apexed Secret Techniques: %d/%d%s",
        session.apexCount or 0,
        session.secretTechniqueCount or 0,
        session.apexWindowActive and " (counting)" or ""
      )
    )
  end
end
