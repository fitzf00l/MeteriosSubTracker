# MeteriosSubTracker

World of Warcraft addon for **Subtlety Rogues**. It counts **combo generators** and **combo spenders** cast while **Shadow Dance** is active.

## Install

1. Copy the `MeteriosSubTracker` folder into your WoW `_retail_/Interface/AddOns/` directory.
2. Restart WoW or `/reload`.
3. Enable **MeteriosSubTracker** on the character select AddOns screen.

Update `## Interface:` in `MeteriosSubTracker.toc` to match your client if the addon is marked out of date (use the TOC number from a recent addon or `/dump GetBuildInfo()`).

## Usage

- A small HUD shows the **current Dance** (while active) and **session totals**.
- **Last Dance** shows generator/spender counts when a window ends.

### Slash commands

| Command | Action |
|---------|--------|
| `/sdt` | Help |
| `/sdt reset` | Clear session stats |
| `/sdt toggle` | Show/hide window |
| `/sdt lock` | Prevent dragging |
| `/sdt unlock` | Allow dragging |

`/meteriossubtracker` is an alias for `/sdt`.

## What counts as what

**Generators (builders):** Shadowstrike, Backstab, Shuriken Storm, Shuriken Toss, Cheap Shot, Goremaw's Bite (if talented).

**Spenders (finishers):** Eviscerate, Secret Technique, Black Powder, Rupture, Slice and Dice, Kidney Shot, Coup de Grace.

Classification uses spell IDs with name fallback. If a new Midnight patch reuses IDs, edit `Config.lua`.

## How it works (Midnight / 12.x)

- Uses **`UNIT_AURA`** and **`GetPlayerAuraBySpellID`** to detect Shadow Dance (no combat log).
- Uses **`UNIT_SPELLCAST_SUCCEEDED`** on your character to count generators/spenders during Dance.

Blizzard blocked **`COMBAT_LOG_EVENT_UNFILTERED`** in Midnight’s addon API changes; this addon does not register it.
- `/sdt reset` clears counters; position is saved in `MeteriosSubTrackerDB`.

## Optional: compare to WCL Coach

This addon is separate from the `wcl-coach` web app in this repo, but the same idea (builder vs finisher discipline inside Dance) is what the Subtlety rotation analysis checks on Warcraft Logs.
