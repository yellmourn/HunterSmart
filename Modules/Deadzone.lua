--[[
    HunterSmart - Dead Zone Timer & Estimator
    * Times how long you have been unable to shoot (dead zone, optionally melee range)
    * Estimates how long it takes to get back out to 8 yards, from your run
      speed and the mob's speed (if the mob is chasing you)
    * Warns when a mob chasing you is about to put you in the dead zone
    * Keeps a per-fight total and prints a summary after combat

    All distances are estimates: the client gives range bands, not yards.
]]
local _, ns = ...

local DZ = { title = "Dead Zone Timer",
    description = "Times how long you're stuck in the dead zone, estimates how long it takes to get back to shooting range, and warns you when a mob is about to close the gap." }

DZ.defaults = ns.DisplayDefaults(0, -175, {
    width = 190,
    fontSize = 13,
    countMelee = true,          -- melee range also counts as "can't shoot"
    showEscape = true,
    showApproach = true,
    showTips = true,
    showFightTotal = true,
    showWhenClear = false,      -- keep the frame up in combat even when not in the dead zone
    warnAfter = 3,              -- seconds in the dead zone before the warning
    warnSound = "raid",
    approachSound = "none",
    combatSummary = true,
    deadzoneEscapeYards = 2,    -- yards to cover from inside the dead zone (5-8 yd band middle -> 8 yd)
    meleeEscapeYards = 5,       -- yards to cover from melee range
    closeBandYards = 10,        -- assumed distance when the Range band says "close"
    timerColor = { r = 1.0, g = 0.82, b = 0.0, a = 1 },
    warnColor = { r = 1.0, g = 0.15, b = 0.15, a = 1 },
    barColor = { r = 0.90, g = 0.20, b = 0.20, a = 0.9 },
})

local function IsZoneBand(band)
    if band == "DEADZONE" then return true end
    if band == "MELEE" and DZ.db.countMelee then return true end
    return false
end

local function UnitSpeeds(unit)
    local cur, run = ns.Safe(GetUnitSpeed, unit)
    return ns.Readable(cur), ns.Readable(run)
end

local function TargetChasingPlayer()
    if not ns.UnitExists("targettarget") then return false end
    return ns.Bool(ns.Safe(UnitIsUnit, "targettarget", "player")) or false
end

function DZ:OnInitialize()
    self.db = ns.db.deadzone
    self.fightTotal, self.fightCount = 0, 0
    self.zoneStart = nil
    local f = ns.CreateDisplay(self, self.db.width, 60)

    f.line1 = f:CreateFontString(nil, "OVERLAY")
    f.line1:SetPoint("TOP", 0, -5)
    f.bar = ns.CreateBar(f, self.db.width - 10, 5)
    f.bar:SetPoint("TOP", f.line1, "BOTTOM", 0, -3)
    f.bar.text:Hide()
    f.line2 = f:CreateFontString(nil, "OVERLAY")
    f.line2:SetPoint("TOP", f.bar, "BOTTOM", 0, -3)
    f.line3 = f:CreateFontString(nil, "OVERLAY")
    f.line3:SetPoint("TOP", f.line2, "BOTTOM", 0, -2)
    ns.AddPulse(f.line1)

    f:SetScript("OnUpdate", function(_, elapsed)
        DZ.acc = (DZ.acc or 0) + elapsed
        if DZ.acc < 0.05 then return end
        DZ.acc = 0
        DZ:Tick()
    end)

    self.events = CreateFrame("Frame")
    self.events:SetScript("OnEvent", function(_, event) DZ:OnEvent(event) end)
    self:ApplyLayout()
end

function DZ:OnLayout()
    local f, db = self.frame, self.db
    f:SetWidth(db.width)
    f.bar:SetWidth(db.width - 10)
    ns.SetFont(f.line1, db.fontSize + 1)
    ns.SetFont(f.line2, db.fontSize - 2)
    ns.SetFont(f.line3, db.fontSize - 3)
    ns.SetBarColor(f.bar, db.barColor)
end

function DZ:OnEnable()
    self:ApplyLayout()
    ns.RangeTracker:Acquire("deadzone")
    if not self.cb then
        self.cb = true
        ns.On("RANGE_BAND_CHANGED", function(band, old)
            if DZ.enabled then DZ:OnBandChanged(band, old) end
        end)
    end
    self.events:RegisterEvent("PLAYER_REGEN_DISABLED")
    self.events:RegisterEvent("PLAYER_REGEN_ENABLED")
    self.events:RegisterEvent("PLAYER_TARGET_CHANGED")
    self:OnBandChanged(ns.RangeTracker.band, nil)
end

function DZ:OnDisable()
    ns.RangeTracker:Release("deadzone")
    self.events:UnregisterAllEvents()
    self:CloseZone()
    self.frame:Hide()
end

function DZ:Refresh()
    self:ApplyLayout()
    self:Tick()
end

function DZ:CloseZone()
    if self.zoneStart then
        local dur = GetTime() - self.zoneStart
        if ns.InCombat() or self.inFight then
            self.fightTotal = self.fightTotal + dur
        end
        self.zoneStart = nil
    end
    self.warned = false
end

function DZ:OnBandChanged(band)
    self.band = band
    if IsZoneBand(band) then
        if not self.zoneStart then
            self.zoneStart = GetTime()
            self.warned = false
            if ns.InCombat() or self.inFight then
                self.fightCount = self.fightCount + 1
            end
        end
    else
        self:CloseZone()
    end
    if band == "CLOSE" and self.db.showApproach and TargetChasingPlayer() then
        if not self.approachAlerted then
            self.approachAlerted = true
            ns.PlaySound(self.db.approachSound)
        end
    elseif band ~= "CLOSE" then
        self.approachAlerted = false
    end
    self:Tick()
end

function DZ:OnEvent(event)
    if event == "PLAYER_REGEN_DISABLED" then
        self.inFight = true
        self.fightTotal, self.fightCount = 0, 0
        if self.zoneStart then
            self.zoneStart = GetTime()
            self.fightCount = 1
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        self:CloseZone()
        self.inFight = false
        if self.db.combatSummary and self.fightTotal >= 0.5 then
            ns.Print(string.format("%.1fs in the dead zone this fight (%d time%s).",
                self.fightTotal, self.fightCount, self.fightCount == 1 and "" or "s"))
        end
        -- re-open the zone if still standing in it out of combat
        if IsZoneBand(self.band) then self.zoneStart = GetTime() end
    end
    self:Tick()
end

-- Escape estimate: seconds to get back to 8 yd, or nil + reason
function DZ:EscapeEstimate()
    local db = self.db
    local yards = (self.band == "MELEE") and db.meleeEscapeYards or db.deadzoneEscapeYards
    local _, myRun = UnitSpeeds("player")
    myRun = (myRun and myRun > 0) and myRun or 7
    if TargetChasingPlayer() then
        local cur, mobRun = UnitSpeeds("target")
        local mobSpeed = math.max(cur or 0, mobRun or 0)
        if mobSpeed > 0 then
            local rel = myRun - mobSpeed
            if rel <= 0.3 then return nil, "chase" end
            return yards / rel
        end
    end
    return yards / myRun
end

function DZ:Tick()
    if not self.enabled then return end
    local f, db = self.frame, self.db
    local now = GetTime()

    if ns.previewing then
        f.line1:SetText(ns.ColorText("DEAD ZONE  2.4s", db.timerColor))
        f.bar:SetMinMaxValues(0, db.warnAfter); f.bar:SetValue(2.4); f.bar:Show()
        f.line2:SetText("Escape: ~0.3s  |cff888888(back up)|r")
        f.line3:SetText(db.showFightTotal and "|cffaaaaaaThis fight: 6.1s (3x)|r" or "")
        ns.SetPulsing(f.line1, false)
        self:SetVisible(true)
        return
    end

    local show = false
    local fightTotal = self.fightTotal + (self.zoneStart and (self.inFight and (now - self.zoneStart) or 0) or 0)

    if self.zoneStart then
        show = true
        local t = now - self.zoneStart
        local over = t >= db.warnAfter
        local label = (self.band == "MELEE") and "MELEE (no shots)" or "DEAD ZONE"
        f.line1:SetText(ns.ColorText(string.format("%s  %.1fs", label, t), over and db.warnColor or db.timerColor))
        ns.SetPulsing(f.line1, over)
        if over and not self.warned then
            self.warned = true
            ns.PlaySound(db.warnSound)
        end
        f.bar:SetMinMaxValues(0, db.warnAfter)
        f.bar:SetValue(math.min(t, db.warnAfter))
        f.bar:Show()
        if db.showEscape then
            local est, why = self:EscapeEstimate()
            if est then
                local tip = db.showTips and "  |cff888888(back up)|r" or ""
                f.line2:SetText(string.format("Escape: ~%.1fs%s", est, tip))
            elseif why == "chase" then
                f.line2:SetText(db.showTips and "|cffff8080Mob is as fast as you: Wing Clip / Concussive|r"
                    or "|cffff8080Can't outrun it|r")
            else
                f.line2:SetText("")
            end
        else
            f.line2:SetText("")
        end
    else
        ns.SetPulsing(f.line1, false)
        f.bar:Hide()
        local chasing = TargetChasingPlayer()
        if db.showApproach and chasing and self.band == "CLOSE" then
            show = true
            local _, mobRun = UnitSpeeds("target")
            local cur = select(1, UnitSpeeds("target"))
            local speed = math.max(cur or 0, mobRun or 0)
            if speed > 0 then
                local eta = math.max(0, db.closeBandYards - 8) / speed
                f.line1:SetText(ns.ColorText(string.format("Closing in: dead zone ~%.1fs", eta), db.warnColor))
            else
                f.line1:SetText(ns.ColorText("Mob close: watch the dead zone", db.timerColor))
            end
            f.line2:SetText(db.showTips and "|cff888888Step back or Concussive Shot now|r" or "")
        elseif db.showApproach and chasing and self.band == "RANGED" then
            local cur = UnitSpeeds("target")
            if cur and cur > 0 then
                show = true
                f.line1:SetText(ns.ColorText("Mob approaching", db.timerColor))
                f.line2:SetText("")
            end
        end
        if not show and db.showWhenClear and ns.InCombat() then
            show = true
            f.line1:SetText("|cff40ff40Clear|r")
            f.line2:SetText("")
        end
    end

    if db.showFightTotal and (self.inFight or ns.InCombat()) and fightTotal > 0 then
        f.line3:SetText(string.format("|cffaaaaaaThis fight: %.1fs (%dx)|r", fightTotal, self.fightCount))
    else
        f.line3:SetText("")
    end

    if not show then
        f.line1:SetText("|cff888888Dead zone timer|r")
        f.line2:SetText("")
    end
    self:SetVisible(show)
end

function DZ:SetPreview(on)
    self:ApplyLayout()
    self:Tick()
end

ns:RegisterModule("deadzone", DZ)
