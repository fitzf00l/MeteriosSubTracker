# MeteriosSubTracker

World of Warcraft addon for **Subtlety Rogues**. It counts **combo generators** and **combo spenders** cast while **Shadow Dance** is active, and it counts **apexed Secret Techniques** during a raid encounter or Mythic dungeon.

## Install

WoW only loads an addon when the folder name matches the `.toc` file inside it.

1. Put the addon files in `_retail_/Interface/AddOns/MeteriosSubTracker/`. That folder must contain `MeteriosSubTracker.toc`.
2. If the AddOns list still shows **Shadow Dance Tracker**, that copy is the old install. Replace the files in `Interface/AddOns/ShadowDanceTracker/` and either rename that folder to `MeteriosSubTracker`, or leave the old folder name. This repo also includes `ShadowDanceTracker.toc` so the old folder still loads, with the title **MeteriosSubTracker**. Delete any leftover `ShadowDanceTracker.toc` that still says `## Title: Shadow Dance Tracker`.
3. If you downloaded the GitHub ZIP, the extracted folder is `MeteriosSubTracker-main`. Rename it to `MeteriosSubTracker`.
4. Restart WoW, or `/reload`.
5. On the character select AddOns screen, enable **MeteriosSubTracker**. If it is marked out of date, enable **Load out of date AddOns**.

The HUD is shown by default near the center of the screen. If the addon loaded but the HUD is hidden, type `/sdt toggle`.

Update `## Interface:` in the `.toc` files if a later patch marks the addon out of date (use `/dump select(4, GetBuildInfo())`).

## Usage

- A small HUD shows the **current Dance** (while active) and the previous Dance.
- **Apex** shows how many Secret Techniques were apexed in the current or most recent raid encounter or Mythic dungeon.

The images below are mocks of the HUD layout. They were not captured in a live WoW client.

![Mock HUD while Shadow Dance is counting](media/hud-shadow-dance-counting.png)

![Mock HUD showing the raid encounter apex count](media/hud-raid-apex-count.png)

![Mock HUD showing the Mythic dungeon apex count](media/hud-mythic-apex-count.png)

![Mock HUD animation of Shadow Dance counting and the apex count](media/hud-dance-and-apex.gif)

### Slash commands

| Command | Action |
|---------|--------|
| `/sdt` | Help, including the current apexed Secret Technique count |
| `/sdt reset` | Clear session stats, including the apex count |
| `/sdt toggle` | Show/hide window |
| `/sdt lock` | Prevent dragging |
| `/sdt unlock` | Allow dragging |

`/meteriossubtracker` is an alias for `/sdt`.

## What counts as what

**Generators (builders):** Shadowstrike, Backstab, Shuriken Storm, Shuriken Toss, Cheap Shot, Goremaw's Bite (if talented).

**Spenders (finishers):** Eviscerate, Secret Technique, Black Powder, Rupture, Slice and Dice, Kidney Shot, Coup de Grace.

Classification uses spell IDs with name fallback. If a new Midnight patch reuses IDs, edit `Config.lua`.

## Apexed Secret Technique

In Midnight, Subtlety's Apex talent is **Ancient Arts**. After a combo-point builder, if 5 or more **Shadow Techniques** stacks remain, the Ancient Arts buff (`1269163`) makes the next damaging finisher expend those stacks and refill combo points. Guides call that finisher **apexed**. A Secret Technique is counted as apexed when it is cast with that buff active.

The count resets at the start of each **raid encounter** and each **Mythic dungeon**:

- Raid: `ENCOUNTER_START` in a raid resets the count to 0. `ENCOUNTER_END` stops counting and leaves the last pull's total on the HUD.
- Mythic+: `CHALLENGE_MODE_START` resets the count. `CHALLENGE_MODE_COMPLETED` or `CHALLENGE_MODE_RESET` stops counting.
- Mythic dungeon without a keystone (difficulty 23): entering that instance resets the count. Leaving the instance stops counting.

Trash and time between raid pulls are outside the raid-encounter count.

## How it works (Midnight / 12.x)

- Uses **`UNIT_AURA`** and **`GetPlayerAuraBySpellID`** to detect Shadow Dance (no combat log).
- Uses **`UNIT_SPELLCAST_SENT`** on your character to count generators/spenders during Dance.
- Detects an apexed Secret Technique from the player cast of spell `280719`. If the Ancient Arts buff can be read, the cast counts when that buff was up. During raid encounters and Mythic+, aura identity is often secret, so the addon then counts the cast when combo points are refilled instead of spent. Player combo points stay readable in Midnight.

Blizzard blocked **`COMBAT_LOG_EVENT_UNFILTERED`** in Midnight’s addon API changes; this addon does not register it.
- `/sdt reset` clears counters; position is saved in `MeteriosSubTrackerDB`.

## Optional: compare to WCL Coach

This addon is separate from the `wcl-coach` web app in this repo, but the same idea (builder vs finisher discipline inside Dance) is what the Subtlety rotation analysis checks on Warcraft Logs.
