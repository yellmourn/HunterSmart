--[[
    HunterSmart - shared display widgets (movable frames, bars, flashes)
]]
local _, ns = ...

local WHITE = "Interface\\Buttons\\WHITE8x8"
local BAR_TEXTURE = "Interface\\TargetingFrame\\UI-StatusBar"
ns.FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"

-- Common layout defaults every display module gets (merged into module defaults)
function ns.DisplayDefaults(x, y, extra)
    local d = {
        enabled = true,
        point = { "CENTER", "CENTER", x or 0, y or 0 },
        scale = 1.0,
        alpha = 1.0,
        fontSize = 13,
        showBackground = true,
        bgColor = { r = 0, g = 0, b = 0, a = 0.55 },
        borderColor = { r = 0.67, g = 0.83, b = 0.45, a = 0.9 },
        onlyInCombat = false,
    }
    if extra then
        for k, v in pairs(extra) do d[k] = v end
    end
    return d
end

function ns.SetFont(fs, size, flags)
    fs:SetFont(ns.FONT, size or 13, flags or "OUTLINE")
end

---------------------------------------------------------------------------
-- Movable display frame
---------------------------------------------------------------------------
function ns.CreateDisplay(mod, width, height)
    local f = CreateFrame("Frame", "HunterSmart_" .. mod.key .. "Frame", UIParent, "BackdropTemplate")
    f:SetSize(width, height)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        if not ns.db.general.locked or ns.previewing then self:StartMoving() end
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint(1)
        mod.db.point = { point, relPoint, math.floor(x + 0.5), math.floor(y + 0.5) }
    end)

    -- mover overlay shown while unlocked
    local mover = f:CreateTexture(nil, "OVERLAY")
    mover:SetAllPoints()
    mover:SetColorTexture(0.67, 0.83, 0.45, 0.25)
    mover:Hide()
    local moverText = f:CreateFontString(nil, "OVERLAY")
    ns.SetFont(moverText, 10)
    moverText:SetPoint("BOTTOM", f, "TOP", 0, 2)
    moverText:SetText(mod.title .. " (drag to move)")
    moverText:Hide()
    f.mover, f.moverText = mover, moverText

    f:Hide()
    mod.frame = f

    -- Default ApplyLayout; modules may wrap it.
    function mod:ApplyLayout()
        local db = self.db
        local fr = self.frame
        fr:SetScale(db.scale or 1)
        fr:SetAlpha(db.alpha or 1)
        fr:ClearAllPoints()
        local p = db.point or { "CENTER", "CENTER", 0, 0 }
        fr:SetPoint(p[1], UIParent, p[2], p[3], p[4])
        if db.showBackground then
            fr:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
            local bg, bd = db.bgColor, db.borderColor
            fr:SetBackdropColor(bg.r, bg.g, bg.b, bg.a)
            fr:SetBackdropBorderColor(bd.r, bd.g, bd.b, bd.a)
        else
            fr:SetBackdrop(nil)
        end
        local unlocked = (not ns.db.general.locked) or ns.previewing
        fr:EnableMouse(unlocked)
        fr.mover:SetShown(unlocked)
        fr.moverText:SetShown(unlocked)
        if self.OnLayout then self:OnLayout() end
    end

    -- Decide visibility from module state + unlock/preview.
    function mod:SetVisible(want)
        local fr = self.frame
        if not self.enabled then fr:Hide() return end
        if ns.previewing or not ns.db.general.locked then fr:Show() return end
        if want and self.db.onlyInCombat and not ns.InCombat() then want = false end
        fr:SetShown(want and true or false)
    end

    return f
end

---------------------------------------------------------------------------
-- Status bar with background and centered text
---------------------------------------------------------------------------
function ns.CreateBar(parent, width, height)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetSize(width, height)
    bar:SetStatusBarTexture(BAR_TEXTURE)
    bar:SetMinMaxValues(0, 100)
    bar:SetValue(0)
    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.5)
    bar.bg = bg
    local text = bar:CreateFontString(nil, "OVERLAY")
    ns.SetFont(text, 11)
    text:SetPoint("CENTER")
    bar.text = text
    local label = bar:CreateFontString(nil, "OVERLAY")
    ns.SetFont(label, 11)
    label:SetPoint("LEFT", 3, 0)
    label:SetJustifyH("LEFT")
    bar.label = label
    return bar
end

function ns.SetBarColor(bar, c)
    if c then bar:SetStatusBarColor(c.r, c.g, c.b, c.a or 1) end
end

---------------------------------------------------------------------------
-- Pulse animation for a frame / region
---------------------------------------------------------------------------
function ns.AddPulse(region)
    local ag = region:CreateAnimationGroup()
    ag:SetLooping("BOUNCE")
    local a = ag:CreateAnimation("Alpha")
    a:SetFromAlpha(1)
    a:SetToAlpha(0.35)
    a:SetDuration(0.35)
    region.pulse = ag
    return ag
end

function ns.SetPulsing(region, on)
    if not region.pulse then return end
    if on and not region.pulse:IsPlaying() then
        region.pulse:Play()
    elseif not on and region.pulse:IsPlaying() then
        region.pulse:Stop()
        region:SetAlpha(1)
    end
end

---------------------------------------------------------------------------
-- Full-screen edge flash (used for aggro alerts)
---------------------------------------------------------------------------
local screenFlash
function ns.ScreenFlash(r, g, b)
    if not screenFlash then
        screenFlash = CreateFrame("Frame", nil, UIParent)
        screenFlash:SetAllPoints(UIParent)
        screenFlash:SetFrameStrata("BACKGROUND")
        local t = screenFlash:CreateTexture(nil, "BACKGROUND")
        t:SetAllPoints()
        t:SetTexture("Interface\\FullScreenTextures\\LowHealth")
        t:SetBlendMode("ADD")
        screenFlash.tex = t
        screenFlash:Hide()
        local ag = screenFlash:CreateAnimationGroup()
        local fadeIn = ag:CreateAnimation("Alpha")
        fadeIn:SetFromAlpha(0); fadeIn:SetToAlpha(1); fadeIn:SetDuration(0.15); fadeIn:SetOrder(1)
        local fadeOut = ag:CreateAnimation("Alpha")
        fadeOut:SetFromAlpha(1); fadeOut:SetToAlpha(0); fadeOut:SetDuration(0.6); fadeOut:SetOrder(2)
        ag:SetScript("OnFinished", function() screenFlash:Hide() end)
        screenFlash.anim = ag
    end
    screenFlash.tex:SetVertexColor(r or 1, g or 0, b or 0)
    screenFlash:Show()
    screenFlash.anim:Stop()
    screenFlash.anim:Play()
end

function ns.FormatTime(sec)
    if not sec then return "--" end
    if sec >= 3600 then return ">1h" end
    if sec >= 60 then return string.format("%d:%02d", math.floor(sec / 60), math.floor(sec % 60)) end
    if sec >= 10 then return string.format("%ds", math.floor(sec)) end
    return string.format("%.1fs", sec)
end

function ns.ColorText(text, c)
    if not c then return text end
    return string.format("|cff%02x%02x%02x%s|r", math.floor(c.r * 255), math.floor(c.g * 255), math.floor(c.b * 255), text)
end
