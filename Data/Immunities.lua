--[[
    HunterSmart - pre-populated mob immunity data

    Immunity tags used everywhere:
      Physical, Arcane, Nature, Fire, Frost, Poison, Bleed, Daze, Stun, CC
    (Hunter's Mark, Arcane Shot and Volley are Arcane; stings are Nature/Poison;
     Immolation/Explosive Trap are Fire; Freezing/Frost Trap are Frost.)

    "conf" says how sure we are:
      "forever"  - reported for WoW: Forever (Wowhead Forever guide, forum/bug tracker reports)
      "likely"   - inferred from a zone-wide Forever report, not confirmed for this mob
      "classic"  - true in Classic Era; carried over but NOT yet verified on Forever
    Sources (checked 2026-12-10):
      wowhead.com/forever/guide/city-of-dalaran-dungeon-overview-location-rewards
      foreverchanges.pro/dungeons/city-of-dalaran
      github.com/ClassicWoWCommunity/forever-bugs/issues/296 (Hunter's Mark blocked by Arcane immunity)
      us.forums.blizzard.com "Immunities ruin Forever", "Did the Developers ever address Dungeon/Raid Immunities?"

    Inside instances WoW: Forever hides creature names/GUIDs from addons, so the
    per-zone rules below are what keeps tooltips useful in dungeons.
]]
local _, ns = ...

local D = {}
ns.ImmunityData = D

-- Specific NPCs by ID (IDs from Wowhead Forever where listed)
D.byID = {
    -- City of Dalaran (Forever dungeon)
    [246016] = { name = "Arcanic Enigma",  immune = { "Arcane" }, conf = "forever",
                 note = "One of four Arcane-immune bosses in City of Dalaran." },
    [246008] = { name = "Mana Devourer",   immune = { "Arcane" }, conf = "forever",
                 note = "\"The boss is also immune to arcane spells.\" (Wowhead Forever)" },
    [245999] = { name = "Arcane Anomaly",  immune = { "Arcane" }, conf = "likely",
                 note = "Arcane boss in City of Dalaran (Arcane immunity inferred, not confirmed)." },
    [246017] = { name = "Unstable Sentinel", immune = { "Poison", "Bleed" }, conf = "likely",
                 note = "Construct (inferred): constructs in City of Dalaran take no bleed or poison." },
    [246003] = { name = "Fel Ancient",     immune = { "Nature" }, conf = "likely",
                 note = "Treant-type (inferred): Dalaran treants take no Nature damage." },
    [269475] = { name = "Mana Phantom",    immune = { "Arcane" }, conf = "forever" },
    [247001] = { name = "Saturated Remnant", immune = { "Arcane" }, conf = "forever" },
    [246893] = { name = "Arcane Manaling", immune = { "Arcane" }, conf = "forever" },

    -- Ahn'Qiraj (Classic Era behaviour)
    [15276] = { name = "Emperor Vek'lor",   immune = { "Physical" }, conf = "classic",
                note = "Immune to physical damage: Auto Shot, Multi-Shot, Aimed Shot do nothing. Use Arcane Shot / stings." },
    [15275] = { name = "Emperor Vek'nilash", immune = { "Arcane", "Nature", "Fire", "Frost", "Poison" }, conf = "classic",
                note = "Immune to spells: Hunter's Mark, Arcane Shot and stings fail. Physical shots only." },
    [15339] = { name = "Ossirian the Unscarred", immune = { "Arcane", "Nature", "Fire", "Frost" }, conf = "classic",
                note = "Immune to every school except the weakness from the last crystal used." },

    -- Molten Core (Classic Era behaviour)
    [11502] = { name = "Ragnaros",        immune = { "Fire" }, conf = "classic" },
    [12056] = { name = "Baron Geddon",    immune = { "Fire" }, conf = "classic" },
    [12057] = { name = "Garr",            immune = { "Fire" }, conf = "classic" },
}

-- Same mobs by (lowercase) name, built from byID plus name-only entries
D.byName = {
    ["firesworn"]     = { immune = { "Fire" }, conf = "classic" },
    ["firelord"]      = { immune = { "Fire" }, conf = "classic" },
    ["lava spawn"]    = { immune = { "Fire" }, conf = "classic" },
    ["lava surger"]   = { immune = { "Fire" }, conf = "classic" },
    ["lava annihilator"] = { immune = { "Fire" }, conf = "classic" },
}
for id, e in pairs(D.byID) do
    if e.name then D.byName[string.lower(e.name)] = e end
end

-- Zone-wide rules. Matched on the instance/zone name (English client names).
-- Each rule may filter by creature type (English name or Classic type ID) or name pattern.
-- Creature type IDs: 1 Beast, 2 Dragonkin, 3 Demon, 4 Elemental, 5 Giant, 6 Undead,
--                    7 Humanoid, 8 Critter, 9 Mechanical
D.zones = {
    ["City of Dalaran"] = {
        conf = "forever",
        note = "Almost every mob here is immune to Arcane (Hunter's Mark, Arcane Shot).",
        rules = {
            { immune = { "Arcane" } },
            { creatureType = { "Elemental", 4 }, immune = { "Poison", "Bleed" } },
            { creatureType = { "Mechanical", 9 }, immune = { "Poison", "Bleed" } },
            { nameMatch = { "treant", "lasher", "ancient" }, immune = { "Nature" } },
        },
    },
    ["Dalaran"] = { alias = "City of Dalaran" },
    ["Molten Core"] = {
        conf = "classic",
        note = "Most mobs here are immune to Fire (Immolation / Explosive Trap) in Classic.",
        rules = {
            { creatureType = { "Elemental", 4 }, immune = { "Fire" } },
        },
    },
    ["Temple of Ahn'Qiraj"] = {
        conf = "classic",
        note = "Twin Emperors: Vek'lor is immune to physical, Vek'nilash to spells.",
        rules = {},
    },
}

-- Generic guesses (shown as "likely", can be turned off in options)
D.heuristics = {
    { creatureType = { "Elemental", 4 },
      nameMatch = { "fire", "flame", "lava", "magma", "molten", "ember", "blaze", "inferno", "burning", "scorch", "cinder", "pyre" },
      immune = { "Fire" } },
    { creatureType = { "Elemental", 4 },
      nameMatch = { "water", "tidal", "frost", "ice", "glacial", "sea ", "wave", "brine", "snow" },
      immune = { "Frost" } },
    { creatureType = { "Elemental", 4 },
      nameMatch = { "arcane", "mana", "ley" },
      immune = { "Arcane" } },
}
