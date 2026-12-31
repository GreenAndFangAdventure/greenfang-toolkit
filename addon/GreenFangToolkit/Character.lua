-- Character module (GF-001-D6): the logged-in character at a glance, with a
-- class icon and one icon plus progress bar (current / max skill) per
-- profession. Uses only built-in textures (Icons.lua). Works in any guild.
-- GF-001-D8: clicking a profession that has a window opens it (a secure
-- spell button laid over the row, Professions.lua); not in combat.
-- GF-010 (spec v2.0 §5.1): the personnel file. The left half stays as it was
-- (basic data, professions = 專業資歷 with the existing recipe and 我的服務
-- editors, nothing stored twice); ProfileUI.lua fills the right half (職責定位,
-- 我的業務, 個人需求 once GF-009 is in).

local _, ns = ...
local str = ns.str
local Icons = ns.Icons
local L, Lf, N_ = ns.L, ns.Lf, ns.N_ -- GF-070-A: the toolkit's language

local Character = {}
ns.Character = Character

local MAX_ROWS = 6
local BAR_TEXTURE = "Interface\\TargetingFrame\\UI-StatusBar"
local panel, classIcon, nameLine, infoLine, guildLine, locationLine, profTitle, emptyLine
local profRows = {}
Character.profRows = profRows -- GF-UI-K: tests look at the rows
Character.RECIPE_GAP, Character.RECIPE_W = 10, 120 -- GF-UI-K: bar 46..426, text 436..556 (row 560)

-- "151 / 225", or just the current value when the maximum is unknown.
function Character.skillText(p)
    if type(p.rank) ~= "number" then return L("未知") end
    if type(p.max) == "number" and p.max > 0 then return string.format("%d / %d", p.rank, p.max) end
    return tostring(p.rank)
end

-- 0..1 fill of the bar, or nil when there is no maximum to compare with.
function Character.skillFraction(p)
    if type(p.rank) ~= "number" or type(p.max) ~= "number" or p.max <= 0 then return nil end
    return math.max(0, math.min(1, p.rank / p.max))
end

-- "配方 120 個", or "" (GF-001-D19: no times, no hints).
function Character.recipeText(prof)
    local id = ns.Professions.skillLineOf(prof)
    if not (id and ns.Recipes and ns.Recipes.CRAFTS[id]) then return "" end
    local r = ns.Recipes.of(ns.Data.player().guid, id)
    if not r then return "" end
    return ns.Ln("配方 %d 個", #r.ids)
end

function Character.locationText()
    local loc = ns.Data.location()
    if not loc then return L("所在地：目前無法取得") end
    local text = loc.subZone and Lf("%s，%s", loc.zone, loc.subZone) or loc.zone
    return Lf("所在地：%s", text)
end

local function newProfRow(i)
    local row = CreateFrame("Frame", nil, panel)
    row:SetSize(560, 40)
    row:SetPoint("TOPLEFT", panel, "TOPLEFT", 22, -176 - (i - 1) * 46)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(36, 36)
    row.icon:SetPoint("LEFT", row, "LEFT", 0, 0)
    row.name = row:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT)
    row.name:SetPoint("TOPLEFT", row, "TOPLEFT", 46, -2)
    row.name:SetWidth(200)
    row.name:SetJustifyH("LEFT")
    row.bar = CreateFrame("StatusBar", nil, row)
    row.bar:SetSize(380, 18) -- GF-UI-D: fits the 16 px value
    row.bar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 46, 4)
    row.bar:SetStatusBarTexture(BAR_TEXTURE)
    row.bar:SetStatusBarColor(0.33, 0.78, 0.55)
    row.bar:SetMinMaxValues(0, 1)
    row.barBg = row.bar:CreateTexture(nil, "BACKGROUND")
    row.barBg:SetAllPoints()
    ns.Theme.color(row.barBg, ns.Theme.C.input)
    row.value = row.bar:CreateFontString(nil, "OVERLAY", ns.LABEL_FONT)
    row.value:SetPoint("CENTER", row.bar, "CENTER", 0, 0)
    -- GF-UI-K (owner: 「配方 N 個」 sat on the bar's top edge): right of the bar,
    -- on its middle line, in the row's remaining width.
    row.recipes = row:CreateFontString(nil, "ARTWORK", ns.DISABLED_FONT)
    row.recipes:SetPoint("LEFT", row.bar, "RIGHT", Character.RECIPE_GAP, 0)
    row.recipes:SetWidth(Character.RECIPE_W)
    row.recipes:SetJustifyH("LEFT")
    if row.recipes.SetWordWrap then row.recipes:SetWordWrap(false) end
    row.valueOnly = row:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
    row.valueOnly:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 46, 4)
    profRows[i] = row
    return row
end

function Character.refresh()
    if not panel then return end
    local p = ns.Sync.player()
    local color = Icons.classColor(p.classToken)
    Character.drawPortrait(p.classToken)
    nameLine:SetText(str(p.name) ~= "" and p.name or L("未知角色"))
    nameLine:SetTextColor(color[1], color[2], color[3])
    infoLine:SetText(Lf("等級 %s　%s　%s",
        p.level and tostring(p.level) or "?", str(p.race), str(p.class)))
    if p.guild then
        guildLine:SetText(Lf("公會：%s　會階：%s", p.guild, str(p.guildRank) ~= "" and p.guildRank or L("未知")))
    else
        guildLine:SetText(L("公會：無"))
    end
    locationLine:SetText(Character.locationText())
    local profs = ns.Professions.ordered((ns.Data.ownProfessionsDetailed()))
    emptyLine:SetText(#profs == 0 and L("還沒有學專業技能。") or "")
    for i = 1, math.min(#profs, MAX_ROWS) do
        local prof = profs[i]
        local row = profRows[i] or newProfRow(i)
        local hasIcon = Icons.setProfessionIcon(row.icon, prof)
        row.name:ClearAllPoints()
        row.name:SetPoint("TOPLEFT", row, "TOPLEFT", hasIcon and 46 or 0, -2)
        row.name:SetText(prof.name)
        local fraction = Character.skillFraction(prof)
        row.bar:ClearAllPoints()
        row.bar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", hasIcon and 46 or 0, 4)
        if fraction then
            row.bar:SetMinMaxValues(0, prof.max)
            row.bar:SetValue(prof.rank)
            row.value:SetText(Character.skillText(prof))
            row.bar:Show()
            row.valueOnly:SetText("")
        else
            row.bar:Hide()
            row.valueOnly:SetText(Lf("技能點：%s", Character.skillText(prof)))
        end
        row.recipes:SetText(Character.recipeText(prof))
        row:Show()
        -- Secure spell button over the row (only professions with a window).
        ns.Professions.bind("character", i, row, prof, 0, 0, 560, 40)
    end
    for i = #profs + 1, #profRows do profRows[i]:Hide() end
    ns.Professions.hideFrom("character", math.min(#profs, MAX_ROWS) + 1)
    -- GF-010: the existing editors (配方 / 我的服務) only where they work here.
    local inGuild = ns.guildState() == "guild"
    if Character.recipesButton then
        if inGuild and ns.Recipes and p.guid then Character.recipesButton:Show() else Character.recipesButton:Hide() end
    end
    if Character.servicesButton then
        if inGuild and ns.OrdersUI and ns.OrdersUI.openServices then Character.servicesButton:Show() else Character.servicesButton:Hide() end
    end
    if ns.ProfileUI then ns.ProfileUI.refresh() end
end

-- GF-UI-M (owner: 「我個人頭像請用個人頭像」): the character's own portrait
-- (Icons.setUnitPortrait); without it the class icon. The race head by sex
-- moved to the left bar's 職工檔案 icon (Icons.navPortraitAtlas).
function Character.drawPortrait(classToken)
    if not classIcon then return nil end
    local mode = Icons.setUnitPortrait(classIcon, "player")
    if not mode then
        if classIcon.SetTexCoord then classIcon:SetTexCoord(0, 1, 0, 1) end
        Icons.setClassIcon(classIcon, classToken or ns.Sync.player().classToken)
        mode = "class"
    end
    Character.portrait = mode
    return mode
end

-- GF-UI-M: the game says the portrait changed (the model loaded after the
-- page was drawn, a new look): set it again, only while the page is on
-- screen and out of combat (the next refresh draws it otherwise).
Character.PORTRAIT_EVENTS = { "UNIT_PORTRAIT_UPDATE", "PORTRAITS_UPDATED" }
Character.portraitRedraws = 0
function Character.onPortraitEvent(event, unit)
    if event == "UNIT_PORTRAIT_UPDATE" and unit ~= "player" then return false end
    if not (panel and ns.Framework.isModuleShown("character")) or ns.inCombat() then return false end
    Character.portraitRedraws = Character.portraitRedraws + 1
    Character.drawPortrait()
    return true
end
do
    local f = CreateFrame("Frame")
    for _, e in ipairs(Character.PORTRAIT_EVENTS) do pcall(f.RegisterEvent, f, e) end
    f:SetScript("OnEvent", function(_, event, unit) Character.onPortraitEvent(event, unit) end)
    Character.portraitFrame = f
end

local function build(p)
    panel = p
    classIcon = p:CreateTexture(nil, "ARTWORK")
    classIcon:SetSize(52, 52)
    classIcon:SetPoint("TOPLEFT", p, "TOPLEFT", 22, -40)
    Character.portraitTexture = classIcon -- GF-UI-K: tests and /gftk probe look at it
    nameLine = p:CreateFontString(nil, "ARTWORK", ns.TITLE_FONT)
    nameLine:SetPoint("TOPLEFT", p, "TOPLEFT", 86, -42)
    nameLine:SetJustifyH("LEFT")
    infoLine = p:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
    infoLine:SetPoint("TOPLEFT", p, "TOPLEFT", 86, -66)
    infoLine:SetJustifyH("LEFT")
    guildLine = p:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
    guildLine:SetPoint("TOPLEFT", p, "TOPLEFT", 22, -104)
    guildLine:SetWidth(560)
    guildLine:SetJustifyH("LEFT")
    locationLine = p:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
    locationLine:SetPoint("TOPLEFT", p, "TOPLEFT", 22, -124)
    locationLine:SetWidth(560)
    locationLine:SetJustifyH("LEFT")
    profTitle = p:CreateFontString(nil, "ARTWORK", ns.Theme.FONT.header) -- GF-UI-D: a gold section header
    profTitle:SetPoint("TOPLEFT", p, "TOPLEFT", 22, -152)
    profTitle:SetText(L("專業技能"))
    emptyLine = p:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
    emptyLine:SetPoint("TOPLEFT", p, "TOPLEFT", 22, -176)
    -- GF-010 (§5.1 專業資歷與接單設定): the recipe page and 我的服務, reused.
    Character.recipesButton = ns.OrdersUI.textButton(p, N_("配方"), function()
        local guid = ns.Data.player().guid
        if guid and ns.Recipes and ns.Recipes.show then ns.Recipes.show(guid) end
    end)
    Character.recipesButton:SetPoint("TOPLEFT", p, "TOPLEFT", 140, -146)
    Character.servicesButton = ns.OrdersUI.textButton(p, N_("我的服務"), function() ns.OrdersUI.openServices() end)
    Character.servicesButton:SetPoint("LEFT", Character.recipesButton, "RIGHT", 10, 0)
    if ns.ProfileUI then ns.ProfileUI.build(p) end
    -- The buttons live on UIParent: hide them with the page (out of combat;
    -- in combat they are already hidden).
    p:HookScript("OnHide", function() ns.Professions.hideFrom("character", 1) end)
end

ns.Sync.onChange(function()
    if panel and ns.Framework.isModuleShown("character") then Character.refresh() end
end)
ns.Share.onUpdate(function(a)
    if a == ns.Share.selfAuthor() and panel and ns.Framework.isModuleShown("character") then
        Character.refresh()
    end
end)

-- GF-010: own role changes redraw the page.
if ns.Profile then
    ns.Profile.onChange(function()
        if panel and ns.Framework.isModuleShown("character") then Character.refresh() end
    end)
end

ns.Framework.register({
    id = "character",
    title = N_("職工檔案"),
    order = 15,
    create = build,
    show = Character.refresh,
})
