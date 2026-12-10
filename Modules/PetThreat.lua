--[[
    HunterSmart - Pet Threat Indicator
    Two bars for your current target:
      Pet  - your pet's threat (100% = it holds aggro)
      You  - your threat as a share of what it takes to pull aggro (100% = you pull)
    Warns when you get close to pulling, and alerts when the mob turns on you.

    Uses UnitDetailedThreatSituation. On WoW: Forever this reads normally in the
    open world (community probe), but it is flagged "SecretWhenUnitThreatValuesRestricted",
    so every value is guarded: if Blizzard hides it, the bars still fill (status bars
    accept secret values) but the numbers and alerts are skipped.
]]
local _, ns = ...

local PT = { title = "Pet Threat",
    description = "Shows your pet's and your own threat on your target, warns you before you pull aggro off your pet, and alerts you when the mob attacks you." }

PT.defaults = ns.DisplayDefaults(-220, -140, {
    width = 170,
    barHeight = 16,
    fontSize = 12,
    onlyWithPet = true,
    hideWhenNoThreat = true,
    showNumbers = true,
    warnPercent = 80,           -- your scaled threat % that triggers the warning
    warnSound = "ready",
    aggroSound = "raid",
    lostAggroSound = "none",    -- pet lost the mob to someone other than you
    flashOnAggro = true,
    feignHint = true,
    petColor = { r = 0.25, g = 0.75, b = 0.30, a = 1 },
    playerColor = { r = 0.40, g = 0.60, b = 1.00, a = 1 },
    warnColor = { r = 1.00, g = 0.80, b = 0.10, a = 1 },
    aggroColor = { r = 1.00, g = 0.15, b = 0.15, a = 1 },
})

local function Threat(unit, mob)
    local isTanking, status, scaled, raw = ns.Safe(UnitDetailedThreatSituation, unit, mob)
    return isTanking, status, scaled, raw
end

function PT:OnInitialize()
    self.db = ns.db.threat
    local f = ns.CreateDisplay(self, self.db.width, 60)
    f.title = f:CreateFontString(nil, "OVERLAY")
    f.title:SetPoint("TOPLEFT", 5, -4)
    f.status = f:CreateFontString(nil, "OVERLAY")
    f.status:SetPoint("TOPRIGHT", -5, -4)
    f.status:SetJustifyH("RIGHT")
    f.pet = ns.CreateBar(f, self.db.width - 10, self.db.barHeight)
    f.pet:SetPoint("TOPLEFT", 5, -20)
    f.you = ns.CreateBar(f, self.db.width - 10, self.db.barHeight)
    f.you:SetPoint("TOPLEFT", f.pet, "BOTTOMLEFT", 0, -3)
    ns.AddPulse(f.status)

    f:SetScript("OnUpdate", function(_, elapsed)
        PT.acc = (PT.acc or 0) + elapsed
        if PT.acc < 0.2 then return end
        PT.acc = 0
        PT:Update()
    end)
    self.events = CreateFrame("Frame")
    self.events:SetScript("OnEvent", function() PT:Update() end)
    self:ApplyLayout()
end

function PT:OnLayout()
    local f, db = self.frame, self.db
    f:SetSize(db.width, 26 + db.barHeight * 2 + 3)
    for _, bar in ipairs({ f.pet, f.you }) do
        bar:SetSize(db.width - 10, db.barHeight)
        ns.SetFont(bar.text, db.fontSize - 1)
        ns.SetFont(bar.label, db.fontSize - 1)
        bar.text:ClearAllPoints()
        bar.text:SetPoint("RIGHT", -3, 0)
    end
    ns.SetFont(f.title, db.fontSize)
    ns.SetFont(f.status, db.fontSize)
    f.title:SetText("|cffabd473Threat|r")
    f.pet.label:SetText("Pet")
    f.you.label:SetText("You")
    ns.SetBarColor(f.pet, db.petColor)
end

function PT:OnEnable()
    self:ApplyLayout()
    local e = self.events
    e:RegisterEvent("UNIT_THREAT_LIST_UPDATE")
    e:RegisterEvent("UNIT_THREAT_SITUATION_UPDATE")
    e:RegisterEvent("PLAYER_TARGET_CHANGED")
    e:RegisterEvent("UNIT_PET")
    e:RegisterEvent("PLAYER_REGEN_DISABLED")
    e:RegisterEvent("PLAYER_REGEN_ENABLED")
    self.state = nil
    self:Update()
end

function PT:OnDisable()
    self.events:UnregisterAllEvents()
    ns.SetPulsing(self.frame.status, false)
    self.frame:Hide()
end

function PT:Refresh()
    self:ApplyLayout()
    self:Update()
end

local function SetBar(bar, value, numbersOn, suffix)
    -- value may be a secret number: SetValue accepts it, text does not.
    bar:SetMinMaxValues(0, 100)
    if value == nil then
        bar:SetValue(0)
        bar.text:SetText("")
        return
    end
    bar:SetValue(value)
    if ns.IsSecret(value) then
        bar.text:SetText("")
    elseif numbersOn then
        bar.text:SetText(string.format("%d%%%s", math.floor(math.min(value, 999) + 0.5), suffix or ""))
    else
        bar.text:SetText(suffix or "")
    end
end

-- state: "none", "pet", "warn", "aggro", "other"
function PT:SetState(state)
    if state == self.state then return end
    local old = self.state
    self.state = state
    local db = self.db
    if state == "warn" and old ~= "aggro" then
        ns.PlaySound(db.warnSound)
    elseif state == "aggro" then
        ns.PlaySound(db.aggroSound)
        if db.flashOnAggro then
            local c = db.aggroColor
            ns.ScreenFlash(c.r, c.g, c.b)
        end
    elseif state == "other" and (old == "pet" or old == "warn") then
        ns.PlaySound(db.lostAggroSound)
    end
end

function PT:Update()
    if not self.enabled then return end
    local f, db = self.frame, self.db

    if ns.previewing then
        SetBar(f.pet, 100, db.showNumbers, " tanking")
        SetBar(f.you, 84, db.showNumbers)
        ns.SetBarColor(f.you, db.warnColor)
        f.status:SetText(ns.ColorText("CAREFUL", db.warnColor))
        self:SetVisible(true)
        return
    end

    local hasPet = ns.UnitExists("pet")
    if (db.onlyWithPet and not hasPet) or not ns.IsHostileTarget("target") then
        self:SetState("none")
        f.status:SetText("")
        ns.SetPulsing(f.status, false)
        self:SetVisible(false)
        return
    end

    local pTank, pStatus, pScaled = nil, nil, nil
    if hasPet then pTank, pStatus, pScaled = Threat("pet", "target") end
    local mTank, mStatus, mScaled = Threat("player", "target")

    local petTanking = ns.Bool(pTank)
    local meTanking = ns.Bool(mTank)
    local myStatus = ns.Readable(mStatus)
    local myScaled = ns.Readable(mScaled)

    -- Pet bar
    if hasPet then
        if petTanking then
            SetBar(f.pet, 100, db.showNumbers, " tanking")
        else
            SetBar(f.pet, pScaled, db.showNumbers)
        end
    else
        SetBar(f.pet, nil)
        f.pet.text:SetText("|cff888888no pet|r")
    end

    -- Player bar (if Blizzard hides the number, pass the secret straight to the bar)
    local youValue = (meTanking and 100) or mScaled
    SetBar(f.you, youValue, db.showNumbers, meTanking and " AGGRO" or nil)

    -- Work out the state
    local state
    local anyThreat = petTanking ~= nil or meTanking ~= nil or myScaled ~= nil
    if meTanking or (myStatus and myStatus >= 2) then
        state = "aggro"
    elseif myScaled and myScaled >= db.warnPercent then
        state = "warn"
    elseif myStatus == 1 then
        state = "warn"
    elseif petTanking then
        state = "pet"
    elseif anyThreat and hasPet and ns.InCombat() then
        state = "other"
    else
        state = "none"
    end
    self:SetState(state)

    if state == "aggro" then
        ns.SetBarColor(f.you, db.aggroColor)
        f.status:SetText(ns.ColorText(db.feignHint and "AGGRO! Feign Death" or "AGGRO!", db.aggroColor))
        ns.SetPulsing(f.status, true)
    elseif state == "warn" then
        ns.SetBarColor(f.you, db.warnColor)
        f.status:SetText(ns.ColorText("Slow down", db.warnColor))
        ns.SetPulsing(f.status, false)
    elseif state == "pet" then
        ns.SetBarColor(f.you, db.playerColor)
        f.status:SetText(ns.ColorText("Pet has it", db.petColor))
        ns.SetPulsing(f.status, false)
    elseif state == "other" then
        ns.SetBarColor(f.you, db.playerColor)
        f.status:SetText("|cffaaaaaaPet lost it|r")
        ns.SetPulsing(f.status, false)
    else
        ns.SetBarColor(f.you, db.playerColor)
        f.status:SetText("")
        ns.SetPulsing(f.status, false)
    end

    local visible = true
    if db.hideWhenNoThreat and not ns.InCombat() and not anyThreat then visible = false end
    self:SetVisible(visible)
end

function PT:SetPreview(on)
    self:ApplyLayout()
    self:Update()
end

ns:RegisterModule("threat", PT)
