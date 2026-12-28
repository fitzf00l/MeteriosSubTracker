local _, addon = ...
local C = addon.Config.ui or {}

local UI = {}
addon.UI = UI

local frame
local db
local initialized = false
local widgets = {}
local editModeHooksInstalled = false
local apexFlash = nil
local apexFlashToken = 0

local ICON_SIZE = C.iconSize or 36
local ICON_GAP = C.iconGap or 6

local function EnsureDB()
  MeteriosSubTrackerDB = MeteriosSubTrackerDB or {}
  db = MeteriosSubTrackerDB
  db.point = db.point or "CENTER"
  db.x = db.x or 0
  db.y = db.y or 100
  db.locked = db.locked == nil and false or db.locked
  db.hidden = db.hidden or false
  db.scale = db.scale or 1
end

local function GetSpellIcon(spellID)
  if C_Spell and C_Spell.GetSpellTexture then
    local ok, tex = pcall(C_Spell.GetSpellTexture, spellID)
    if ok and tex then
      return tex
    end
  end
  if GetSpellTexture then
    return GetSpellTexture(spellID)
  end
  return 136116
end

local FONT = "Fonts\\FRIZQT__.TTF"

local function StyleOutlinedFontString(fs, size, outline)
  fs:SetFont(FONT, size, outline or "OUTLINE")
  fs:SetTextColor(1, 1, 1)
end

local function CreateDanceCell(parent, labelText)
  local cell = CreateFrame("Frame", nil, parent)
  cell:SetSize(ICON_SIZE, ICON_SIZE)

  local bg = cell:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0, 0, 0, 0.5)

  local icon = cell:CreateTexture(nil, "ARTWORK")
  icon:SetPoint("TOPLEFT", 1, -1)
  icon:SetPoint("BOTTOMRIGHT", -1, 1)
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

  local ratio = cell:CreateFontString(nil, "OVERLAY")
  ratio:SetPoint("CENTER", cell, "CENTER", 0, 0)
  StyleOutlinedFontString(ratio, 14, "THICKOUTLINE")

  local label = cell:CreateFontString(nil, "OVERLAY")
  label:SetPoint("TOPLEFT", cell, "TOPLEFT", 2, -2)
  StyleOutlinedFontString(label, 10, "OUTLINE")
  label:SetText(labelText)

  cell.bg = bg
  cell.icon = icon
  cell.ratio = ratio
  cell.label = label
  return cell
end

local function ApplyApexFlash(cell)
  if not cell then
    return
  end
  if apexFlash == "apexed" then
    cell.ratio:SetTextColor(0.2, 1, 0.25)
    cell.bg:SetColorTexture(0, 0.55, 0.1, 0.85)
  elseif apexFlash == "missed" then
    cell.ratio:SetTextColor(1, 0.2, 0.2)
    cell.bg:SetColorTexture(0.65, 0, 0, 0.85)
  else
    cell.ratio:SetTextColor(1, 1, 1)
    cell.bg:SetColorTexture(0, 0, 0, 0.5)
  end
end

local function SetCellRatio(cell, spellID, used, maxGCD, activeStyle, showZeroRatio)
  if not cell then
    return
  end
  cell.icon:SetTexture(GetSpellIcon(spellID))

  if showZeroRatio or (maxGCD and maxGCD > 0) then
    local text = string.format("%d/%d", used or 0, maxGCD or 0)
    cell.ratio:SetText(text)
    -- Two-digit ratios are wider than a single GCD count and need a slightly smaller face.
    if #text > 4 then
      StyleOutlinedFontString(cell.ratio, 11, "THICKOUTLINE")
    else
      StyleOutlinedFontString(cell.ratio, 14, "THICKOUTLINE")
    end
  else
    cell.ratio:SetText("—")
    StyleOutlinedFontString(cell.ratio, 14, "THICKOUTLINE")
  end

  cell.ratio:SetTextColor(1, 1, 1)

  cell.icon:SetDesaturated(false)
  cell.icon:SetAlpha(1)

  if activeStyle == "current" then
    cell.ratio:SetAlpha(1)
    cell.label:SetAlpha(1)
  elseif activeStyle == "last" then
    cell.ratio:SetAlpha(0.95)
    cell.label:SetAlpha(0.9)
  else
    cell.ratio:SetAlpha(0.75)
    cell.label:SetAlpha(0.75)
  end
end

local function IsInEditMode()
  if EditModeManagerFrame and EditModeManagerFrame.IsEditModeActive then
    return EditModeManagerFrame:IsEditModeActive()
  end
  return EditModeManagerFrame and EditModeManagerFrame:IsShown()
end

local function CanDrag()
  EnsureDB()
  return not db.locked or IsInEditMode()
end

local function PersistFramePosition()
  if not frame then
    return
  end
  local point, _, _, xOfs, yOfs = frame:GetPoint(1)
  if point then
    db.point = point
    db.x = xOfs
    db.y = yOfs
  end
end

local function ApplyInteractionState()
  if not frame then
    return
  end
  EnsureDB()
  local inEdit = IsInEditMode()
  frame:SetMovable(CanDrag())
  if inEdit then
    frame:SetFrameStrata("FULLSCREEN")
    frame:Raise()
  else
    frame:SetFrameStrata("MEDIUM")
  end
end

local function OnDragStartHandler()
  if not frame or not CanDrag() then
    return
  end
  frame:StartMoving()
end

local function OnDragStopHandler()
  if not frame then
    return
  end
  frame:StopMovingOrSizing()
  PersistFramePosition()
end

local function EnableDragOnFrame(target)
  target:EnableMouse(true)
  target:RegisterForDrag("LeftButton")
  target:SetScript("OnDragStart", OnDragStartHandler)
  target:SetScript("OnDragStop", OnDragStopHandler)
end

local function InstallEditModeHooks()
  if editModeHooksInstalled then
    ApplyInteractionState()
    return
  end
  editModeHooksInstalled = true

  local function onEditModeChanged()
    ApplyInteractionState()
  end

  if EventRegistry and EventRegistry.RegisterCallback then
    EventRegistry:RegisterCallback("EditMode.Enter", onEditModeChanged, "MeteriosSubTracker")
    EventRegistry:RegisterCallback("EditMode.Exit", onEditModeChanged, "MeteriosSubTracker")
  end

  if EditModeManagerFrame then
    EditModeManagerFrame:HookScript("OnShow", onEditModeChanged)
    EditModeManagerFrame:HookScript("OnHide", onEditModeChanged)
    hooksecurefunc(EditModeManagerFrame, "Show", onEditModeChanged)
    hooksecurefunc(EditModeManagerFrame, "Hide", onEditModeChanged)
    if EditModeManagerFrame.EnterEditMode then
      hooksecurefunc(EditModeManagerFrame, "EnterEditMode", onEditModeChanged)
    end
    if EditModeManagerFrame.ExitEditMode then
      hooksecurefunc(EditModeManagerFrame, "ExitEditMode", onEditModeChanged)
    end
  end

  ApplyInteractionState()
end

function UI:EnsureInitialized()
  if initialized then
    return
  end
  initialized = true
  EnsureDB()

  local panel = CreateFrame("Frame", "MeteriosSubTrackerFrame", UIParent)
  panel:SetFrameStrata("MEDIUM")
  panel:SetClampedToScreen(true)
  panel:SetScale(db.scale)
  panel:SetSize(ICON_SIZE * 3 + ICON_GAP * 2, ICON_SIZE)
  panel:SetPoint(db.point, UIParent, db.point, db.x, db.y)
  EnableDragOnFrame(panel)

  widgets.current = CreateDanceCell(panel, "N")
  widgets.current.label:SetText("Now")
  widgets.current:SetPoint("LEFT", panel, "LEFT", 0, 0)

  widgets.last = CreateDanceCell(panel, "L")
  widgets.last.label:SetText("Last")
  widgets.last:SetPoint("LEFT", widgets.current, "RIGHT", ICON_GAP, 0)

  widgets.apex = CreateDanceCell(panel, "A")
  widgets.apex.label:SetText("Apex")
  widgets.apex:SetPoint("LEFT", widgets.last, "RIGHT", ICON_GAP, 0)

  EnableDragOnFrame(widgets.current)
  EnableDragOnFrame(widgets.last)
  EnableDragOnFrame(widgets.apex)

  frame = panel
  ApplyInteractionState()

  if db.hidden then
    frame:Hide()
  else
    frame:Show()
  end

  InstallEditModeHooks()
  self:Refresh()
end

function UI:Refresh(session, currentDance)
  if not initialized then
    return
  end

  session = session or addon:GetSession()
  currentDance = currentDance or addon:GetCurrentDance()
  local active = addon:IsInShadowDance()
  local spellID = C.danceIconSpellID or 185422
  local defaultMax = addon:MaxGCDsInSeconds(addon.Config.shadowDanceDurationSec)

  local last = session.history and session.history[1]
  local lastUsed = last and last.gcdUsed or 0
  local lastMax = last and last.maxGCDs or 0

  if active and currentDance then
    local used = addon:GetDanceGcdUsed(currentDance)
    local maxGCD = currentDance.maxGCDs or defaultMax
    SetCellRatio(widgets.current, spellID, used, maxGCD, "current")
  else
    SetCellRatio(widgets.current, spellID, nil, nil, "idle")
  end

  if last then
    SetCellRatio(widgets.last, spellID, lastUsed, lastMax, "last")
  else
    SetCellRatio(widgets.last, spellID, nil, nil, "idle")
  end

  if not addon:IsApexTrackerEnabled() then
    widgets.apex:Hide()
    frame:SetSize(ICON_SIZE * 2 + ICON_GAP, ICON_SIZE)
    return
  end
  widgets.apex:Show()
  frame:SetSize(ICON_SIZE * 3 + ICON_GAP * 2, ICON_SIZE)

  local apexSpellID = C.secretTechniqueIconSpellID or 280719
  local apexStyle = "idle"
  local apexTotal = session.secretTechniqueCount or 0
  local showApexRatio = false
  if session.apexWindowActive then
    apexStyle = "current"
    showApexRatio = true
  elseif session.apexWindowKind or apexTotal > 0 or (session.apexCount or 0) > 0 then
    apexStyle = "last"
    showApexRatio = true
  end
  if showApexRatio then
    SetCellRatio(widgets.apex, apexSpellID, session.apexCount or 0, apexTotal, apexStyle, true)
  else
    SetCellRatio(widgets.apex, apexSpellID, nil, nil, "idle")
  end
  ApplyApexFlash(widgets.apex)
end

function UI:FlashApex(apexed)
  if not addon:IsApexTrackerEnabled() then
    return
  end
  self:EnsureInitialized()
  apexFlashToken = apexFlashToken + 1
  local token = apexFlashToken
  apexFlash = apexed and "apexed" or "missed"
  ApplyApexFlash(widgets.apex)
  local duration = addon.Config.apexFlashSec or 0.4
  if C_Timer and C_Timer.After then
    C_Timer.After(duration, function()
      if token ~= apexFlashToken then
        return
      end
      apexFlash = nil
      ApplyApexFlash(widgets.apex)
    end)
  else
    apexFlash = nil
    ApplyApexFlash(widgets.apex)
  end
end

function UI:OnDanceStart()
  self:Refresh()
end

function UI:OnCastUpdate()
  self:Refresh()
end

function UI:OnDanceEnd()
  self:Refresh()
end

function UI:SetLocked(locked)
  EnsureDB()
  db.locked = locked
  ApplyInteractionState()
  if frame and addon.DebugPrint then
    addon:DebugPrint(locked and "locked" or "unlocked")
  end
end

function UI:OnEditModeLayoutsUpdated()
  InstallEditModeHooks()
end

function UI:Toggle()
  self:EnsureInitialized()
  EnsureDB()
  db.hidden = not db.hidden
  if frame then
    if db.hidden then
      frame:Hide()
    else
      frame:Show()
    end
  end
end
