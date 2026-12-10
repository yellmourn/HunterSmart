--[[
    HunterSmart - Mob Immunity Tracker
    Adds lines to mob tooltips saying which Hunter abilities won't work on them.

    Where the data comes from (highest priority first):
      1. Learned  - immunities you have seen yourself (saved in HunterSmartDB)
      2. Database - Data\Immunities.lua (Wowhead Forever / forum reports, Classic-era raid knowledge)
      3. Zone     - zone-wide rules (e.g. City of Dalaran: almost everything immune to Arcane)
      4. Guesses  - name/creature-type heuristics (fire elementals immune to Fire, ...)

    How learning works on WoW: Forever:
      The combat log (COMBAT_LOG_EVENT_UNFILTERED) is reported to be closed to addons on
      Forever. HunterSmart still tries to use it (in case Blizzard opens it), and otherwise
      learns from UNIT_COMBAT "IMMUNE" results on your target - the same feed as the
      "Immune" text on the target frame - matched against your own last cast.
      Inside instances, mob names and GUIDs are hidden from addons, so immunities seen
      there are saved per zone instead of per mob.
]]
local _, ns = ...

local Imm = { title = "Mob Immunity Tracker",
    description = "Adds notes to mob tooltips for immunities to Hunter abilities (Hunter's Mark, stings, Arcane Shot, traps...). Comes pre-filled and learns new immunities as you play." }

Imm.TAGS = { "Physical", "Arcane", "Nature", "Poison", "Fire", "Frost", "Bleed", "Daze", "Stun", "CC" }

-- Abilities affected by each immunity tag
Imm.TAG_ABILITIES = {
    Physical = { "AUTO_SHOT", "MULTI_SHOT", "AIMED_SHOT", "RAPTOR_STRIKE", "MONGOOSE_BITE" },
    Arcane   = { "HUNTERS_MARK", "ARCANE_SHOT", "VOLLEY" },
    Nature   = { "SERPENT_STING", "SCORPID_STING", "VIPER_STING", "WYVERN_STING" },
    Poison   = { "SERPENT_STING", "SCORPID_STING", "VIPER_STING", "WYVERN_STING" },
    Fire     = { "IMMOLATION_TRAP", "EXPLOSIVE_TRAP" },
    Frost    = { "FREEZING_TRAP", "FROST_TRAP" },
    Bleed    = {},
    Daze     = { "CONCUSSIVE_SHOT", "WING_CLIP" },
    Stun     = {},
    CC       = { "SCATTER_SHOT", "WYVERN_STING", "FREEZING_TRAP" },
}
Imm.TAG_EXTRA = { Bleed = "pet bleeds", Stun = "pet stuns" }

-- What a hunter spell tells us when it comes back "Immune"
Imm.SPELL_TAG = {
    AUTO_SHOT = "Physical", MULTI_SHOT = "Physical", AIMED_SHOT = "Physical",
    RAPTOR_STRIKE = "Physical", MONGOOSE_BITE = "Physical",
    HUNTERS_MARK = "Arcane", ARCANE_SHOT = "Arcane", VOLLEY = "Arcane",
    SERPENT_STING = "Nature", SCORPID_STING = "Nature", VIPER_STING = "Nature",
    IMMOLATION_TRAP = "Fire", EXPLOSIVE_TRAP = "Fire", FROST_TRAP = "Frost",
    -- control effects: immunity is to the effect, not the school
    CONCUSSIVE_SHOT = "Daze", WING_CLIP = "Daze",
    SCATTER_SHOT = "CC", WYVERN_STING = "CC", FREEZING_TRAP = "CC",
}

local SCHOOL_TAG = { [1] = "Physical", [4] = "Fire", [8] = "Nature", [16] = "Frost", [64] = "Arcane" }

local CONF_ORDER = { learned = 6, forever = 5, zoneLearned = 4, classic = 3, likely = 2, guess = 1 }
local CONF_LABEL = {
    learned = "learned", forever = "Forever", zoneLearned = "seen in zone",
    classic = "Classic", likely = "likely", guess = "guess",
}

Imm.defaults = {
    enabled = true,
    showInTooltip = true,
    showAbilities = true,
    showSource = true,
    showNotes = true,
    useDatabase = true,
    useZoneRules = true,
    useHeuristics = true,
    includeClassic = true,
    viperHint = true,
    bossHint = true,
    learn = true,
    announceLearned = true,
    learnSound = "none",
    castWindow = 1.2,       -- seconds between your cast and the Immune result to count as yours
    immuneColor = { r = 1.0, g = 0.35, b = 0.35, a = 1 },
    likelyColor = { r = 1.0, g = 0.70, b = 0.30, a = 1 },
    noteColor = { r = 0.65, g = 0.65, b = 0.65, a = 1 },
}

---------------------------------------------------------------------------
-- Learned data
---------------------------------------------------------------------------
function Imm:Learned()
    local L = ns.db.learned
    L.byID = L.byID or {}
    L.byName = L.byName or {}
    L.byZone = L.byZone or {}
    return L
end

local function AddTag(entry, tag, spell)
    entry.immune = entry.immune or {}
    local isNew = not entry.immune[tag]
    entry.immune[tag] = true
    if spell then
        entry.spells = entry.spells or {}
        entry.spells[spell] = true
    end
    entry.seen = time()
    return isNew
end

function Imm:Record(npcID, lname, displayName, tag, spell)
    if not tag then return end
    local L = self:Learned()
    local isNew = false
    if npcID then
        L.byID[npcID] = L.byID[npcID] or { name = displayName }
        if displayName then L.byID[npcID].name = displayName end
        isNew = AddTag(L.byID[npcID], tag, spell) or isNew
    end
    if lname then
        L.byName[lname] = L.byName[lname] or { name = displayName }
        isNew = AddTag(L.byName[lname], tag, spell) or isNew
    end
    if not npcID and not lname then
        local zone = ns.ZoneName()
        if not zone then return end
        L.byZone[zone] = L.byZone[zone] or {}
        isNew = AddTag(L.byZone[zone], tag, spell) or isNew
        displayName = "a mob in " .. zone
    end
    if isNew then
        if self.db.announceLearned then
            ns.Print(string.format("learned: %s is immune to %s%s.", displayName or "target",
                tag, spell and (" (" .. spell .. ")") or ""))
        end
        ns.PlaySound(self.db.learnSound)
    end
end

---------------------------------------------------------------------------
-- Spell attribution
---------------------------------------------------------------------------
local nameToKey
local function SpellKeyFromName(name)
    if not name then return nil end
    if not nameToKey then
        nameToKey = {}
        for key in pairs(ns.SPELLS) do nameToKey[ns.SpellName(key)] = key end
    end
    return nameToKey[name]
end

function Imm:OnOwnCast(spellID)
    spellID = ns.Readable(spellID)
    if not spellID then return end
    local name
    if C_Spell and C_Spell.GetSpellName then name = ns.Safe(C_Spell.GetSpellName, spellID)
    elseif GetSpellInfo then name = ns.Safe(GetSpellInfo, spellID) end
    name = ns.Readable(name)
    local key = SpellKeyFromName(name)
    if key and self.SPELL_TAG[key] then
        self.lastCast = { key = key, name = name, tag = self.SPELL_TAG[key], t = GetTime() }
    end
end

-- UNIT_COMBAT(unit, action, descriptor, amount, schoolMask)
function Imm:OnUnitCombat(unit, action, _, _, school)
    if unit ~= "target" then return end
    action = ns.Readable(action)
    if action ~= "IMMUNE" then return end
    school = ns.Readable(school)
    local schoolTag = school and SCHOOL_TAG[school]
    local cast = self.lastCast
    if cast and (GetTime() - cast.t) > self.db.castWindow then cast = nil end

    local tag, spell
    if cast then
        local castIsControl = (cast.tag == "Daze" or cast.tag == "CC")
        if castIsControl then
            tag, spell = cast.tag, cast.name
        elseif not schoolTag or schoolTag == cast.tag then
            tag, spell = cast.tag, cast.name
        else
            tag = schoolTag   -- someone else's spell of another school
        end
    else
        -- Without a cast of ours we only trust non-physical schools: physical "Immune"
        -- is often a stun/snare immunity, not damage immunity.
        if schoolTag and schoolTag ~= "Physical" then tag = schoolTag end
    end
    if not tag then return end
    local npcID, lname, name = ns.UnitKeys("target")
    self:Record(npcID, lname, name, tag, spell)
end

-- Combat log path (only if Forever lets addons read it)
function Imm:OnCombatLog()
    if not CombatLogGetCurrentEventInfo then return end
    local _, sub, _, srcGUID, _, _, _, dstGUID, dstName, _, _, spellID, spellName, school, missType =
        CombatLogGetCurrentEventInfo()
    if sub ~= "SPELL_MISSED" and sub ~= "RANGE_MISSED" and sub ~= "SPELL_PERIODIC_MISSED" then return end
    if missType ~= "IMMUNE" then return end
    if ns.IsSecret(srcGUID) or srcGUID ~= ns.Readable(UnitGUID("player")) then return end
    local key = SpellKeyFromName(ns.Readable(spellName))
    local tag = (key and self.SPELL_TAG[key]) or SCHOOL_TAG[ns.Readable(school) or 0]
    if not tag then return end
    local npcID
    dstGUID = ns.Readable(dstGUID)
    if dstGUID then
        local kind, _, _, _, _, id = strsplit("-", dstGUID)
        if kind == "Creature" or kind == "Vehicle" then npcID = tonumber(id) end
    end
    dstName = ns.Readable(dstName)
    self:Record(npcID, dstName and string.lower(dstName), dstName, tag, ns.Readable(spellName))
end

---------------------------------------------------------------------------
-- Lookup
---------------------------------------------------------------------------
local function MatchesType(rule, ctName, ctID)
    if not rule.creatureType then return true end
    for _, v in ipairs(rule.creatureType) do
        if (ctName and v == ctName) or (ctID and v == ctID) then return true end
    end
    return false
end

local function MatchesName(rule, lname)
    if not rule.nameMatch then return true end
    if not lname then return false end
    for _, pat in ipairs(rule.nameMatch) do
        if string.find(lname, pat, 1, true) then return true end
    end
    return false
end

-- returns results[tag] = { conf=, spells={}, note= }, notes list
function Imm:Lookup(unit)
    local db = self.db
    local D = ns.ImmunityData
    local results, notes = {}, {}

    local function add(tag, conf, spells, note)
        if conf == "classic" and not db.includeClassic then return end
        local cur = results[tag]
        if not cur or (CONF_ORDER[conf] or 0) > (CONF_ORDER[cur.conf] or 0) then
            results[tag] = { conf = conf, spells = spells or (cur and cur.spells) }
        elseif spells then
            cur.spells = cur.spells or {}
            for s in pairs(spells) do cur.spells[s] = true end
        end
    end

    local npcID, lname = ns.UnitKeys(unit)
    local L = self:Learned()

    -- 1. learned per mob
    for _, e in ipairs({ npcID and L.byID[npcID] or false, lname and L.byName[lname] or false }) do
        if e and e.immune then
            for tag in pairs(e.immune) do add(tag, "learned", e.spells) end
        end
    end

    -- 2. database
    if db.useDatabase then
        local seenNote = {}
        for _, e in ipairs({ npcID and D.byID[npcID] or false, lname and D.byName[lname] or false }) do
            if e then
                if e.conf ~= "classic" or db.includeClassic then
                    for _, tag in ipairs(e.immune) do add(tag, e.conf or "forever") end
                    if e.note and not seenNote[e.note] then
                        seenNote[e.note] = true
                        table.insert(notes, e.note)
                    end
                end
            end
        end
    end

    -- 3. zone rules + learned-in-zone
    local zone = ns.ZoneName()
    if zone then
        local ctName, ctID = ns.Safe(UnitCreatureType, unit)
        ctName, ctID = ns.Readable(ctName), ns.Readable(ctID)
        if db.useZoneRules then
            local z = D.zones[zone]
            if z and z.alias then z = D.zones[z.alias] end
            if z and (z.conf ~= "classic" or db.includeClassic) then
                local zconf = (z.conf == "forever") and "likely" or z.conf
                for _, rule in ipairs(z.rules or {}) do
                    -- a rule whose filter we can't read (secret) is skipped
                    local typeKnown = (not rule.creatureType) or ctName or ctID
                    local nameKnown = (not rule.nameMatch) or lname
                    if typeKnown and nameKnown and MatchesType(rule, ctName, ctID) and MatchesName(rule, lname) then
                        for _, tag in ipairs(rule.immune) do add(tag, zconf) end
                    end
                end
                if z.note then table.insert(notes, z.note) end
            end
        end
        local zl = L.byZone[zone]
        if zl and zl.immune then
            for tag in pairs(zl.immune) do add(tag, "zoneLearned", zl.spells) end
        end
        -- 4. heuristics
        if db.useHeuristics then
            for _, rule in ipairs(D.heuristics) do
                if (ctName or ctID) and lname and MatchesType(rule, ctName, ctID) and MatchesName(rule, lname) then
                    for _, tag in ipairs(rule.immune) do add(tag, "guess") end
                end
            end
        end
    end

    -- Viper Sting needs a mana user
    if db.viperHint then
        local maxMana = ns.Readable(ns.Safe(UnitPowerMax, unit, (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0))
        if maxMana == 0 then
            table.insert(notes, "No mana: " .. ns.SpellName("VIPER_STING") .. " won't do anything.")
        end
    end
    -- Bosses shrug off crowd control
    if db.bossHint then
        local class = ns.Readable(ns.Safe(UnitClassification, unit))
        local level = ns.Readable(ns.Safe(UnitLevel, unit))
        if class == "worldboss" or level == -1 then
            add("CC", "likely")
            add("Daze", "likely")
        end
    end
    return results, notes
end

---------------------------------------------------------------------------
-- Tooltip
---------------------------------------------------------------------------
function Imm:AbilityList(tag, learnedSpells)
    local names, seen = {}, {}
    if learnedSpells then
        for s in pairs(learnedSpells) do names[#names + 1] = s; seen[s] = true end
    end
    for _, key in ipairs(self.TAG_ABILITIES[tag] or {}) do
        local n = ns.SpellName(key)
        if not seen[n] then names[#names + 1] = n; seen[n] = true end
    end
    if self.TAG_EXTRA[tag] then names[#names + 1] = self.TAG_EXTRA[tag] end
    return table.concat(names, ", ")
end

function Imm:DecorateTooltip(tt, unit)
    if not (self.enabled and self.db.showInTooltip) then return end
    unit = ns.Readable(unit) or "mouseover"
    if not ns.UnitExists(unit) then return end
    if ns.Bool(ns.Safe(UnitIsPlayer, unit)) then return end
    local canAttack = ns.Bool(ns.Safe(UnitCanAttack, "player", unit))
    if canAttack == false then return end

    local results, notes = self:Lookup(unit)
    local db = self.db
    local any = false
    for _, tag in ipairs(self.TAGS) do
        local r = results[tag]
        if r then
            any = true
            local strong = (r.conf == "learned" or r.conf == "forever" or r.conf == "classic")
            local c = strong and db.immuneColor or db.likelyColor
            local head = (strong and "Immune: " or "Likely immune: ") .. tag
            local line = ns.ColorText(head, c)
            if db.showAbilities then
                local list = self:AbilityList(tag, r.spells)
                if list ~= "" then line = line .. ns.ColorText(" (" .. list .. ")", db.noteColor) end
            end
            if db.showSource then
                line = line .. ns.ColorText(" [" .. (CONF_LABEL[r.conf] or r.conf) .. "]", db.noteColor)
            end
            tt:AddLine(line, 1, 1, 1, true)
        end
    end
    if db.showNotes then
        for _, n in ipairs(notes) do
            tt:AddLine(ns.ColorText(n, db.noteColor), 1, 1, 1, true)
            any = true
        end
    end
    if any then tt:Show() end
end

function Imm:HookTooltip()
    if self.hooked then return end
    self.hooked = true
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tt)
            if tt ~= GameTooltip then return end
            local ok, err = pcall(function()
                local _, unit = tt:GetUnit()
                Imm:DecorateTooltip(tt, unit)
            end)
            if not ok then ns.Debug("tooltip", err) end
        end)
    elseif GameTooltip and GameTooltip.HookScript then
        GameTooltip:HookScript("OnTooltipSetUnit", function(tt)
            local ok, err = pcall(function()
                local _, unit = tt:GetUnit()
                Imm:DecorateTooltip(tt, unit)
            end)
            if not ok then ns.Debug("tooltip", err) end
        end)
    end
end

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------
function Imm:OnInitialize()
    self.db = ns.db.immunity
    self:Learned()
    self.events = CreateFrame("Frame")
    self.events:SetScript("OnEvent", function(_, event, ...)
        if event == "UNIT_SPELLCAST_SUCCEEDED" then
            local unit, _, spellID = ...
            if unit == "player" then Imm:OnOwnCast(spellID) end
        elseif event == "UNIT_COMBAT" then
            Imm:OnUnitCombat(...)
        elseif event == "COMBAT_LOG_EVENT_UNFILTERED" then
            Imm:OnCombatLog()
        elseif event == "SPELLS_CHANGED" then
            nameToKey = nil
        end
    end)
end

function Imm:OnEnable()
    self:HookTooltip()
    local e = self.events
    e:RegisterEvent("SPELLS_CHANGED")
    if self.db.learn then
        e:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
        e:RegisterEvent("UNIT_COMBAT")
        if CombatLogGetCurrentEventInfo then
            -- Registering the combat log errors on clients that restrict it.
            local ok = pcall(e.RegisterEvent, e, "COMBAT_LOG_EVENT_UNFILTERED")
            ns.Debug("combat log available:", ok and "yes" or "no")
        end
    end
end

function Imm:OnDisable()
    self.events:UnregisterAllEvents()
end

function Imm:Refresh()
    if self.enabled then
        self.events:UnregisterAllEvents()
        self:OnEnable()
    end
end

---------------------------------------------------------------------------
-- /hs immune ...
---------------------------------------------------------------------------
function Imm:SlashCommand(rest)
    local sub, arg = (rest or ""):match("^%s*(%S*)%s*(.-)%s*$")
    sub = (sub or ""):lower()
    local L = self:Learned()
    if sub == "list" or sub == "" then
        local n = 0
        for id, e in pairs(L.byID) do
            local tags = {}
            for t in pairs(e.immune or {}) do tags[#tags + 1] = t end
            print(string.format("  %s (%d): %s", e.name or "?", id, table.concat(tags, ", ")))
            n = n + 1
        end
        for zone, e in pairs(L.byZone) do
            local tags = {}
            for t in pairs(e.immune or {}) do tags[#tags + 1] = t end
            print(string.format("  [zone] %s: %s", zone, table.concat(tags, ", ")))
            n = n + 1
        end
        local named = 0
        for _ in pairs(L.byName) do named = named + 1 end
        ns.Print(string.format("%d learned entries (%d by name).", n, named))
    elseif sub == "add" then
        local tag
        for _, t in ipairs(self.TAGS) do if t:lower() == arg:lower() then tag = t end end
        if not tag then
            ns.Print("usage: /hs immune add <" .. table.concat(self.TAGS, "|") .. ">  (uses your target)")
            return
        end
        local npcID, lname, name = ns.UnitKeys("target")
        if not npcID and not lname then
            ns.Print("target a mob first (names are hidden inside instances; the entry is saved for this zone).")
        end
        self:Record(npcID, lname, name, tag, nil)
    elseif sub == "remove" then
        local npcID, lname, name = ns.UnitKeys("target")
        if npcID then L.byID[npcID] = nil end
        if lname then L.byName[lname] = nil end
        ns.Print("removed learned immunities for " .. (name or "target") .. ".")
    elseif sub == "clear" then
        if arg:lower() ~= "yes" then
            ns.Print("this deletes every learned immunity. Type |cffffff00/hs immune clear yes|r to confirm.")
            return
        end
        self:ClearLearned()
    else
        ns.Print("usage: /hs immune list | add <school> | remove | clear")
    end
end

function Imm:ClearLearned()
    local L = self:Learned()
    wipe(L.byID); wipe(L.byName); wipe(L.byZone)
    ns.Print("all learned immunities cleared.")
end

ns:RegisterModule("immunity", Imm)
