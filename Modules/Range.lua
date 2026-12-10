--[[
    HunterSmart - Range Indicator
    Shows which range band your target is in, with the Hunter dead zone
    (inside 8 yards but outside melee) called out.

    How range is worked out (no exact distance API exists for hostile units):
      MELEE     a melee ability (Raptor Strike / Wing Clip / Mongoose Bite) is in range  (0-5 yd)
      DEADZONE  Auto Shot is out of range, but the target is within follow distance (28 yd)
                -> the only way that happens is being inside Auto Shot's 8 yd minimum
      CLOSE     Auto Shot in range and target within trade distance (danger: about to be in the dead zone)
      RANGED    Auto Shot in range (8-35 yd, more with Hawk Eye)
      LONG      Auto Shot out of range, Hunter's Mark / Sniper Shot still in range
      OUT       nothing reaches
]]
local _, ns = ...

local Range = { title = "Range Indicator",
    description = "Shows the range band your target is in and warns when you are in the Hunter dead zone (5-8 yards), where ranged attacks and melee can't be used." }

Range.BANDS = { "MELEE", "DEADZONE", "CLOSE", "RANGED", "LONG", "OUT" }
Range.BAND_INFO = {
    MELEE    = { label = "MELEE",        yards = "0-5 yd" },
    DEADZONE = { label = "DEAD ZONE",    yards = "5-8 yd" },
    CLOSE    = { label = "CLOSE",        yards = "8-11 yd" },
    RANGED   = { label = "IN RANGE",     yards = "8-35 yd" },
    LONG     = { label = "TOO FAR",      yards = "35+ yd" },
    OUT      = { label = "OUT OF RANGE", yards = "" },
}

Range.defaults = ns.DisplayDefaults(0, -140, {
    width = 150,
    height = 26,
    fontSize = 14,
    showYards = true,
    showWhenNoTarget = false,
    onlyWhenNotInRange = false,
    useCloseBand = true,
    colorMode = "bar",          -- "bar" fills the frame, "text" colors only the text
    pulseDeadzone = true,
    deadzoneSound = "none",
    updateInterval = 0.1,
    colors = {
        MELEE    = { r = 1.00, g = 0.55, b = 0.10, a = 0.85 },
        DEADZONE = { r = 0.90, g = 0.10, b = 0.10, a = 0.90 },
        CLOSE    = { r = 1.00, g = 0.85, b = 0.10, a = 0.85 },
        RANGED   = { r = 0.25, g = 0.80, b = 0.25, a = 0.85 },
        LONG     = { r = 0.30, g = 0.55, b = 1.00, a = 0.85 },
        OUT      = { r = 0.45, g = 0.45, b = 0.45, a = 0.85 },
    },
})

---------------------------------------------------------------------------
-- Shared range tracker (also used by the Dead Zone module)
---------------------------------------------------------------------------
local Tracker = CreateFrame("Frame")
ns.RangeTracker = Tracker
Tracker.users = {}
Tracker.band = nil
Tracker.bandSince = 0
Tracker.lastNearBandTime = 0
Tracker.elapsed = 0

local MELEE_KEYS  = { "RAPTOR_STRIKE", "WING_CLIP", "MONGOOSE_BITE" }
local RANGED_KEYS = { "AUTO_SHOT", "ARCANE_SHOT", "SERPENT_STING", "CONCUSSIVE_SHOT" }
local LONG_KEYS   = { "SNIPER_SHOT", "HUNTERS_MARK" }

local function AnyInRange(keys, unit)
    local sawFalse = false
    for _, k in ipairs(keys) do
        local r = ns.SpellInRange(ns.SpellName(k), unit)
        if r == true then return true end
        if r == false then sawFalse = true end
    end
    if sawFalse then return false end
    return nil
end

-- Melee abilities whose range check can't be trusted on this client.
-- Some melee abilities (e.g. "next swing" ones) report "in range" no matter
-- how far away the target is; once we catch one doing that, we stop using it.
Tracker.badMelee = {}

local function MeleeUsable(key)
    if Tracker.badMelee[key] then return false end
    local name = ns.SpellName(key)
    if C_Spell and C_Spell.SpellHasRange then
        local hasRange = ns.Bool(ns.Safe(C_Spell.SpellHasRange, name))
        if hasRange == false then
            Tracker.badMelee[key] = "no range"
            return false
        end
    end
    return true
end

-- Returns true / false / nil, and the list of melee spells that said "in range"
local function MeleeInRange(unit)
    local sawFalse, hits = false, nil
    for _, k in ipairs(MELEE_KEYS) do
        if MeleeUsable(k) then
            local r = ns.SpellInRange(ns.SpellName(k), unit)
            if r == true then
                hits = hits or {}
                hits[#hits + 1] = k
            elseif r == false then
                sawFalse = true
            end
        end
    end
    if hits then return true, hits end
    if sawFalse then return false end
    return nil
end

local function MarkBad(hits, why)
    for _, k in ipairs(hits or {}) do
        if not Tracker.badMelee[k] then
            Tracker.badMelee[k] = why
            ns.Debug("ignoring range check of", ns.SpellName(k), "(" .. why .. ")")
        end
    end
end

-- Returns band key or nil when there is no valid hostile target.
function Tracker:Compute(unit)
    unit = unit or "target"
    if not ns.IsHostileTarget(unit) then return nil end

    -- Auto Shot is the reference for the 8 yd minimum; fall back to other shots.
    local auto = ns.SpellInRange(ns.SpellName("AUTO_SHOT"), unit)
    if auto == nil then auto = AnyInRange(RANGED_KEYS, unit) end

    local melee, hits = MeleeInRange(unit)
    if melee then
        -- Sanity checks: a target past duel distance (7-10 yd) or follow distance
        -- (28 yd) can't be in melee range, so that ability's range check is broken.
        if ns.Interact(unit, 4) == false then
            MarkBad(hits, "said in range past 28 yd"); melee = false
        elseif auto == true and ns.Interact(unit, 3) == false then
            MarkBad(hits, "said in range past duel distance"); melee = false
        end
    end
    -- If you can shoot, you are not in melee range for our purposes.
    if melee and auto ~= true then return "MELEE" end

    if auto == true then
        if ns.db.range.useCloseBand and ns.Interact(unit, 2) then return "CLOSE" end
        return "RANGED"
    elseif auto == false then
        local near = ns.Interact(unit, 4)
        if near == nil then near = ns.Interact(unit, 1) end
        if near == true then return "DEADZONE" end
        if near == nil then
            -- Interact checks unavailable: if we were close a moment ago we are most
            -- likely in the dead zone, not suddenly far away.
            if GetTime() - self.lastNearBandTime < 1.5 then return "DEADZONE" end
        end
        local far = AnyInRange(LONG_KEYS, unit)
        if far then return "LONG" end
        return "OUT"
    end
    -- No ranged information at all (no ranged weapon / unknown spells)
    if ns.Interact(unit, 3) then return "DEADZONE" end
    return "OUT"
end

-- /hs rangecheck: prints every raw check so range problems can be diagnosed
function Tracker:PrintDiagnostics(unit)
    unit = unit or "target"
    if not ns.UnitExists(unit) then ns.Print("target something first.") return end
    local function fmt(v)
        if ns.IsSecret(v) then return "secret" end
        return tostring(v)
    end
    ns.Print("range check on your target:")
    for _, list in ipairs({ MELEE_KEYS, RANGED_KEYS, LONG_KEYS }) do
        for _, k in ipairs(list) do
            local name = ns.SpellName(k)
            local raw
            if C_Spell and C_Spell.IsSpellInRange then raw = ns.Safe(C_Spell.IsSpellInRange, name, unit) end
            local hasRange = C_Spell and C_Spell.SpellHasRange and ns.Safe(C_Spell.SpellHasRange, name)
            print(string.format("  %s: inRange=%s hasRange=%s%s", name, fmt(raw), fmt(hasRange),
                self.badMelee[k] and (" |cffff8080ignored: " .. self.badMelee[k] .. "|r") or ""))
        end
    end
    for i = 1, 4 do
        print(string.format("  CheckInteractDistance(%d) = %s", i, fmt(ns.Safe(CheckInteractDistance, unit, i))))
    end
    print("  band = " .. tostring(self:Compute(unit)))
end

function Tracker:Update()
    local band = self:Compute("target")
    local now = GetTime()
    if band == "MELEE" or band == "DEADZONE" or band == "CLOSE" then
        self.lastNearBandTime = now
    end
    if band ~= self.band then
        local old = self.band
        self.band = band
        self.bandSince = now
        ns.Fire("RANGE_BAND_CHANGED", band, old)
    end
end

Tracker:SetScript("OnUpdate", function(self, elapsed)
    self.elapsed = self.elapsed + elapsed
    local interval = (ns.db and ns.db.range and ns.db.range.updateInterval) or 0.1
    if self.elapsed < interval then return end
    self.elapsed = 0
    self:Update()
end)
Tracker:Hide()
Tracker:RegisterEvent("PLAYER_TARGET_CHANGED")
Tracker:RegisterEvent("SPELLS_CHANGED")
Tracker:SetScript("OnEvent", function(self, event)
    if event == "SPELLS_CHANGED" then wipe(self.badMelee) end
    if self:IsShown() then self:Update() end
end)

function Tracker:Acquire(who)
    self.users[who] = true
    self:Show()
end
function Tracker:Release(who)
    self.users[who] = nil
    if not next(self.users) then
        self:Hide()
        self.band = nil
    end
end

---------------------------------------------------------------------------
-- Display
---------------------------------------------------------------------------
function Range:OnInitialize()
    self.db = ns.db.range
    local f = ns.CreateDisplay(self, self.db.width, self.db.height)
    local fill = f:CreateTexture(nil, "BORDER")
    fill:SetPoint("TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMRIGHT", -1, 1)
    fill:SetColorTexture(1, 1, 1, 1)
    f.fill = fill
    local text = f:CreateFontString(nil, "OVERLAY")
    text:SetPoint("CENTER")
    f.text = text
    ns.AddPulse(f.fill)
    self:ApplyLayout()
end

function Range:OnLayout()
    local f = self.frame
    f:SetSize(self.db.width, self.db.height)
    ns.SetFont(f.text, self.db.fontSize)
end

function Range:OnEnable()
    self:ApplyLayout()
    Tracker:Acquire("range")
    self.callbackRegistered = self.callbackRegistered or (ns.On("RANGE_BAND_CHANGED", function(band, old)
        if Range.enabled then Range:OnBandChanged(band, old) end
    end) or true)
    self:Render(Tracker.band)
    self.combatWatcher = self.combatWatcher or CreateFrame("Frame")
    self.combatWatcher:RegisterEvent("PLAYER_REGEN_DISABLED")
    self.combatWatcher:RegisterEvent("PLAYER_REGEN_ENABLED")
    self.combatWatcher:SetScript("OnEvent", function() Range:Render(Tracker.band) end)
end

function Range:OnDisable()
    Tracker:Release("range")
    if self.combatWatcher then self.combatWatcher:UnregisterAllEvents() end
    ns.SetPulsing(self.frame.fill, false)
    self.frame:Hide()
end

function Range:Refresh()
    self:ApplyLayout()
    self:Render(self.previewBand or Tracker.band)
end

function Range:OnBandChanged(band, old)
    if band == "DEADZONE" and old ~= "DEADZONE" then
        ns.PlaySound(self.db.deadzoneSound)
    end
    self:Render(band)
end

function Range:Render(band)
    if ns.previewing then band = self.previewBand or "DEADZONE" end
    local f = self.frame
    local db = self.db
    if not band then
        f.fill:SetVertexColor(0, 0, 0, 0)
        f.text:SetText("|cff888888No target|r")
        ns.SetPulsing(f.fill, false)
        self:SetVisible(db.showWhenNoTarget)
        return
    end
    local info = self.BAND_INFO[band]
    local c = db.colors[band]
    local txt = info.label
    if db.showYards and info.yards ~= "" then
        txt = txt .. "  |cffdddddd" .. info.yards .. "|r"
    end
    if db.colorMode == "bar" then
        f.fill:SetVertexColor(c.r, c.g, c.b, c.a)
        f.fill:Show()
        f.text:SetText(txt)
    else
        f.fill:Hide()
        f.text:SetText(ns.ColorText(txt, c))
    end
    ns.SetPulsing(f.fill, db.pulseDeadzone and band == "DEADZONE" and db.colorMode == "bar")
    local want = true
    if db.onlyWhenNotInRange and band == "RANGED" then want = false end
    self:SetVisible(want)
end

function Range:SetPreview(on)
    self.previewBand = on and "DEADZONE" or nil
    self:ApplyLayout()
    self:Render(on and "DEADZONE" or Tracker.band)
end

ns:RegisterModule("range", Range)
