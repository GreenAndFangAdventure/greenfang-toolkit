-- CampMap (GF-007-B/C): the guild members' campfires (one pin per fire, however many report it) on the game's world map.
-- The same way as the sleeping-bag pins (SleepingBagMap.lua, not changed):
-- small frames on WorldMapFrame:GetCanvas(), placed when the map shows or
-- changes zone, only for the fires on the map shown. Game art only (a fire
-- spell icon in the minimap tracking border; SleepingBagMap's file lists
-- are reused). No per-frame script, no animation; the minute countdown
-- (Camp.tick) removes a fire that has run out.
--   「在地圖上顯示會友營火」 off: no pins, except the one fire picked on the
--   page (看地圖), so that button still shows where it is. Only this client
--   is affected.
-- GF-007-E: the time left in small outlined words under each pin (「7 分」,
-- 「<1 分」: Camp.fireTime), above it when that place is
-- taken by another pin or its words, not shown when both are (the tooltip
-- still has it). The words are the pin's own child, so they grow and shrink
-- with the map exactly as the pins do and keep their places among them.
-- Redrawn with the pins (the minute countdown while the map is open).

local _, ns = ...
local str = ns.str

local M = {}
ns.CampMap = M

M.PIN_SIZE = 28
M.MAX_PINS = 40 -- at most this many pins on one map
M.ICONS = { "Interface\\Icons\\Spell_Fire_Fire", "Interface\\Icons\\INV_Misc_Food_15" }
M.COLOR = { 1.00, 0.55, 0.10 }
M.FOCUS_COLOR = { 0.30, 1.00, 0.30 }
M.LABEL_H = 14 -- the words' height on the canvas (GameFontHighlightSmall, 12 px)
M.LABEL_COLOR = { 1.00, 0.82, 0.00 }
-- GF-035-F: a fire only people outside the guild report (Camp.fires .outside).
M.XG_COLOR = { 0.35, 0.70, 1.00 }
M.XG_LABEL_COLOR = { 0.55, 0.82, 1.00 }

local function fn(t, k) return type(t) == "table" and type(t[k]) == "function" end
local function call(f, ...)
    local ok, a, b = pcall(f, ...)
    if ok then return a, b end
    return nil
end

local pins = {}
M.focus = nil -- { a } the fire picked with 看地圖 (shown even when the switch is off)
local function focused(d) return M.focus ~= nil and d.authors ~= nil and d.authors[M.focus.a] == true end

function M.canShow()
    local wm = rawget(_G, "WorldMapFrame")
    return fn(wm, "GetCanvas") and fn(wm, "GetMapID") and true or false
end
function M.isShown()
    local wm = rawget(_G, "WorldMapFrame")
    return wm ~= nil and wm.IsShown ~= nil and wm:IsShown() and true or false
end

local function tooltip(self)
    local d = self.fire
    if not (d and GameTooltip) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(str(d.name) .. " 的營火", 1, 0.82, 0)
    GameTooltip:AddLine(ns.Camp.fireTimeText(d), 1, 1, 1)
    GameTooltip:AddLine(ns.Camp.fireTimeWhy(d), 0.8, 0.8, 0.8, true) -- GF-007-E
    local tierName = d.tier and ns.Camp.tierName(d.tier) -- GF-007-G: the game's name
    if tierName then GameTooltip:AddLine(tierName, 1, 1, 1) end
    if d.objects and #d.objects > 0 then GameTooltip:AddLine("這個營地有：" .. ns.Camp.objectNames(d.objects), 1, 1, 1, true) end
    M.xgTip(d) -- GF-035-F
    if ns.Layer then ns.Layer.fireTip(d) end -- GF-038-A: 同位面 only
    GameTooltip:Show()
end

local function newPin(canvas, i)
    local p = CreateFrame("Frame", "GreenFangToolkit_CampPin" .. i, canvas)
    p:SetSize(M.PIN_SIZE, M.PIN_SIZE)
    if p.SetFrameStrata then p:SetFrameStrata("HIGH") end
    local SBM = ns.SleepingBagMap
    local setFirst = SBM and SBM.setFirst or function(tex, list) tex:SetTexture(list[1]); return list[1] end
    p.icon = p:CreateTexture(nil, "ARTWORK")
    p.icon:SetSize(18, 18)
    p.icon:SetPoint("CENTER", p, "CENTER", 0, 0)
    p.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    p.iconFile = setFirst(p.icon, M.ICONS)
    p.border = p:CreateTexture(nil, "OVERLAY")
    local b = SBM and setFirst(p.border, SBM.BORDERS) or nil
    if b then
        local size = math.floor(b.size * M.PIN_SIZE / 32 + 0.5)
        p.border:SetSize(size, size)
        if b.anchor == "TOPLEFT" then p.border:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
        else p.border:SetPoint("CENTER", p, "CENTER", 0, 0) end
    end
    -- GF-007-E: the time left, small and outlined (as the minimap badge).
    p.label = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if p.label.GetFont and p.label.SetFont then
        local path, size = p.label:GetFont()
        if path then pcall(p.label.SetFont, p.label, path, size, "OUTLINE") end
    end
    if p.label.SetWordWrap then p.label:SetWordWrap(false) end
    p:EnableMouse(true)
    p:SetScript("OnEnter", tooltip)
    p:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    p:Hide()
    return p
end

-- The fires to draw on mapID now.
function M.firesOn(mapID)
    local out = {}
    for _, d in ipairs(ns.Camp.fires()) do
        if d.mapID == mapID and d.x and d.y and (ns.Camp.mapOn() or focused(d)) then
            out[#out + 1] = d
            if #out >= M.MAX_PINS then break end
        end
    end
    return out
end

local hooked = false
local function hook()
    if hooked then return end
    local wm = rawget(_G, "WorldMapFrame")
    if not M.canShow() then return end
    hooked = true
    if wm.HookScript then
        wm:HookScript("OnShow", function() M.refresh(); ns.Camp.tick() end)
        wm:HookScript("OnHide", function() M.focus = nil; for _, p in ipairs(pins) do p:Hide() end end)
    end
    if type(hooksecurefunc) == "function" then
        if type(wm.OnMapChanged) == "function" then pcall(hooksecurefunc, wm, "OnMapChanged", M.refresh) end
        pcall(hooksecurefunc, wm, "SetMapID", M.refresh)
    end
end
M.hook = hook

function M.refresh()
    hook()
    local wm = rawget(_G, "WorldMapFrame")
    if not (wm and M.canShow() and M.isShown()) then
        for _, p in ipairs(pins) do p:Hide() end
        return 0
    end
    local canvas = call(wm.GetCanvas, wm)
    local shown = call(wm.GetMapID, wm)
    local w = canvas and (ns.num((canvas:GetWidth())) or 0) or 0
    local h = canvas and (ns.num((canvas:GetHeight())) or 0) or 0
    local list = (canvas and w > 0 and h > 0) and M.firesOn(shown) or {}
    for i = #pins + 1, #list do pins[i] = newPin(canvas, i) end
    for i, p in ipairs(pins) do
        local d = list[i]
        if d then
            local c = focused(d) and M.FOCUS_COLOR or (d.outside and M.XG_COLOR) or M.COLOR
            p.fire = d
            p.border:SetVertexColor(c[1], c[2], c[3])
            p:ClearAllPoints()
            p.px, p.py = d.x / 1000 * w, -d.y / 1000 * h
            p:SetPoint("CENTER", canvas, "TOPLEFT", p.px, p.py)
            p:Show()
        else
            p.fire = nil
            p:Hide()
        end
    end
    M.placeLabels(#list)
    return #list
end

-- GF-007-E: a rectangle on the canvas, y up (the pins' py are negative).
local function overlaps(a, b) return a.l < b.r and b.l < a.r and a.b < b.t and b.b < a.t end
-- The width of a pin's words (the client's measure; the upper estimate before it can).
function M.labelWidth(fs) return ns.measure(fs) end
-- The words of the first n pins: under the pin, else above it, else none.
function M.placeLabels(n)
    local half = M.PIN_SIZE / 2
    local taken = {}
    for i = 1, n do
        local p = pins[i]
        taken[#taken + 1] = { l = p.px - half, r = p.px + half, b = p.py - half, t = p.py + half }
    end
    local now = ns.Camp.now()
    for i = 1, n do
        local p = pins[i]
        local _, _, text = ns.Camp.fireTime(p.fire, now)
        if ns.Layer then text = ns.Layer.fireCell(p.fire, text) end -- GF-038-A: 「7 分｜同位面」
        local fs = p.label
        fs:SetText(text)
        local c = p.fire.outside and M.XG_LABEL_COLOR or M.LABEL_COLOR -- GF-007-G: always a placer's estimate; GF-035-F
        if fs.SetTextColor then fs:SetTextColor(c[1], c[2], c[3]) end
        local lw = M.labelWidth(fs) / 2
        local below = { l = p.px - lw, r = p.px + lw, t = p.py - half, b = p.py - half - M.LABEL_H }
        local above = { l = p.px - lw, r = p.px + lw, b = p.py + half, t = p.py + half + M.LABEL_H }
        p.labelAt, p.labelRect = nil, nil
        for _, try in ipairs({ { "below", below }, { "above", above } }) do
            local free = true
            for j, r in ipairs(taken) do
                if j ~= i and overlaps(try[2], r) then free = false; break end
            end
            if free then p.labelAt, p.labelRect = try[1], try[2]; break end
        end
        fs:ClearAllPoints()
        if p.labelAt == "below" then fs:SetPoint("TOP", p, "BOTTOM", 0, 0)
        elseif p.labelAt == "above" then fs:SetPoint("BOTTOM", p, "TOP", 0, 0) end
        if p.labelAt then
            taken[#taken + 1] = p.labelRect
            fs:Show()
        else
            fs:Hide()
        end
    end
end
function M.pins() return pins end

-- GF-035-F: a fire someone outside the guild reports: the X0 source tag
-- (公會外｜其他公會（自稱：…）, its colour) under the tooltip. Nothing when none.
function M.xgTip(d)
    local x = d and d.xg
    if not (x and GameTooltip) then return false end
    local c = ns.COLOR[x.color] or ns.COLOR.muted
    GameTooltip:AddLine("公會外｜" .. str(x.label), c[1], c[2], c[3], true)
    return true
end

-- 看地圖 on a row: the world map on that fire's map, its pin green.
function M.show(d)
    if ns.inCombat() then return false, "combat" end
    if not (d and d.mapID) then return false, "none" end
    local wm = rawget(_G, "WorldMapFrame")
    M.focus = { a = d.a }
    if not (wm and wm.IsShown and wm:IsShown()) then
        if type(rawget(_G, "OpenWorldMap")) == "function" then call(OpenWorldMap, d.mapID)
        elseif type(rawget(_G, "ToggleWorldMap")) == "function" then call(ToggleWorldMap)
        elseif type(rawget(_G, "ShowUIPanel")) == "function" and wm then call(ShowUIPanel, wm) end
    end
    if fn(wm, "SetMapID") then call(wm.SetMapID, wm, d.mapID) end
    M.refresh()
    ns.Camp.tick()
    return M.canShow() and "canvas" or "map"
end

ns.Camp.onChange(function()
    hook()
    if M.isShown() then M.refresh() end
end)
pcall(hook) -- the world map is there at load on Forever (Blizzard_WorldMap); else the first change hooks it
