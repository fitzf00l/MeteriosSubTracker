local addonName, addon = ...

addon.Config = {
  shadowDanceCastSpellID = 185313,
  shadowDanceDurationSec = 6,

  -- Deepening Shadows extends Shadow Dance by 150% of the haste from rating.
  deepeningShadowsSpellID = 185314,
  deepeningShadowsHasteScale = 1.5,
  -- The First Dance buff adds 4 seconds before Deepening Shadows applies.
  firstDanceBuffSpellID = 470678,
  firstDanceBonusSec = 4,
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

  -- Secret Technique player cast. 280720 / 282449 / 1269560 are damage hits, not the cast.
  secretTechniqueSpellID = 280719,

  -- Ancient Arts rank 4 buff: next damaging finisher expends Shadow Techniques and refills combo points.
  -- Passive talent that grants the buff is 1268939; the buff players see is 1269163.
  ancientArtsBuffSpellID = 1269163,
  -- Cooldown Manager lists the Ancient Arts buff under this talent ID.
  ancientArtsTalentSpellID = 1268932,
  ancientArtsBuffDurationSec = 12,
  ancientArtsConsumedGraceSec = 0.5,
  -- When no buff signal is seen, wait this long for a combo-point refill before calling a miss.
  -- Kept below the 1 second rogue GCD so the next builder is not mistaken for a refill.
  apexResolveDelaysSec = { 0, 0.05, 0.1, 0.2, 0.3, 0.4, 0.5 },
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

-- Training dummy NPC IDs. NPC IDs work on every client locale.
-- Includes Silvermoon (243166-243214), Dornogal, Valdrakken, and the older capital dummies.
addon.Config.trainingDummyNpcIDs = {}
for _, npcID in ipairs({
  4952, 5652, 17578, 18504, 24792, 25225, 25297, 30527, 31144, 31146,
  32541, 32542, 32543, 32545, 32546, 32666, 32667, 42328, 44171, 44389,
  44548, 44614, 44703, 44794, 44820, 44848, 44937, 46647, 48304, 60197,
  64446, 67127, 70245, 79414, 79987, 83545, 83546, 83547, 83558, 83571,
  83573, 83574, 83576, 87317, 87318, 87320, 87321, 87322, 87329, 87760,
  87761, 87762, 88288, 88289, 88314, 88316, 88835, 88836, 88837, 88906,
  88967, 89078, 89321, 92164, 92165, 92166, 92167, 92168, 92169, 93828,
  96442, 97668, 98581, 104770, 107104, 107557, 108420, 109066, 109067, 109084,
  109090, 109094, 109095, 109096, 109097, 109595, 111824, 113858, 113859, 113860,
  113862, 113863, 113864, 113871, 113963, 113964, 113966, 113967, 114832, 114840,
  117881, 122327, 126340, 126712, 126781, 127019, 129485, 131975, 131983, 131985,
  131989, 131990, 131992, 131994, 131997, 131998, 132036, 132976, 134324, 138048,
  143119, 143509, 143947, 144074, 144075, 144076, 144077, 144078, 144079, 144080,
  144081, 144082, 144083, 144085, 144086, 149860, 151022, 153285, 153292, 163534,
  173072, 173942, 174435, 174565, 174566, 174567, 174568, 174569, 174570, 174571,
  175449, 175450, 175451, 175452, 175455, 175456, 188352, 189082, 189617, 189632,
  190621, 190623, 190624, 193563, 194643, 194644, 194645, 194646, 194648, 194649,
  196394, 197833, 197834, 198594, 199026, 199057, 200106, 200112, 200119, 213574,
  216367, 216458, 219250, 219251, 222275, 225976, 225977, 225978, 225979, 225980,
  225982, 225983, 225984, 225985, 232675, 235830, 237743, 241333, 242190, 242758,
  242759, 242760, 242761, 243166, 243167, 243168, 243205, 243206, 243207, 243208,
  243211, 243212, 243214, 243940, 244536, 249245, 250220, 250221, 250222, 250223,
  251375, 253159, 255824, 255825, 256302, 263666, 267524, 273658, 273659, 276605,
}) do
  addon.Config.trainingDummyNpcIDs[npcID] = true
end

-- English name fallback for dummies missing from the list above.
addon.Config.trainingDummyNamePatterns = {
  "training dummy",
  "tank dummy",
  "tanking dummy",
  "damage dummy",
}
