--[[
    HunterSmart 1.60.1 - Core
    Quality-of-life addon for Hunters on WoW: Forever (Interface 16001).

    WoW: Forever runs on the modern client with "secret value" restrictions.
    Every API read that could come back secret goes through ns.Readable /
    ns.Bool so the addon degrades (shows less) instead of throwing errors.
]]

local ADDON_NAME, ns = ...
_G.HunterSmart = ns

ns.name    = ADDON_NAME
ns.VERSION = "1.60.1"
ns.modules = {}
ns.moduleOrder = {}
ns.isHunter = false

local CHAT_PREFIX = "|cffabd473HunterSmart|r: "

---------------------------------------------------------------------------
-- Printing
---------------------------------------------------------------------------
function ns.Print(...)
    local parts = {}
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        -- never print a secret value (it throws on Forever)
        if ns.IsSecret(v) then v = "?" end
        parts[#parts + 1] = tostring(v)
    end
    DEFAULT_CHAT_FRAME:AddMessage(CHAT_PREFIX .. table.concat(parts, " "))
end

function ns.Debug(...)
    if ns.db and ns.db.general and ns.db.general.debug then
        ns.Print("|cff888888[debug]|r", ...)
    end
end

---------------------------------------------------------------------------
-- Secret-value guards
---------------------------------------------------------------------------
local issecretvalue = _G.issecretvalue

function ns.IsSecret(v)
    if issecretvalue and v ~= nil then
        local ok, res = pcall(issecretvalue, v)
        if ok and res then return true end
    end
    return false
end

-- Returns v if it is a normal readable value, otherwise nil.
function ns.Readable(v)
    if v == nil or ns.IsSecret(v) then return nil end
    return v
end

-- Converts a possibly-secret / 1-0 style boolean into true/false/nil (nil = unknown).
function ns.Bool(v)
    if v == nil or ns.IsSecret(v) then return nil end
    if v == true or v == 1 then return true end
    return false
end

-- pcall wrapper that returns the function's results or nothing on error.
local function passResults(ok, ...)
    if ok then return ... end
    ns.Debug("API call failed:", (...))
end
function ns.Safe(fn, ...)
    if type(fn) ~= "function" then return end
    return passResults(pcall(fn, ...))
end

---------------------------------------------------------------------------
-- Unit helpers
---------------------------------------------------------------------------
function ns.UnitExists(unit)
    local e = ns.Bool(ns.Safe(UnitExists, unit))
    if e == nil then
        -- UnitExists may be secret on Forever; fall back to UnitGUID being present.
        return ns.Safe(UnitGUID, unit) ~= nil
    end
    return e
end

function ns.IsHostileTarget(unit)
    unit = unit or "target"
    if not ns.UnitExists(unit) then return false end
    local dead = ns.Bool(ns.Safe(UnitIsDeadOrGhost, unit))
    if dead then return false end
    local canAttack = ns.Bool(ns.Safe(UnitCanAttack, "player", unit))
    if canAttack == nil then return true end -- unknown: assume hostile, range checks will tell
    return canAttack
end

function ns.InCombat()
    return (InCombatLockdown and InCombatLockdown()) or (UnitAffectingCombat and ns.Bool(UnitAffectingCombat("player"))) or false
end

-- Returns npcID (number) and lowercase name for a unit when readable.
function ns.UnitKeys(unit)
    local npcID, lname, name
    local guid = ns.Readable(ns.Safe(UnitGUID, unit))
    if guid then
        local kind, _, _, _, _, id = strsplit("-", guid)
        if kind == "Creature" or kind == "Vehicle" then
            npcID = tonumber(id)
        end
    end
    name = ns.Readable(ns.Safe(UnitName, unit))
    if name and name ~= "" then lname = string.lower(name) end
    return npcID, lname, name
end

function ns.ZoneName()
    local name, instanceType = ns.Safe(GetInstanceInfo)
    name = ns.Readable(name)
    if not name or name == "" then
        name = ns.Readable(ns.Safe(GetRealZoneText))
    end
    return name, ns.Readable(instanceType)
end

---------------------------------------------------------------------------
-- Spell helpers (names are resolved from IDs so they are localized)
---------------------------------------------------------------------------
-- Classic-era spell IDs. ASSUMPTION: WoW: Forever keeps the Classic IDs for
-- these base ranks. If an ID does not resolve, the English fallback is used.
ns.SPELLS = {
    AUTO_SHOT       = { 75,    "Auto Shot" },
    ARCANE_SHOT     = { 3044,  "Arcane Shot" },
    SERPENT_STING   = { 1978,  "Serpent Sting" },
    SCORPID_STING   = { 3043,  "Scorpid Sting" },
    VIPER_STING     = { 3034,  "Viper Sting" },
    WYVERN_STING    = { 19386, "Wyvern Sting" },
    HUNTERS_MARK    = { 1130,  "Hunter's Mark" },
    CONCUSSIVE_SHOT = { 5116,  "Concussive Shot" },
    SCATTER_SHOT    = { 19503, "Scatter Shot" },
    DISTRACTING     = { 20736, "Distracting Shot" },
    MULTI_SHOT      = { 2643,  "Multi-Shot" },
    AIMED_SHOT      = { 19434, "Aimed Shot" },
    VOLLEY          = { 1510,  "Volley" },
    TRANQ_SHOT      = { 19801, "Tranquilizing Shot" },
    SNIPER_SHOT     = { nil,   "Sniper Shot" },   -- Forever-only talent, ID unknown
    SUMMON_HAWK     = { nil,   "Summon Hawk" },   -- Forever-only talent, ID unknown
    RAPTOR_STRIKE   = { 2973,  "Raptor Strike" },
    WING_CLIP       = { 2974,  "Wing Clip" },
    MONGOOSE_BITE   = { 1495,  "Mongoose Bite" },
    IMMOLATION_TRAP = { 13795, "Immolation Trap" },
    EXPLOSIVE_TRAP  = { 13813, "Explosive Trap" },
    FREEZING_TRAP   = { 1499,  "Freezing Trap" },
    FROST_TRAP      = { 13809, "Frost Trap" },
    MEND_PET        = { 136,   "Mend Pet" },
    RAPID_FIRE      = { 3045,  "Rapid Fire" },
    FLARE           = { 1543,  "Flare" },
    DISENGAGE       = { 781,   "Disengage" },
    FEIGN_DEATH     = { 5384,  "Feign Death" },
}

local nameCache = {}
function ns.SpellName(key)
    if nameCache[key] then return nameCache[key] end
    local def = ns.SPELLS[key]
    if not def then return key end
    local id, fallback = def[1], def[2]
    local name
    if id then
        if C_Spell and C_Spell.GetSpellName then
            name = ns.Safe(C_Spell.GetSpellName, id)
        elseif GetSpellInfo then
            name = ns.Safe(GetSpellInfo, id)
        end
    end
    name = ns.Readable(name) or fallback
    nameCache[key] = name
    return name
end

function ns.ClearSpellCache() wipe(nameCache) end

-- true / false / nil (nil = unknown spell, no target, or secret)
function ns.SpellInRange(spell, unit)
    local r
    if C_Spell and C_Spell.IsSpellInRange then
        r = ns.Safe(C_Spell.IsSpellInRange, spell, unit)
    elseif IsSpellInRange then
        r = ns.Safe(IsSpellInRange, spell, unit)
    end
    return ns.Bool(r)
end

-- CheckInteractDistance: 1 = inspect (28 yd), 2 = trade, 3 = duel, 4 = follow (28 yd).
-- ASSUMPTION: Classic distances are 11.11 yd (trade) and 9.9 yd (duel); the
-- modern client uses roughly 8 and 7. Forever's values are unconfirmed.
function ns.Interact(unit, index)
    return ns.Bool(ns.Safe(CheckInteractDistance, unit, index))
end

-- Mana cost of a spell (highest known rank when called by name).
function ns.SpellManaCost(spell)
    local costs
    if C_Spell and C_Spell.GetSpellPowerCost then
        costs = ns.Safe(C_Spell.GetSpellPowerCost, spell)
    elseif GetSpellPowerCost then
        costs = ns.Safe(GetSpellPowerCost, spell)
    end
    if type(costs) ~= "table" or ns.IsSecret(costs) then return nil end
    local manaType = (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0
    for _, c in ipairs(costs) do
        local t = ns.Readable(c.type)
        local cost = ns.Readable(c.cost)
        if t == manaType and cost then return cost end
    end
    return nil
end

---------------------------------------------------------------------------
-- Sounds
---------------------------------------------------------------------------
local SK = _G.SOUNDKIT or {}
ns.SOUNDS = {
    { key = "none",    text = "None",          id = nil },
    { key = "raid",    text = "Raid Warning",  id = SK.RAID_WARNING or 8959 },
    { key = "ready",   text = "Ready Check",   id = SK.READY_CHECK or 8960 },
    { key = "alarm",   text = "Alarm Clock",   id = SK.ALARM_CLOCK_WARNING_3 or 12889 },
    { key = "ping",    text = "Map Ping",      id = SK.MAP_PING or 3175 },
    { key = "bell",    text = "Bell Toll",     id = SK.AUCTION_WINDOW_OPEN or 5274 },
    { key = "whisper", text = "Whisper",       id = SK.TELL_MESSAGE or 3081 },
    { key = "quest",   text = "Quest Failed",  id = SK.IG_QUEST_FAILED or 847 },
}

function ns.PlaySound(key)
    if not key or key == "none" then return end
    for _, s in ipairs(ns.SOUNDS) do
        if s.key == key and s.id then
            ns.Safe(PlaySound, s.id, (ns.db and ns.db.general.soundChannel) or "Master")
            return
        end
    end
end

---------------------------------------------------------------------------
-- Small callback bus (used by Range -> Deadzone)
---------------------------------------------------------------------------
local callbacks = {}
function ns.On(event, fn)
    callbacks[event] = callbacks[event] or {}
    table.insert(callbacks[event], fn)
end
function ns.Fire(event, ...)
    local list = callbacks[event]
    if not list then return end
    for _, fn in ipairs(list) do
        local ok, err = pcall(fn, ...)
        if not ok then ns.Debug(event, err) end
    end
end

---------------------------------------------------------------------------
-- Defaults / saved variables
---------------------------------------------------------------------------
ns.defaults = {
    general = {
        enabled = true,
        locked = true,
        welcome = true,
        debug = false,
        soundChannel = "Master",
    },
}

local function CopyDefaults(src, dst)
    if type(dst) ~= "table" then dst = {} end
    for k, v in pairs(src) do
        if type(v) == "table" then
            dst[k] = CopyDefaults(v, dst[k])
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
    return dst
end
ns.CopyDefaults = CopyDefaults

local function DeepCopy(t)
    if type(t) ~= "table" then return t end
    local c = {}
    for k, v in pairs(t) do c[k] = DeepCopy(v) end
    return c
end
ns.DeepCopy = DeepCopy

---------------------------------------------------------------------------
-- Module registry
---------------------------------------------------------------------------
-- A module is a table with:
--   key, title, description, defaults (table)
--   :OnInitialize()  once, after saved variables load
--   :OnEnable()      when the module (and addon) becomes enabled
--   :OnDisable()     when disabled
--   :BuildOptions(panel)  options UI (see Options.lua)
--   :SetPreview(on)  show fake data so the frame can be placed
function ns:RegisterModule(key, mod)
    mod.key = key
    mod.enabled = false
    self.modules[key] = mod
    table.insert(self.moduleOrder, key)
    if mod.defaults then
        ns.defaults[key] = mod.defaults
    end
    return mod
end

function ns:IsModuleActive(key)
    local mod = self.modules[key]
    return mod and mod.enabled
end

function ns:UpdateModuleState(key)
    local mod = self.modules[key]
    if not mod or not self.db then return end
    local want = self.isHunter and self.db.general.enabled and self.db[key].enabled
    if want and not mod.enabled then
        mod.enabled = true
        if mod.OnEnable then
            local ok, err = pcall(mod.OnEnable, mod)
            if not ok then ns.Print("error enabling", key, err) end
        end
    elseif not want and mod.enabled then
        mod.enabled = false
        if mod.OnDisable then
            local ok, err = pcall(mod.OnDisable, mod)
            if not ok then ns.Print("error disabling", key, err) end
        end
    end
end

function ns:UpdateAllModules()
    for _, key in ipairs(self.moduleOrder) do self:UpdateModuleState(key) end
end

function ns:RefreshModule(key)
    local mod = self.modules[key]
    if mod and mod.enabled and mod.Refresh then
        local ok, err = pcall(mod.Refresh, mod)
        if not ok then ns.Debug("refresh", key, err) end
    end
end

function ns:RefreshAll()
    for _, key in ipairs(self.moduleOrder) do self:RefreshModule(key) end
end

ns.previewing = false
function ns:SetPreview(on)
    self.previewing = on and true or false
    for _, key in ipairs(self.moduleOrder) do
        local mod = self.modules[key]
        if mod.SetPreview and mod.enabled then
            local ok, err = pcall(mod.SetPreview, mod, self.previewing)
            if not ok then ns.Debug("preview", key, err) end
        end
    end
end

function ns:ResetSettings()
    local learned = HunterSmartDB and HunterSmartDB.learned
    HunterSmartDB = { learned = learned }
    self.db = CopyDefaults(ns.defaults, HunterSmartDB)
    self.db.version = ns.VERSION
    for _, key in ipairs(self.moduleOrder) do
        local mod = self.modules[key]
        mod.db = self.db[key]
        if mod.frame and mod.ApplyLayout then mod:ApplyLayout() end
    end
    self:UpdateAllModules()
    self:RefreshAll()
end

---------------------------------------------------------------------------
-- Bootstrap
---------------------------------------------------------------------------
local boot = CreateFrame("Frame")
boot:RegisterEvent("ADDON_LOADED")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        HunterSmartDB = HunterSmartDB or {}
        HunterSmartDB.learned = HunterSmartDB.learned or {}
        ns.db = CopyDefaults(ns.defaults, HunterSmartDB)
        ns.db.version = ns.VERSION
        local _, class = UnitClass("player")
        ns.isHunter = (ns.Readable(class) == "HUNTER")
        for _, key in ipairs(ns.moduleOrder) do
            local mod = ns.modules[key]
            if mod.OnInitialize then
                local ok, err = pcall(mod.OnInitialize, mod)
                if not ok then ns.Print("error initializing", key, err) end
            end
        end
        self:UnregisterEvent("ADDON_LOADED")
    elseif event == "PLAYER_LOGIN" then
        if ns.InitOptions then
            local ok, err = pcall(ns.InitOptions)
            if not ok then ns.Print("options panel error:", err) end
        end
        if not ns.isHunter then
            ns.Print("loaded, but this character is not a Hunter, so all modules stay off.")
            return
        end
        ns:UpdateAllModules()
        if ns.db.general.welcome then
            ns.Print("v" .. ns.VERSION .. " loaded. Type |cffffff00/hs|r for options, |cffffff00/hs help|r for commands.")
        end
    end
end)

-- Addon compartment (minimap addon menu) entry declared in the TOC.
function HunterSmart_OnAddonCompartmentClick()
    if ns.OpenOptions then ns.OpenOptions() end
end

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
local function Help()
    ns.Print("commands:")
    print("  /hs - open options")
    print("  /hs lock | unlock - lock or unlock all frames")
    print("  /hs test - toggle preview mode (shows every frame with sample data)")
    print("  /hs reset - reset frame positions")
    print("  /hs toggle <range|deadzone|threat|immunity|mana> - enable/disable a module")
    print("  /hs rangecheck - print the raw range checks for your target (for bug reports)")
    print("  /hs immune list | add <school> | remove | clear - manage learned immunities (uses your target)")
end

SLASH_HUNTERSMART1 = "/hs"
SLASH_HUNTERSMART2 = "/huntersmart"
SlashCmdList.HUNTERSMART = function(msg)
    msg = msg or ""
    local cmd, rest = msg:match("^%s*(%S*)%s*(.-)%s*$")
    cmd = (cmd or ""):lower()
    if cmd == "" or cmd == "options" or cmd == "config" then
        if ns.OpenOptions then ns.OpenOptions() end
    elseif cmd == "help" then
        Help()
    elseif cmd == "lock" or cmd == "unlock" then
        ns.db.general.locked = (cmd == "lock")
        ns:RefreshAll()
        ns.Print("frames " .. (ns.db.general.locked and "locked." or "unlocked. Drag them to move."))
    elseif cmd == "test" or cmd == "preview" then
        ns:SetPreview(not ns.previewing)
        ns.Print("preview mode " .. (ns.previewing and "on." or "off."))
    elseif cmd == "reset" then
        for _, key in ipairs(ns.moduleOrder) do
            local mod = ns.modules[key]
            if ns.db[key] and ns.defaults[key] and ns.defaults[key].point then
                ns.db[key].point = DeepCopy(ns.defaults[key].point)
            end
            if mod.ApplyLayout then mod:ApplyLayout() end
        end
        ns.Print("frame positions reset.")
    elseif cmd == "toggle" then
        local key = rest:lower()
        if key == "pet" or key == "petthreat" then key = "threat" end
        if ns.db[key] and ns.modules[key] then
            ns.db[key].enabled = not ns.db[key].enabled
            ns:UpdateModuleState(key)
            ns.Print(ns.modules[key].title .. (ns.db[key].enabled and " enabled." or " disabled."))
        else
            ns.Print("unknown module. Use range, deadzone, threat, immunity or mana.")
        end
    elseif cmd == "rangecheck" or cmd == "range" then
        ns.RangeTracker:PrintDiagnostics("target")
    elseif cmd == "immune" or cmd == "immunity" then
        local mod = ns.modules.immunity
        if mod and mod.SlashCommand then mod:SlashCommand(rest) end
    else
        Help()
    end
end
