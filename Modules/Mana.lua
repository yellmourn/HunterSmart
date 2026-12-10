--[[
    HunterSmart - Mana Tracker (time to out-of-mana)
    * Measures how fast your mana is actually going down over a rolling window
      (net of regen), and divides current mana by it: "OOM in 0:42".
    * Shows how many more casts of your main shots/stings you can afford,
      using each spell's real mana cost from the client.
    * If WoW: Forever hides your mana value (secret), it switches to an
      estimate: last known mana, minus the cost of every spell you cast, plus
      regen. The display then shows "~" in front of the numbers.
]]
local _, ns = ...

local Mana = { title = "Mana Tracker",
    description = "Estimates how long until you run out of mana at your current pace, and how many more casts of each shot or sting you can afford." }

local MANA = (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0

-- abilities offered for "casts left"
Mana.CAST_CHOICES = {
    { key = "ARCANE_SHOT",   short = "Arcane" },
    { key = "SERPENT_STING", short = "Serpent" },
    { key = "MULTI_SHOT",    short = "Multi" },
    { key = "AIMED_SHOT",    short = "Aimed" },
    { key = "HUNTERS_MARK",  short = "Mark" },
    { key = "VIPER_STING",   short = "Viper" },
    { key = "SCORPID_STING", short = "Scorpid" },
    { key = "CONCUSSIVE_SHOT", short = "Conc" },
    { key = "MEND_PET",      short = "Mend" },
    { key = "VOLLEY",        short = "Volley" },
}

Mana.defaults = ns.DisplayDefaults(220, -140, {
    width = 190,
    fontSize = 13,
    window = 12,                -- seconds of history used for the burn rate
    hideWhenFull = true,        -- hide at full mana out of combat
    showBar = true,
    showCastsLeft = true,
    showRate = false,
    warnSeconds = 20,           -- OOM time that turns the text yellow + plays sound
    criticalSeconds = 8,        -- turns red
    lowManaPercent = 15,        -- also warn when mana % drops under this
    warnSound = "ping",
    casts = { ARCANE_SHOT = true, SERPENT_STING = true, MULTI_SHOT = true, AIMED_SHOT = true },
    okColor = { r = 0.40, g = 0.85, b = 0.40, a = 1 },
    warnColor = { r = 1.00, g = 0.80, b = 0.10, a = 1 },
    critColor = { r = 1.00, g = 0.20, b = 0.20, a = 1 },
    barColor = { r = 0.20, g = 0.45, b = 1.00, a = 1 },
})

function Mana:OnInitialize()
    self.db = ns.db.mana
    self.samples = {}
    self.casts = {}       -- { t, cost } of own casts (used for estimate mode)
    self.costCache = {}
    local f = ns.CreateDisplay(self, self.db.width, 50)
    f.main = f:CreateFontString(nil, "OVERLAY")
    f.main:SetPoint("TOP", 0, -5)
    f.bar = ns.CreateBar(f, self.db.width - 10, 10)
    f.bar:SetPoint("TOP", f.main, "BOTTOM", 0, -3)
    f.casts = f:CreateFontString(nil, "OVERLAY")
    f.casts:SetPoint("TOP", f.bar, "BOTTOM", 0, -3)
    ns.AddPulse(f.main)

    f:SetScript("OnUpdate", function(_, elapsed)
        Mana.acc = (Mana.acc or 0) + elapsed
        if Mana.acc < 0.25 then return end
        Mana.acc = 0
        Mana:Update()
    end)

    self.events = CreateFrame("Frame")
    self.events:SetScript("OnEvent", function(_, event, ...) Mana:OnEvent(event, ...) end)
    self:ApplyLayout()
end

function Mana:OnLayout()
    local f, db = self.frame, self.db
    f:SetWidth(db.width)
    f.bar:SetWidth(db.width - 10)
    f.bar:SetShown(db.showBar)
    ns.SetFont(f.main, db.fontSize + 1)
    ns.SetFont(f.casts, db.fontSize - 3)
    ns.SetFont(f.bar.text, 9)
    ns.SetBarColor(f.bar, db.barColor)
    f.casts:ClearAllPoints()
    if db.showBar then
        f.casts:SetPoint("TOP", f.bar, "BOTTOM", 0, -3)
    else
        f.casts:SetPoint("TOP", f.main, "BOTTOM", 0, -3)
    end
    local h = 10 + (db.fontSize + 1) + (db.showBar and 13 or 0) + (db.showCastsLeft and (db.fontSize) or 0) + 4
    f:SetHeight(h)
end

function Mana:OnEnable()
    self:ApplyLayout()
    local e = self.events
    e:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
    e:RegisterEvent("UNIT_POWER_UPDATE")
    e:RegisterEvent("UNIT_MAXPOWER")
    e:RegisterEvent("PLAYER_REGEN_DISABLED")
    e:RegisterEvent("PLAYER_REGEN_ENABLED")
    e:RegisterEvent("SPELLS_CHANGED")
    e:RegisterEvent("PLAYER_LEVEL_UP")
    wipe(self.samples); wipe(self.casts)
    self:Update()
end

function Mana:OnDisable()
    self.events:UnregisterAllEvents()
    self.frame:Hide()
end

function Mana:Refresh()
    self:ApplyLayout()
    self:Update()
end

function Mana:Cost(key)
    local c = self.costCache[key]
    if c == nil then
        c = ns.SpellManaCost(ns.SpellName(key)) or false
        self.costCache[key] = c
    end
    return c or nil
end

function Mana:OnEvent(event, ...)
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        local unit, _, spellID = ...
        if unit ~= "player" then return end
        spellID = ns.Readable(spellID)
        if spellID then
            local cost = ns.SpellManaCost(spellID)
            if cost and cost > 0 then
                table.insert(self.casts, { t = GetTime(), cost = cost })
            end
        end
    elseif event == "SPELLS_CHANGED" or event == "PLAYER_LEVEL_UP" then
        wipe(self.costCache)
        ns.ClearSpellCache()
    elseif event == "PLAYER_REGEN_DISABLED" then
        self.warned = false
    elseif event == "UNIT_POWER_UPDATE" or event == "UNIT_MAXPOWER" then
        local unit = ...
        if unit ~= "player" then return end
    end
    self:Update()
end

-- Current mana (number), max, and whether it is an estimate
function Mana:ReadMana()
    local cur = ns.Safe(UnitPower, "player", MANA)
    local max = ns.Readable(ns.Safe(UnitPowerMax, "player", MANA))
    local now = GetTime()
    local readable = ns.Readable(cur)
    if readable then
        self.lastKnown, self.lastKnownTime = readable, now
        self.estimate = nil
        return readable, max, false, cur
    end
    -- Secret: estimate from last known value, own casts and regen
    if not self.lastKnown then return nil, max, true, cur end
    local est = self.estimate or self.lastKnown
    local since = self.estimateTime or self.lastKnownTime
    for _, c in ipairs(self.casts) do
        if c.t > since then est = est - c.cost end
    end
    local base, casting = ns.Safe(GetManaRegen)
    local regen = ns.Readable(ns.InCombat() and casting or base) or 0
    est = est + regen * (now - since)
    if max then est = math.min(est, max) end
    est = math.max(est, 0)
    self.estimate, self.estimateTime = est, now
    return est, max, true, cur
end

-- Net mana lost per second over the window (positive = draining)
function Mana:BurnRate(mana, isEstimate)
    local now = GetTime()
    local window = self.db.window
    local s = self.samples
    table.insert(s, { t = now, m = mana })
    while #s > 2 and (now - s[1].t) > window do table.remove(s, 1) end
    while #self.casts > 0 and (now - self.casts[1].t) > window do table.remove(self.casts, 1) end

    if isEstimate then
        -- cost-based: what you spent in the window minus regen
        local spent = 0
        for _, c in ipairs(self.casts) do spent = spent + c.cost end
        local _, casting = ns.Safe(GetManaRegen)
        local regen = ns.Readable(casting) or 0
        local span = math.min(window, math.max(3, now - (self.casts[1] and self.casts[1].t or now)))
        return spent / span - regen
    end
    local first = s[1]
    local span = now - first.t
    if span < 2 then return nil end
    return (first.m - mana) / span
end

function Mana:Update()
    if not self.enabled then return end
    local f, db = self.frame, self.db

    if ns.previewing then
        f.main:SetText(ns.ColorText("OOM in 0:42", db.warnColor))
        f.bar:SetMinMaxValues(0, 100); f.bar:SetValue(46); f.bar.text:SetText("46%")
        f.casts:SetText(db.showCastsLeft and "|cffccccccArcane 7  Serpent 12  Multi 5|r" or "")
        self:SetVisible(true)
        return
    end

    local mana, max, isEstimate, raw = self:ReadMana()

    -- bar (works even when the value is secret)
    if db.showBar and max and max > 0 then
        f.bar:SetMinMaxValues(0, max)
        if mana and not isEstimate then
            f.bar:SetValue(mana)
            f.bar.text:SetText(string.format("%d%%", math.floor(mana / max * 100 + 0.5)))
        else
            f.bar:SetValue(raw or mana or 0)
            f.bar.text:SetText(mana and string.format("~%d%%", math.floor(mana / max * 100 + 0.5)) or "")
        end
    end

    if not mana then
        f.main:SetText("|cff888888Mana hidden|r")
        f.casts:SetText("")
        self:SetVisible(ns.InCombat())
        return
    end

    local rate = self:BurnRate(mana, isEstimate)
    local pct = (max and max > 0) and (mana / max * 100) or 100
    local tilde = isEstimate and "~" or ""
    local color, text
    if rate and rate > 0.5 then
        local secs = mana / rate
        if secs <= db.criticalSeconds then color = db.critColor
        elseif secs <= db.warnSeconds then color = db.warnColor
        else color = db.okColor end
        text = "OOM in " .. tilde .. ns.FormatTime(secs)
        if db.showRate then text = text .. string.format("  |cffaaaaaa-%d/s|r", math.floor(rate + 0.5)) end
        local warnNow = secs <= db.warnSeconds or pct <= db.lowManaPercent
        if warnNow and ns.InCombat() and not self.warned then
            self.warned = true
            ns.PlaySound(db.warnSound)
        end
        ns.SetPulsing(f.main, secs <= db.criticalSeconds)
    else
        color = (pct <= db.lowManaPercent) and db.warnColor or db.okColor
        text = (rate and rate < -0.5) and "Mana regenerating" or "Mana steady"
        ns.SetPulsing(f.main, false)
    end
    f.main:SetText(ns.ColorText(text, color))

    if db.showCastsLeft then
        local parts = {}
        for _, choice in ipairs(self.CAST_CHOICES) do
            if db.casts[choice.key] then
                local cost = self:Cost(choice.key)
                if cost and cost > 0 then
                    local n = math.floor(mana / cost)
                    local c = (n == 0) and "|cffff4040" or "|cffcccccc"
                    parts[#parts + 1] = string.format("%s%s %s%d|r", c, choice.short, tilde, n)
                end
            end
        end
        f.casts:SetText(table.concat(parts, "  "))
    else
        f.casts:SetText("")
    end

    local show = true
    if db.hideWhenFull and not ns.InCombat() and pct >= 99.5 then show = false end
    self:SetVisible(show)
end

function Mana:SetPreview(on)
    self:ApplyLayout()
    self:Update()
end

ns:RegisterModule("mana", Mana)
