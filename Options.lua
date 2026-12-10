--[[
    HunterSmart - options panels
    Registered in the game's Options > AddOns list as "HunterSmart" with one
    sub-page per module. Built from plain frames (no Ace libraries) so it only
    depends on the Settings canvas API.
]]
local _, ns = ...

local Builder = {}
Builder.__index = Builder

local CONTENT_WIDTH = 560

---------------------------------------------------------------------------
-- Panel + builder
---------------------------------------------------------------------------
local function NewPanel(name, title, description)
    local panel = CreateFrame("Frame")
    panel.name = name
    panel.OnCommit = function() end
    panel.OnDefault = function() end
    panel.OnRefresh = function() end

    local scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 4, -4)
    scroll:SetPoint("BOTTOMRIGHT", -28, 4)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(CONTENT_WIDTH, 100)
    scroll:SetScrollChild(content)

    local b = setmetatable({ panel = panel, content = content, y = -12, refreshers = {} }, Builder)

    local t = content:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    t:SetPoint("TOPLEFT", 12, b.y)
    t:SetText(title)
    b.y = b.y - 24
    if description then
        local d = content:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        d:SetPoint("TOPLEFT", 12, b.y)
        d:SetWidth(CONTENT_WIDTH - 24)
        d:SetJustifyH("LEFT")
        d:SetText(description)
        b.y = b.y - math.max(14, d:GetStringHeight()) - 10
    end

    panel:SetScript("OnShow", function() b:RefreshAll() end)
    return b
end

function Builder:RefreshAll()
    for _, r in ipairs(self.refreshers) do pcall(r) end
end

function Builder:Finish()
    self.content:SetHeight(-self.y + 20)
end

function Builder:Space(px) self.y = self.y - (px or 8) end

function Builder:Header(text)
    self.y = self.y - 8
    local h = self.content:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    h:SetPoint("TOPLEFT", 12, self.y)
    h:SetText(text)
    local line = self.content:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(0.67, 0.83, 0.45, 0.4)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", 12, self.y - 16)
    line:SetPoint("TOPRIGHT", self.content, "TOPRIGHT", -12, self.y - 16)
    self.y = self.y - 24
end

function Builder:Note(text)
    local d = self.content:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    d:SetPoint("TOPLEFT", 16, self.y)
    d:SetWidth(CONTENT_WIDTH - 32)
    d:SetJustifyH("LEFT")
    d:SetText(text)
    self.y = self.y - math.max(14, d:GetStringHeight()) - 6
    return d
end

local function AddTooltip(frame, label, tip)
    if not tip then return end
    frame:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(label, 1, 1, 1)
        GameTooltip:AddLine(tip, nil, nil, nil, true)
        GameTooltip:Show()
    end)
    frame:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

function Builder:Check(label, tip, get, set, indent)
    local cb = CreateFrame("CheckButton", nil, self.content, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetPoint("TOPLEFT", 14 + (indent or 0), self.y)
    local fs = cb:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    fs:SetPoint("LEFT", cb, "RIGHT", 4, 1)
    fs:SetText(label)
    if type(cb.Text) == "table" and cb.Text.SetText then cb.Text:SetText("") end
    cb:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) end)
    AddTooltip(cb, label, tip)
    table.insert(self.refreshers, function() cb:SetChecked(get() and true or false) end)
    self.y = self.y - 26
    return cb
end

function Builder:Slider(label, minV, maxV, step, get, set, fmt, tip)
    fmt = fmt or "%s"
    local fs = self.content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    fs:SetPoint("TOPLEFT", 18, self.y)
    fs:SetText(label)
    local valueText = self.content:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    valueText:SetPoint("LEFT", fs, "RIGHT", 8, 0)

    local s = CreateFrame("Slider", nil, self.content, "BackdropTemplate")
    s:SetOrientation("HORIZONTAL")
    s:SetSize(240, 16)
    s:SetPoint("TOPLEFT", 20, self.y - 16)
    s:SetBackdrop({
        bgFile = "Interface\\Buttons\\UI-SliderBar-Background",
        edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
        tile = true, tileSize = 8, edgeSize = 8,
        insets = { left = 3, right = 3, top = 6, bottom = 6 },
    })
    s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    s:SetMinMaxValues(minV, maxV)
    s:SetValueStep(step)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    s:EnableMouseWheel(true)
    s:SetScript("OnMouseWheel", function(self, delta)
        self:SetValue(math.min(maxV, math.max(minV, self:GetValue() + delta * step)))
    end)
    local lo = s:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    lo:SetPoint("TOPLEFT", s, "BOTTOMLEFT", 0, 0); lo:SetText(string.format(fmt, minV))
    local hi = s:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    hi:SetPoint("TOPRIGHT", s, "BOTTOMRIGHT", 0, 0); hi:SetText(string.format(fmt, maxV))

    local updating = false
    s:SetScript("OnValueChanged", function(self, value)
        value = math.floor(value / step + 0.5) * step
        if step < 1 then value = tonumber(string.format("%.2f", value)) end
        valueText:SetText(string.format(fmt, value))
        if not updating then set(value) end
    end)
    AddTooltip(s, label, tip)
    table.insert(self.refreshers, function()
        updating = true
        local v = get()
        s:SetValue(v)
        valueText:SetText(string.format(fmt, v))
        updating = false
    end)
    self.y = self.y - 48
    return s
end

local function OpenColorPicker(c, hasAlpha, onChange)
    local orig = { r = c.r, g = c.g, b = c.b, a = c.a }
    local function apply()
        local r, g, b = ColorPickerFrame:GetColorRGB()
        local a = c.a
        if hasAlpha then
            if ColorPickerFrame.GetColorAlpha then
                a = ColorPickerFrame:GetColorAlpha()
            elseif OpacitySliderFrame then
                a = 1 - OpacitySliderFrame:GetValue()
            end
        end
        onChange(r, g, b, a)
    end
    local function cancel() onChange(orig.r, orig.g, orig.b, orig.a) end
    if ColorPickerFrame.SetupColorPickerAndShow then
        ColorPickerFrame:SetupColorPickerAndShow({
            r = c.r, g = c.g, b = c.b, opacity = c.a or 1, hasOpacity = hasAlpha,
            swatchFunc = apply, opacityFunc = apply, cancelFunc = cancel,
        })
    else
        ColorPickerFrame.hasOpacity = hasAlpha
        ColorPickerFrame.opacity = 1 - (c.a or 1)
        ColorPickerFrame.func = apply
        ColorPickerFrame.opacityFunc = apply
        ColorPickerFrame.cancelFunc = cancel
        ColorPickerFrame:SetColorRGB(c.r, c.g, c.b)
        ColorPickerFrame:Hide()
        ColorPickerFrame:Show()
    end
end

-- getTable returns the color table {r,g,b,a} (edited in place)
function Builder:Color(label, getTable, onChange, hasAlpha)
    local btn = CreateFrame("Button", nil, self.content, "BackdropTemplate")
    btn:SetSize(20, 20)
    btn:SetPoint("TOPLEFT", 18, self.y)
    btn:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    btn:SetBackdropBorderColor(0.8, 0.8, 0.8, 1)
    local fs = self.content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    fs:SetPoint("LEFT", btn, "RIGHT", 8, 0)
    fs:SetText(label)
    local function paint()
        local c = getTable()
        btn:SetBackdropColor(c.r, c.g, c.b, c.a or 1)
    end
    btn:SetScript("OnClick", function()
        local c = getTable()
        OpenColorPicker(c, hasAlpha, function(r, g, b, a)
            c.r, c.g, c.b = r, g, b
            if hasAlpha and a then c.a = a end
            paint()
            onChange()
        end)
    end)
    table.insert(self.refreshers, paint)
    self.y = self.y - 26
    return btn
end

-- choices = { { value = x, text = "Label" }, ... }
function Builder:Cycle(label, choices, get, set, tip)
    local fs = self.content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    fs:SetPoint("TOPLEFT", 18, self.y - 5)
    fs:SetText(label)
    local btn = CreateFrame("Button", nil, self.content, "UIPanelButtonTemplate")
    btn:SetSize(150, 22)
    btn:SetPoint("TOPLEFT", 230, self.y)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local function index()
        local cur = get()
        for i, c in ipairs(choices) do if c.value == cur then return i end end
        return 1
    end
    local function paint() btn:SetText(choices[index()].text) end
    btn:SetScript("OnClick", function(_, mouse)
        local i = index() + ((mouse == "RightButton") and -1 or 1)
        if i > #choices then i = 1 elseif i < 1 then i = #choices end
        set(choices[i].value)
        paint()
    end)
    AddTooltip(btn, label, (tip and (tip .. "\n") or "") .. "Left-click: next. Right-click: previous.")
    table.insert(self.refreshers, paint)
    self.y = self.y - 28
    return btn
end

function Builder:Sound(label, get, set)
    local choices = {}
    for _, s in ipairs(ns.SOUNDS) do choices[#choices + 1] = { value = s.key, text = s.text } end
    local btn = self:Cycle(label, choices, get, function(v) set(v); ns.PlaySound(v) end, "Plays the sound when you change it.")
    local test = CreateFrame("Button", nil, self.content, "UIPanelButtonTemplate")
    test:SetSize(50, 22)
    test:SetPoint("LEFT", btn, "RIGHT", 4, 0)
    test:SetText("Test")
    test:SetScript("OnClick", function() ns.PlaySound(get()) end)
    return btn
end

function Builder:Button(text, onClick, width)
    local btn = CreateFrame("Button", nil, self.content, "UIPanelButtonTemplate")
    btn:SetSize(width or 180, 22)
    btn:SetPoint("TOPLEFT", 18, self.y)
    btn:SetText(text)
    btn:SetScript("OnClick", onClick)
    self.y = self.y - 28
    return btn
end

---------------------------------------------------------------------------
-- Common pieces
---------------------------------------------------------------------------
local function ModuleHeader(b, key)
    local mod = ns.modules[key]
    b:Check("Enable " .. mod.title, "Turn this module on or off.", function() return ns.db[key].enabled end,
        function(v) ns.db[key].enabled = v; ns:UpdateModuleState(key) end)
end

local function DisplayOptions(b, key, opts)
    opts = opts or {}
    local db = function() return ns.db[key] end
    local refresh = function() ns:RefreshModule(key) end
    b:Header("Frame")
    b:Check("Lock all HunterSmart frames", "Unlock to drag frames around. Also: /hs lock, /hs unlock.",
        function() return ns.db.general.locked end,
        function(v) ns.db.general.locked = v; ns:RefreshAll() end)
    b:Check("Only show in combat", nil, function() return db().onlyInCombat end,
        function(v) db().onlyInCombat = v; refresh() end)
    b:Slider("Scale", 0.5, 2.0, 0.05, function() return db().scale end,
        function(v) db().scale = v; refresh() end, "%.2f")
    b:Slider("Opacity", 0.2, 1.0, 0.05, function() return db().alpha end,
        function(v) db().alpha = v; refresh() end, "%.2f")
    b:Slider("Font size", 8, 24, 1, function() return db().fontSize end,
        function(v) db().fontSize = v; refresh() end, "%d")
    if opts.width then
        b:Slider("Width", opts.width[1], opts.width[2], 5, function() return db().width end,
            function(v) db().width = v; refresh() end, "%d")
    end
    if opts.height then
        b:Slider(opts.heightLabel or "Height", opts.height[1], opts.height[2], 1, function() return db()[opts.heightKey or "height"] end,
            function(v) db()[opts.heightKey or "height"] = v; refresh() end, "%d")
    end
    b:Check("Show background and border", nil, function() return db().showBackground end,
        function(v) db().showBackground = v; refresh() end)
    b:Color("Background color", function() return db().bgColor end, refresh, true)
    b:Color("Border color", function() return db().borderColor end, refresh, true)
    b:Button("Reset position", function()
        db().point = ns.DeepCopy(ns.defaults[key].point)
        refresh()
    end)
    b:Button("Toggle preview (all frames)", function() ns:SetPreview(not ns.previewing) end)
end

---------------------------------------------------------------------------
-- Pages
---------------------------------------------------------------------------
local function BuildGeneral()
    local b = NewPanel("HunterSmart", "HunterSmart |cff888888v" .. ns.VERSION .. "|r",
        "Quality-of-life tools for Hunters on WoW: Forever. Every module has its own page in the list on the left.")
    local g = function() return ns.db.general end
    b:Check("Enable HunterSmart", "Master switch for every module.", function() return g().enabled end,
        function(v) g().enabled = v; ns:UpdateAllModules() end)
    b:Check("Lock frames", "Unlock to drag frames. Also /hs lock and /hs unlock.", function() return g().locked end,
        function(v) g().locked = v; ns:RefreshAll() end)
    b:Check("Show login message", nil, function() return g().welcome end, function(v) g().welcome = v end)
    b:Cycle("Sound channel", {
        { value = "Master", text = "Master" }, { value = "SFX", text = "Sound effects" },
        { value = "Dialog", text = "Dialog" }, { value = "Ambience", text = "Ambience" },
    }, function() return g().soundChannel end, function(v) g().soundChannel = v end)
    b:Check("Debug messages", "Prints extra information to chat. Useful when reporting problems.",
        function() return g().debug end, function(v) g().debug = v end)

    b:Header("Modules")
    for _, key in ipairs(ns.moduleOrder) do
        local mod = ns.modules[key]
        b:Check(mod.title, mod.description, function() return ns.db[key].enabled end,
            function(v) ns.db[key].enabled = v; ns:UpdateModuleState(key) end)
    end

    b:Header("Tools")
    b:Button("Toggle preview (all frames)", function() ns:SetPreview(not ns.previewing) end)
    b:Button("Reset all frame positions", function() SlashCmdList.HUNTERSMART("reset") end)
    b:Button("Reset all settings", function() StaticPopup_Show("HUNTERSMART_RESET") end)
    b:Note("Commands: /hs (options), /hs lock, /hs unlock, /hs test, /hs reset, /hs toggle <module>, /hs immune list|add|remove|clear.")
    if not ns.isHunter then
        b:Note("|cffff6060This character is not a Hunter, so every module stays off.|r")
    end
    b:Finish()
    return b.panel
end

local function BuildRange()
    local key = "range"
    local mod = ns.modules[key]
    local db = function() return ns.db.range end
    local refresh = function() ns:RefreshModule(key) end
    local b = NewPanel("Range Indicator", mod.title, mod.description ..
        "\nRange is read from your abilities (no yard-exact API exists): melee abilities = 0-5 yd, Auto Shot = 8-35 yd. Out of Auto Shot range but within 28 yd means you are in the dead zone.")
    ModuleHeader(b, key)
    b:Header("Behavior")
    b:Check("Show yard estimate", "Adds the yard range of the current band, e.g. \"5-8 yd\".",
        function() return db().showYards end, function(v) db().showYards = v; refresh() end)
    b:Check("Use a \"Close\" band", "Splits out targets that are in range but just outside the dead zone (uses trade distance).",
        function() return db().useCloseBand end, function(v) db().useCloseBand = v; refresh() end)
    b:Check("Show when you have no target", nil, function() return db().showWhenNoTarget end,
        function(v) db().showWhenNoTarget = v; refresh() end)
    b:Check("Hide while in normal shooting range", "Only show the indicator when something is wrong.",
        function() return db().onlyWhenNotInRange end, function(v) db().onlyWhenNotInRange = v; refresh() end)
    b:Check("Pulse in the dead zone", nil, function() return db().pulseDeadzone end,
        function(v) db().pulseDeadzone = v; refresh() end)
    b:Cycle("Color style", { { value = "bar", text = "Fill the frame" }, { value = "text", text = "Color the text" } },
        function() return db().colorMode end, function(v) db().colorMode = v; refresh() end)
    b:Sound("Sound on entering dead zone", function() return db().deadzoneSound end, function(v) db().deadzoneSound = v end)
    b:Slider("Update interval (seconds)", 0.05, 0.5, 0.05, function() return db().updateInterval end,
        function(v) db().updateInterval = v end, "%.2f", "Lower is more responsive, higher uses less CPU.")
    b:Header("Band colors")
    for _, band in ipairs(mod.BANDS) do
        b:Color(mod.BAND_INFO[band].label, function() return db().colors[band] end, refresh, true)
    end
    DisplayOptions(b, key, { width = { 80, 320 }, height = { 14, 60 } })
    b:Finish()
    return b.panel
end

local function BuildDeadzone()
    local key = "deadzone"
    local mod = ns.modules[key]
    local db = function() return ns.db.deadzone end
    local refresh = function() ns:RefreshModule(key) end
    local b = NewPanel("Dead Zone Timer", mod.title, mod.description ..
        "\nEscape times are estimates from your run speed and the mob's speed: the game does not give exact distances.")
    ModuleHeader(b, key)
    b:Header("Timer")
    b:Check("Count melee range as dead zone time", "You can't shoot in melee range either.",
        function() return db().countMelee end, function(v) db().countMelee = v; refresh() end)
    b:Slider("Warn after (seconds)", 1, 10, 0.5, function() return db().warnAfter end,
        function(v) db().warnAfter = v; refresh() end, "%.1f")
    b:Sound("Warning sound", function() return db().warnSound end, function(v) db().warnSound = v end)
    b:Check("Show this fight's total", nil, function() return db().showFightTotal end,
        function(v) db().showFightTotal = v; refresh() end)
    b:Check("Print a summary after combat", nil, function() return db().combatSummary end,
        function(v) db().combatSummary = v end)
    b:Check("Keep visible in combat (shows \"Clear\")", nil, function() return db().showWhenClear end,
        function(v) db().showWhenClear = v; refresh() end)
    b:Header("Estimator")
    b:Check("Show escape estimate", "Time to get back to 8 yards if you run straight away.",
        function() return db().showEscape end, function(v) db().showEscape = v; refresh() end)
    b:Check("Show approach warning", "Warns when a mob chasing you is close to putting you in the dead zone.",
        function() return db().showApproach end, function(v) db().showApproach = v; refresh() end)
    b:Sound("Approach sound", function() return db().approachSound end, function(v) db().approachSound = v end)
    b:Check("Show tips (Wing Clip, Concussive Shot...)", nil, function() return db().showTips end,
        function(v) db().showTips = v; refresh() end)
    b:Slider("Yards to escape from the dead zone", 0.5, 4, 0.5, function() return db().deadzoneEscapeYards end,
        function(v) db().deadzoneEscapeYards = v end, "%.1f")
    b:Slider("Yards to escape from melee range", 2, 8, 0.5, function() return db().meleeEscapeYards end,
        function(v) db().meleeEscapeYards = v end, "%.1f")
    b:Slider("Assumed distance of the \"Close\" band", 8.5, 14, 0.5, function() return db().closeBandYards end,
        function(v) db().closeBandYards = v end, "%.1f")
    b:Header("Colors")
    b:Color("Timer text", function() return db().timerColor end, refresh)
    b:Color("Warning text", function() return db().warnColor end, refresh)
    b:Color("Timer bar", function() return db().barColor end, refresh, true)
    DisplayOptions(b, key, { width = { 120, 320 } })
    b:Finish()
    return b.panel
end

local function BuildThreat()
    local key = "threat"
    local mod = ns.modules[key]
    local db = function() return ns.db.threat end
    local refresh = function() ns:RefreshModule(key) end
    local b = NewPanel("Pet Threat", mod.title, mod.description ..
        "\n\"You\" is your threat compared to what it takes to pull the mob off your pet (100% = you pull it).")
    ModuleHeader(b, key)
    b:Header("Behavior")
    b:Check("Only show when you have a pet", nil, function() return db().onlyWithPet end,
        function(v) db().onlyWithPet = v; refresh() end)
    b:Check("Hide out of combat when there is no threat", nil, function() return db().hideWhenNoThreat end,
        function(v) db().hideWhenNoThreat = v; refresh() end)
    b:Check("Show threat numbers", nil, function() return db().showNumbers end,
        function(v) db().showNumbers = v; refresh() end)
    b:Slider("Warn at (% of pull threshold)", 50, 100, 5, function() return db().warnPercent end,
        function(v) db().warnPercent = v end, "%d%%")
    b:Sound("Warning sound", function() return db().warnSound end, function(v) db().warnSound = v end)
    b:Sound("Aggro sound", function() return db().aggroSound end, function(v) db().aggroSound = v end)
    b:Sound("Pet lost aggro sound", function() return db().lostAggroSound end, function(v) db().lostAggroSound = v end)
    b:Check("Flash the screen when you get aggro", nil, function() return db().flashOnAggro end,
        function(v) db().flashOnAggro = v end)
    b:Check("Suggest Feign Death on aggro", nil, function() return db().feignHint end,
        function(v) db().feignHint = v; refresh() end)
    b:Header("Colors")
    b:Color("Pet bar", function() return db().petColor end, refresh)
    b:Color("Your bar", function() return db().playerColor end, refresh)
    b:Color("Warning", function() return db().warnColor end, refresh)
    b:Color("Aggro", function() return db().aggroColor end, refresh)
    DisplayOptions(b, key, { width = { 120, 320 }, height = { 8, 30 }, heightKey = "barHeight", heightLabel = "Bar height" })
    b:Finish()
    return b.panel
end

local function BuildImmunity()
    local key = "immunity"
    local mod = ns.modules[key]
    local db = function() return ns.db.immunity end
    local refresh = function() ns:RefreshModule(key) end
    local b = NewPanel("Mob Immunities", mod.title, mod.description ..
        "\nInside dungeons WoW: Forever hides mob names from addons, so there the tooltip uses zone-wide notes, and immunities you see are saved for the zone.")
    ModuleHeader(b, key)
    b:Header("Tooltip")
    b:Check("Show immunities on mob tooltips", nil, function() return db().showInTooltip end,
        function(v) db().showInTooltip = v end)
    b:Check("List the affected abilities", "e.g. Arcane: Hunter's Mark, Arcane Shot, Volley.",
        function() return db().showAbilities end, function(v) db().showAbilities = v end)
    b:Check("Show where each note comes from", "[learned], [Forever], [Classic], [likely], [guess]",
        function() return db().showSource end, function(v) db().showSource = v end)
    b:Check("Show notes (boss tips, zone notes)", nil, function() return db().showNotes end,
        function(v) db().showNotes = v end)
    b:Check("Viper Sting hint on mobs without mana", nil, function() return db().viperHint end,
        function(v) db().viperHint = v end)
    b:Check("Bosses: warn that crowd control likely fails", nil, function() return db().bossHint end,
        function(v) db().bossHint = v end)
    b:Header("Data sources")
    b:Check("Use the built-in database", "Pre-filled from Wowhead Forever and player reports.",
        function() return db().useDatabase end, function(v) db().useDatabase = v end)
    b:Check("Include Classic Era data not yet confirmed on Forever", nil,
        function() return db().includeClassic end, function(v) db().includeClassic = v end)
    b:Check("Use zone-wide rules", "e.g. City of Dalaran: almost everything is immune to Arcane.",
        function() return db().useZoneRules end, function(v) db().useZoneRules = v end)
    b:Check("Use guesses from mob names", "e.g. fire elementals are likely immune to Fire.",
        function() return db().useHeuristics end, function(v) db().useHeuristics = v end)
    b:Header("Learning")
    b:Check("Learn new immunities as you play", nil, function() return db().learn end,
        function(v) db().learn = v; refresh() end)
    b:Check("Announce new immunities in chat", nil, function() return db().announceLearned end,
        function(v) db().announceLearned = v end)
    b:Sound("Sound when one is learned", function() return db().learnSound end, function(v) db().learnSound = v end)
    b:Slider("Match window after your cast (seconds)", 0.5, 3, 0.1, function() return db().castWindow end,
        function(v) db().castWindow = v end, "%.1f", "How long after you cast a spell an \"Immune\" result is credited to it.")
    b:Button("List learned immunities in chat", function() mod:SlashCommand("list") end, 240)
    b:Button("Clear learned immunities", function() StaticPopup_Show("HUNTERSMART_CLEAR_IMMUNE") end, 240)
    b:Header("Colors")
    b:Color("Confirmed immunity", function() return db().immuneColor end, function() end)
    b:Color("Likely immunity", function() return db().likelyColor end, function() end)
    b:Color("Notes", function() return db().noteColor end, function() end)
    b:Finish()
    return b.panel
end

local function BuildMana()
    local key = "mana"
    local mod = ns.modules[key]
    local db = function() return ns.db.mana end
    local refresh = function() ns:RefreshModule(key) end
    local b = NewPanel("Mana Tracker", mod.title, mod.description ..
        "\nIf the game hides your exact mana, the tracker estimates it from your spell costs and shows \"~\".")
    ModuleHeader(b, key)
    b:Header("Estimate")
    b:Slider("Averaging window (seconds)", 5, 30, 1, function() return db().window end,
        function(v) db().window = v end, "%d", "Shorter reacts faster; longer is steadier.")
    b:Slider("Warn when OOM is under (seconds)", 5, 60, 1, function() return db().warnSeconds end,
        function(v) db().warnSeconds = v end, "%d")
    b:Slider("Critical when OOM is under (seconds)", 3, 30, 1, function() return db().criticalSeconds end,
        function(v) db().criticalSeconds = v end, "%d")
    b:Slider("Also warn below mana %", 0, 50, 1, function() return db().lowManaPercent end,
        function(v) db().lowManaPercent = v end, "%d%%")
    b:Sound("Warning sound", function() return db().warnSound end, function(v) db().warnSound = v end)
    b:Header("Display")
    b:Check("Show mana bar", nil, function() return db().showBar end, function(v) db().showBar = v; refresh() end)
    b:Check("Show mana lost per second", nil, function() return db().showRate end,
        function(v) db().showRate = v; refresh() end)
    b:Check("Hide at full mana out of combat", nil, function() return db().hideWhenFull end,
        function(v) db().hideWhenFull = v; refresh() end)
    b:Check("Show casts left", "How many more times you can afford each ability.",
        function() return db().showCastsLeft end, function(v) db().showCastsLeft = v; refresh() end)
    for _, choice in ipairs(mod.CAST_CHOICES) do
        b:Check(ns.SpellName(choice.key), nil, function() return db().casts[choice.key] end,
            function(v) db().casts[choice.key] = v; refresh() end, 20)
    end
    b:Header("Colors")
    b:Color("Plenty of mana", function() return db().okColor end, refresh)
    b:Color("Warning", function() return db().warnColor end, refresh)
    b:Color("Critical", function() return db().critColor end, refresh)
    b:Color("Mana bar", function() return db().barColor end, refresh)
    DisplayOptions(b, key, { width = { 120, 320 } })
    b:Finish()
    return b.panel
end

---------------------------------------------------------------------------
-- Registration
---------------------------------------------------------------------------
StaticPopupDialogs = StaticPopupDialogs or {}
StaticPopupDialogs["HUNTERSMART_RESET"] = {
    text = "Reset all HunterSmart settings to defaults? Learned immunities are kept.",
    button1 = YES or "Yes", button2 = NO or "No",
    OnAccept = function() ns:ResetSettings(); ns.Print("settings reset.") end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}
StaticPopupDialogs["HUNTERSMART_CLEAR_IMMUNE"] = {
    text = "Delete every immunity HunterSmart has learned?",
    button1 = YES or "Yes", button2 = NO or "No",
    OnAccept = function() ns.modules.immunity:ClearLearned() end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}

function ns.InitOptions()
    local main = BuildGeneral()
    local pages = { BuildRange(), BuildDeadzone(), BuildThreat(), BuildImmunity(), BuildMana() }
    if Settings and Settings.RegisterCanvasLayoutCategory then
        local cat = Settings.RegisterCanvasLayoutCategory(main, "HunterSmart")
        for _, p in ipairs(pages) do
            Settings.RegisterCanvasLayoutSubcategory(cat, p, p.name)
        end
        Settings.RegisterAddOnCategory(cat)
        ns.settingsCategory = cat
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(main)
        for _, p in ipairs(pages) do
            p.parent = main.name
            InterfaceOptions_AddCategory(p)
        end
    end
    ns.optionsPanel = main
end

local pendingOpen = CreateFrame("Frame")
pendingOpen:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_REGEN_ENABLED")
    ns.OpenOptions()
end)

function ns.OpenOptions()
    if InCombatLockdown and InCombatLockdown() then
        ns.Print("options will open when combat ends.")
        pendingOpen:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    if ns.settingsCategory and Settings and Settings.OpenToCategory then
        local id = ns.settingsCategory.GetID and ns.settingsCategory:GetID() or ns.settingsCategory.ID
        Settings.OpenToCategory(id)
    elseif InterfaceOptionsFrame_OpenToCategory and ns.optionsPanel then
        InterfaceOptionsFrame_OpenToCategory(ns.optionsPanel)
        InterfaceOptionsFrame_OpenToCategory(ns.optionsPanel)
    end
end
