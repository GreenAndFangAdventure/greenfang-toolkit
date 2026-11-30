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

local _, ns = ...
local str = ns.str

local M = {}
ns.CampMap = M

M.PIN_SIZE = 28
M.MAX_PINS = 40 -- at most this many pins on one map
M.ICONS = { "Interface\\Icons\\Spell_Fire_Fire", "Interface\\Icons\\INV_Misc_Food_15" }
M.COLOR = { 1.00, 0.55, 0.10 }
M.FOCUS_COLOR = { 0.30, 1.00, 0.30 }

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
    if d.tier and ns.Camp.TIER_TEXT[d.tier] then GameTooltip:AddLine(ns.Camp.TIER_TEXT[d.tier], 1, 1, 1) end
    if d.objects and #d.objects > 0 then GameTooltip:AddLine("這個營地有：" .. ns.Camp.objectNames(d.objects), 1, 1, 1, true) end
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
            local c = focused(d) and M.FOCUS_COLOR or M.COLOR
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
    return #list
end
function M.pins() return pins end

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
