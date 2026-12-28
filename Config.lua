local addonName, addon = ...

addon.Config = {
  shadowDanceCastSpellID = 185313,
  shadowDanceDurationSec = 8,
  shadowDanceShapeshiftForm = 2,
  shadowDanceArmSec = 2.5,

  shadowDanceSpellIDs = {
    [185313] = true,
    [185422] = true,
  },

  generatorSpellIDs = {
    [185438] = true, -- Shadowstrike
    [53] = true, -- Backstab
    [197835] = true, -- Shuriken Storm (212743 is a duplicate combat event — not a GCD)
    [114014] = true, -- Shuriken Toss
    [1833] = true, -- Cheap Shot
    [426573] = true, -- Goremaw's Bite
    [426591] = true, -- Goremaw's Bite (Midnight log ID)
  },

  -- The Apex tracker is only enabled on this player character.
  apexCharacterName = "Meterio",

  -- Secret Technique player cast. 280720 / 282449 / 1269560 are damage hits, not the cast.
  secretTechniqueSpellID = 280719,

  -- Ancient Arts rank 4 buff: next damaging finisher expends Shadow Techniques and refills combo points.
  -- Passive talent that grants the buff is 1268939; the buff players see is 1269163.
  ancientArtsBuffSpellID = 1269163,
  apexResolveDelaysSec = { 0, 0.05, 0.15, 0.3 },
  -- How long the Apex cell stays green or red after a classified Secret Technique.
  apexFlashSec = 0.4,

  -- Mythic Keystone and non-keystone Mythic dungeons.
  mythicDungeonDifficultyIDs = {
    [8] = true,
    [23] = true,
  },

  -- Raid encounter difficulties: Normal, Heroic, Mythic, LFR, Mythic flex.
  raidEncounterDifficultyIDs = {
    [14] = true,
    [15] = true,
    [16] = true,
    [17] = true,
    [233] = true,
  },

  spenderSpellIDs = {
    [2098] = true, -- Eviscerate (legacy)
    [196819] = true, -- Eviscerate (Subtlety / Midnight)
    [328530] = true, -- Eviscerate (retail rank)
    [280719] = true, -- Secret Technique
    [319175] = true, -- Black Powder
    [1943] = true, -- Rupture
    [5171] = true, -- Slice and Dice
    [408] = true, -- Kidney Shot
    [441776] = true, -- Coup de Grace
    [441144] = true, -- Coup de Grace (alt)
  },

  -- Classification uses spell ID tables only (no name matching — avoids counting proc/tick spells).

  ignoreSpellIDs = {
    [212743] = true, -- Shuriken Storm duplicate event
    [185313] = true,
    [185422] = true,
    [1784] = true,
    [115191] = true,
    [282449] = true, -- Secret Technique tick (not a separate cast)
    [319190] = true, -- Black Powder damage tick
    [1269565] = true, -- Black Powder damage tick
    [1269205] = true, -- Eviscerate damage tick
    [462241] = true, -- Eviscerate (Coup de Grace) tick
    [462242] = true,
    [462243] = true,
    [462244] = true,
    [462247] = true,
    [462248] = true,
  },

  chatSummaryOnDanceEnd = true,
  auraPollIntervalSec = 0.15,

  ui = {
    iconSize = 36,
    iconGap = 6,
    danceIconSpellID = 185422,
    generatorIconSpellID = 197835,
    spenderIconSpellID = 196819,
    secretTechniqueIconSpellID = 280719,
  },
}
