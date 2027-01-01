# MeteriosSubTracker

World of Warcraft addon for **Subtlety Rogues**. It counts **combo generators** and **combo spenders** cast while **Shadow Dance** is active, and it shows **apexed Secret Techniques** as a ratio of every Secret Technique in a raid encounter, Mythic dungeon, or training dummy session.

## Install

WoW only lists an addon when this exact file exists:

`World of Warcraft/_retail_/Interface/AddOns/MeteriosSubTracker/MeteriosSubTracker.toc`

1. Create `_retail_/Interface/AddOns/MeteriosSubTracker/`.
2. Copy `MeteriosSubTracker.toc`, `Config.lua`, `Gcd.lua`, `Apex.lua`, `Core.lua`, and `UI.lua` directly into that folder. Do not leave them in an extra nested folder, and do not drop them loose in `AddOns`.
3. If you downloaded the GitHub ZIP, the extracted folder is `MeteriosSubTracker-main`. Either rename it to `MeteriosSubTracker`, or copy it as-is: this repo includes `MeteriosSubTracker-main.toc`.
4. If an older `ShadowDanceTracker` folder is still present, delete it after the new folder is in place.
5. Fully quit WoW and start it again. `/reload` is not enough after adding a new folder.
6. On the character select **AddOns** screen, clear the search box and enable **MeteriosSubTracker**. If it is marked out of date, enable **Load out of date AddOns**.

When the addon loads, chat shows `MeteriosSubTracker loaded`. The HUD is shown by default near the center of the screen. If chat shows that message but the HUD is hidden, type `/sdt toggle`.

This repo also ships `ShadowDanceTracker.toc` and `ShadowDanceTracker-main.toc` so an old folder name can still load under the title **MeteriosSubTracker**.

Update `## Interface:` in the `.toc` files if a later patch marks the addon out of date (use `/dump select(4, GetBuildInfo())`).

## Usage

- A small HUD shows the **current Dance** (while active) and the previous Dance, as GCDs used over the GCDs that fit in that dance.
- The **Now** cell estimates the dance length from the 6 second base, extended by 150% of your haste from rating when **Deepening Shadows** is talented. **The First Dance** adds 4 seconds before that extension. When the Shadow Dance aura is readable, its actual duration is used. Haste is hidden during restricted combat, so the addon reuses the last value it could read. The **Last** cell uses the measured length of that dance.
- **Apex** shows apexed Secret Techniques over total Secret Techniques in the current or most recent raid encounter, Mythic dungeon, or training dummy session, in the same `used/total` style as the Dance cells. For example, `5/6` means 5 of 6 Secret Techniques in that window were apexed.
- During that raid encounter, Mythic dungeon, or training dummy window, the Apex cell flashes **green** when a Secret Technique is apexed and **red** when it is not, for 0.4 seconds, then returns to its normal color. The ratio stays visible during the flash.

The images below are mocks of the HUD layout. They were not captured in a live WoW client.

![Mock HUD while Shadow Dance is counting, with Apex shown as 5/6](media/hud-shadow-dance-counting.png)

![Mock HUD showing the raid encounter apex ratio 5/6](media/hud-raid-apex-count.png)

![Mock HUD showing the Mythic dungeon apex ratio 4/6](media/hud-mythic-apex-count.png)

![Mock HUD animation of Shadow Dance counting and the apex ratio](media/hud-dance-and-apex.gif)

### Slash commands

| Command | Action |
|---------|--------|
| `/sdt` | Help, including your estimated Shadow Dance length and the current apexed Secret Technique ratio |
| `/sdt debug` | Toggle debug output, including the Apex window and the targeted NPC ID |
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

The HUD ratio is **apexed Secret Techniques / total Secret Techniques**. Both numbers reset at the start of each **raid encounter**, each **Mythic dungeon**, and each **training dummy session**:

- Raid: `ENCOUNTER_START` in a raid resets the ratio to `0/0`. `ENCOUNTER_END` stops counting and leaves the last pull's ratio on the HUD.
- Mythic+: `CHALLENGE_MODE_START` resets the ratio. `CHALLENGE_MODE_COMPLETED` or `CHALLENGE_MODE_RESET` stops counting.
- Mythic dungeon without a keystone (difficulty 23): entering that instance resets the ratio. Leaving the instance stops counting.
- Training dummy: entering combat with a training dummy resets the ratio to `0/0`. Leaving combat stops counting and leaves that session's ratio on the HUD. The addon recognizes dummies by the NPC ID in the target's GUID, which stays readable outside instances on 12.1.7. An English name match such as `Training Dummy` covers dummies missing from the ID list in `Config.lua`. Dummy sessions do not start inside raids, dungeons, or PvP instances.

Trash and time between raid pulls are outside the raid-encounter count.

## How it works (Midnight / 12.x)

- Uses **`UNIT_AURA`** and **`GetPlayerAuraBySpellID`** to detect Shadow Dance (no combat log).
- Uses **`UNIT_SPELLCAST_SENT`** on your character to count generators/spenders during Dance.
- The GCD maximum assumes the first cast at the start of the dance and one cast per GCD after that. A cast that would land exactly when the dance ends is not counted. The GCD length comes from the active GCD, or the rogue's 1.0 second GCD when none is readable.
- Detects an apexed Secret Technique from the player cast of spell `280719`. Each successful Secret Technique in the window adds 1 to the denominator. The Ancient Arts buff (`1269163`) is hidden from addons in combat on 12.1.7, so the addon watches for the Ancient Arts screen alert event and counts the cast as apexed when that alert was up. As a backup, it also checks the Ancient Arts entry in Blizzard's Cooldown Manager when that entry is shown in the tracked buff icons or bars, and it reads the buff directly when the aura is readable. If none of those signals is seen, the addon watches combo points, which stay readable in Midnight. A refill counts the cast as apexed. A miss is only called after waiting half a second for that refill. The Apex cell shows that ratio, for example `5/6`, and flashes green or red when that cast can be classified. Classification, counting, and the flash only run during a raid encounter, Mythic dungeon, or training dummy window. If no buff signal is seen and combo points stay unreadable, the cast is not classified and the cell does not flash.

Blizzard blocked **`COMBAT_LOG_EVENT_UNFILTERED`** in Midnight’s addon API changes; this addon does not register it.
- `/sdt reset` clears counters; position is saved in `MeteriosSubTrackerDB`.

## Optional: compare to WCL Coach

This addon is separate from the `wcl-coach` web app in this repo, but the same idea (builder vs finisher discipline inside Dance) is what the Subtlety rotation analysis checks on Warcraft Logs.
