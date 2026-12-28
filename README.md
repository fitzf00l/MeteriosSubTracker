# MeteriosSubTracker

World of Warcraft addon for **Subtlety Rogues**. It counts **combo generators** and **combo spenders** cast while **Shadow Dance** is active, and it shows **apexed Secret Techniques** as a ratio of every Secret Technique in a raid encounter or Mythic dungeon.

## Install

1. Copy the `MeteriosSubTracker` folder into your WoW `_retail_/Interface/AddOns/` directory.
2. Restart WoW or `/reload`.
3. Enable **MeteriosSubTracker** on the character select AddOns screen.

Update `## Interface:` in `MeteriosSubTracker.toc` to match your client if the addon is marked out of date (use the TOC number from a recent addon or `/dump GetBuildInfo()`).

## Usage

- A small HUD shows the **current Dance** (while active) and the previous Dance.
- **Apex** shows apexed Secret Techniques over total Secret Techniques in the current or most recent raid encounter or Mythic dungeon, in the same `used/total` style as the Dance cells. For example, `5/6` means 5 of 6 Secret Techniques in that window were apexed.
- During that raid encounter or Mythic dungeon window, the Apex cell flashes **green** when a Secret Technique is apexed and **red** when it is not, for 0.4 seconds, then returns to its normal color. The ratio stays visible during the flash.
- The Apex tracker is only enabled for the character **Meterio**. On any other character, the Apex cell is hidden and Secret Techniques are not tracked or flashed. The Now and Last Shadow Dance cells work on every character.

The images below are mocks of the HUD layout. They were not captured in a live WoW client.

![Mock HUD while Shadow Dance is counting, with Apex shown as 5/6](media/hud-shadow-dance-counting.png)

![Mock HUD showing the raid encounter apex ratio 5/6](media/hud-raid-apex-count.png)

![Mock HUD showing the Mythic dungeon apex ratio 4/6](media/hud-mythic-apex-count.png)

![Mock HUD animation of Shadow Dance counting and the apex ratio](media/hud-dance-and-apex.gif)

### Slash commands

| Command | Action |
|---------|--------|
| `/sdt` | Help, including the current apexed Secret Technique ratio |
| `/sdt reset` | Clear session stats, including the apex ratio |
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

The HUD ratio is **apexed Secret Techniques / total Secret Techniques**. Both numbers reset at the start of each **raid encounter** and each **Mythic dungeon**:

- Raid: `ENCOUNTER_START` in a raid resets the ratio to `0/0`. `ENCOUNTER_END` stops counting and leaves the last pull's ratio on the HUD.
- Mythic+: `CHALLENGE_MODE_START` resets the ratio. `CHALLENGE_MODE_COMPLETED` or `CHALLENGE_MODE_RESET` stops counting.
- Mythic dungeon without a keystone (difficulty 23): entering that instance resets the ratio. Leaving the instance stops counting.

Trash and time between raid pulls are outside the raid-encounter count.

## How it works (Midnight / 12.x)

- Uses **`UNIT_AURA`** and **`GetPlayerAuraBySpellID`** to detect Shadow Dance (no combat log).
- Uses **`UNIT_SPELLCAST_SENT`** on your character to count generators/spenders during Dance.
- Detects an apexed Secret Technique from the player cast of spell `280719`. Each successful Secret Technique in the window adds 1 to the denominator. If the Ancient Arts buff can be read, the cast counts as apexed when that buff was up. During raid encounters and Mythic+, aura identity is often secret, so the addon then counts the cast as apexed when combo points are refilled instead of spent. Player combo points stay readable in Midnight. The Apex cell shows that ratio, for example `5/6`, and flashes green or red when that cast can be classified. Classification, counting, and the flash only run during a raid encounter or Mythic dungeon window. If the aura is secret and combo points stay unreadable, the cast is not classified and the cell does not flash.

Blizzard blocked **`COMBAT_LOG_EVENT_UNFILTERED`** in Midnight’s addon API changes; this addon does not register it.
- `/sdt reset` clears counters; position is saved in `MeteriosSubTrackerDB`.

## Optional: compare to WCL Coach

This addon is separate from the `wcl-coach` web app in this repo, but the same idea (builder vs finisher discipline inside Dance) is what the Subtlety rotation analysis checks on Warcraft Logs.
