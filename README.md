# HunterSmart 1.60.1

Quality-of-life addon for Hunters on **WoW: Forever** (Interface 16001). Not built for Retail or Classic Era.

## Install

1. Copy the `HunterSmart` folder into `World of Warcraft\_forever_\Interface\AddOns\`.
2. Make sure the path ends in `AddOns\HunterSmart\HunterSmart.toc` (not `HunterSmart\HunterSmart\...`).
3. Restart the game or `/reload`. Type `/hs` to open the options.

## Modules (all on by default, each has its own options page)

| Module | What it does |
|---|---|
| **Range Indicator** | Shows your target's range band: Melee (0-5 yd), **Dead Zone (5-8 yd)**, Close, In Range (8-35 yd), Too Far, Out of Range. Colors, yard labels, pulse, sound, size, update rate. |
| **Dead Zone Timer** | Times how long you can't shoot, warns after N seconds, estimates how long it takes to get back to 8 yd (your run speed vs. the mob's), warns when a mob chasing you is about to close the gap, prints a per-fight summary. |
| **Pet Threat** | Pet and player threat bars on your target. Warns when you approach the pull threshold (default 80%), alerts (sound + screen flash + "Feign Death") when the mob turns on you, optional "pet lost aggro" sound. |
| **Mob Immunity Tracker** | Tooltip notes like "Immune: Arcane (Hunter's Mark, Arcane Shot, Volley)". Pre-filled database, zone-wide rules, name-based guesses, and learning from "Immune" results as you play. Saved in `HunterSmartDB`. |
| **Mana Tracker** | "OOM in 0:42" from how fast your mana is really dropping, plus casts left per ability (from real spell costs). Warning/critical thresholds and sound. |

## Commands

- `/hs` options, `/hs help`
- `/hs lock`, `/hs unlock`: move frames by dragging
- `/hs test`: preview mode (shows every frame with sample data so you can place them)
- `/hs reset`: reset frame positions
- `/hs rangecheck`: print the raw range checks for your target (useful for bug reports)
- `/hs toggle range|deadzone|threat|immunity|mana`
- `/hs immune list | add <Physical|Arcane|Nature|Poison|Fire|Frost|Bleed|Daze|Stun|CC> | remove | clear`

## WoW: Forever limits, and the guesses this addon makes

WoW: Forever uses the modern client with Blizzard's "secret value" restrictions. These points come from community testing (Nov 2026), not from Blizzard documentation, so test them in game:

1. **Combat log**: reported closed to addons on Forever. The immunity learner tries it anyway (in case it opens), and otherwise learns from `UNIT_COMBAT` "IMMUNE" results on your target matched to your own last cast. *Guess: that `UNIT_COMBAT` reports IMMUNE for spell immunities on Forever.*
2. **Mob names/IDs inside instances** are hidden from addons. In dungeons the tooltip uses zone-wide notes, and immunities you see are saved per zone.
3. **Threat** (`UnitDetailedThreatSituation`) read normally in the open world in community tests. If Blizzard hides it, the bars still fill but numbers and alerts are skipped.
4. **Mana**: if your mana value is hidden, the tracker estimates it from spell costs and regen and shows `~`.
5. **Range**: `CheckInteractDistance` distances on Forever are not confirmed (Classic: trade 11 yd, duel 10 yd; modern clients: about 8 and 7). The dead zone itself is detected from Auto Shot range plus the 28 yd follow check, so it doesn't depend on those numbers. The "Close" band does.
6. **Spell IDs** are the Classic base-rank IDs (e.g. Auto Shot 75, Arcane Shot 3044). Names are used for range and cost checks, so ranks don't matter. Sniper Shot and Summon Hawk (new on Forever) are matched by English name only.
7. **Immunity data**: entries are tagged in the tooltip: `[Forever]` reported on Forever, `[likely]` inferred from a zone-wide report, `[Classic]` true in Classic Era but not yet confirmed on Forever, `[guess]` from the mob's name, `[learned]` seen by you.

## Files

- `Core.lua`: setup, saved variables, secret-value guards, slash commands
- `Widgets.lua`: movable frames, bars, flashes
- `Data\Immunities.lua`: pre-filled immunity data with sources
- `Modules\*.lua`: one file per module
- `Options.lua`: options pages (Game Menu > Options > AddOns > HunterSmart)
