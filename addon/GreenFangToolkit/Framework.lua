-- Framework (GF-000-A): module registry, the single unified window (module list
-- on the left, module content on the right) and the single minimap entry.
--
-- A module is a table passed to ns.Framework.register:
--   id        unique string ("roster", "sleepingbag", ...)
--   title     shown in the module list and the window title
--   order     sort order in the list (smaller first)
--   available optional function() -> boolean; false hides the entry
--             (not released yet, no permission, wrong faction, ...)
--   noGuild   optional key of ns.NO_GUILD_TEXT (GF-026-A): without a guild the
--             page shows that one sentence instead of itself (create/show
--             are not called).
--   create    function(panel) builds the module's widgets into panel, once
--   show      optional function(panel) called every time the module is shown
--   hide      optional function(panel)
-- GF-UI-E (spec v2.0 §3), optional, so every older register() still works:
--   entry     which main entry the page belongs to: "profile" 職工檔案,
--             "directory" 職工名冊, "crafting" 委託業務, "logistics" 物資調度,
--             "adventure" 冒險業務, "handbook" 冒險指南, or "settings" 事務設定
--             (the bottom button). Left out: F.DEFAULT_ENTRY[id]; a page with
--             neither gets an entry of its own after the six (named def.short or
--             def.title), so nothing that registered before disappears.
--   subTitle  the page's name on the sub-tab row (2-4 characters); else
--             F.NAMES.page[id], def.short, def.title.
--   subOrder  order among the pages of one entry (smaller first); else order.
-- An entry with no available page is hidden. The pages of one entry switch on
-- the sub-tab row at the top of the content area. All names: F.NAMES.
-- Module settings live in GreenFangToolkitDB.settings.modules[id] (GF Sync ignores
-- settings). Per-character state lives in .characters[<GUID>] inside that table.

local _, ns = ...

---------------------------------------------------------------------------
-- Combat state (GF-001-D8). InCombatLockdown() is still false while
-- PLAYER_REGEN_DISABLED runs, so that event sets this flag first.
-- GF-001-D9 (D-012): the 「同步到網站」 button and its /reload dialog are
-- gone; uploading happens only after logout.
---------------------------------------------------------------------------

ns.combatFlag = false

-- PLAYER_REGEN_DISABLED: last moment before the lockdown. Hide every
-- protected frame of ours so none can be clicked (or changed) in combat.
function ns.onCombatStart()
    ns.combatFlag = true
    if ns.Professions then ns.Professions.hideAll() end
end

function ns.onCombatEnd()
    ns.combatFlag = false
end

local str = ns.str
-- GF-070-A: the toolkit's language (Locale.lua); the Chinese text is the key.
local L, Lf, N_ = ns.L, ns.Lf, ns.N_

local F = {}
ns.Framework = F

F.WINDOW_NAME = "GreenFangToolkit_MainWindow"
F.NAV_WIDTH = 160
-- GF-070-A (GF-069-A B-4): English names are about twice as wide; the module
-- list is this wide in English (set when the window is built), Chinese 160.
F.NAV_WIDTH_EN = 196
-- GF-002-E (owner: 「請調整大一點」): wider and taller, so the names fit on the rows.
F.PANEL_WIDTH, F.PANEL_HEIGHT = 1100, 680 -- GF-002-F: 36 px rows
-- GF-UI-E: the sub-tab row above every page. The page keeps its own 680 px
-- (it is moved down, not squeezed); the window grows by this much.
F.SUBTAB_H = 40
F.SUBTAB_Y = -35 -- the row's buttons, from the window's top (under the title line)

local modules, byId = {}, {}
local window, navButtons, panels, currentId = nil, {}, {}, nil
local subTabs = {}
local lastPage = {} -- entry -> the page last open there (this session only; lastModule is saved)
local minimapButton

---------------------------------------------------------------------------
-- GF-UI-E: the six entries (spec v2.0 §3), their names and icons. Every name
-- shown in the navigation is in F.NAMES (also ns.NAMES), so a new name is one
-- line here. Other files may add their page names (F.NAMES.page[id] = "...").
---------------------------------------------------------------------------

F.ENTRIES = { "profile", "directory", "crafting", "logistics", "adventure", "handbook" }
F.SETTINGS_ENTRY = "settings"
F.NAMES = {
    entry = {
        profile = N_("職工檔案"), directory = N_("職工名冊"), crafting = N_("委託業務"),
        logistics = N_("物資調度"), adventure = N_("冒險業務"), handbook = N_("冒險指南"),
        settings = N_("事務設定"),
    },
    -- Sub-tab names of the pages there are today (spec §3 建議子頁).
    page = {
        character = N_("角色資料"), roster = N_("在籍職工"), recipes = N_("工匠配方"), orders = N_("製作委託"),
        adventure = N_("業務大廳"), sleepingbag = N_("睡袋指南"), supply = N_("調貨所"), -- GF-026-A3: the theme's name (Themes.lua) replaces it -- GF-UI-K: the owner's name, now only on the tab (the title says 物資調度)
    },
    settingsTip = N_("同步與診斷"),
}
ns.NAMES = F.NAMES

-- Pages that registered without an entry, by id (the ones of today, and the
-- ids the first-wave sessions use: GF-010 profile, GF-009 supply, GF-012 bank).
F.DEFAULT_ENTRY = {
    character = "profile", profile = "profile",
    roster = "directory",
    recipes = "crafting", orders = "crafting",
    supply = "logistics", bank = "logistics",
    adventure = "adventure",
    sleepingbag = "handbook",
}

-- The game's own icons, each with fallbacks (MANUAL §3uie).
F.ENTRY_ICON = {
    -- GF-UI-J (owner, 0.16.2): the game's own orc head (a Horde guild), then the human head.
    profile = { "Interface\\Icons\\INV_Misc_Head_Orc_01", "Interface\\Icons\\INV_Misc_Head_Human_01",
        "Interface\\Icons\\INV_Misc_Note_01" },
    -- GF-UI-F: a group of people; GF-UI-J (owner): the Horde battle standard first,
    -- then the group-finder heads, then the guild tabard; never a book (冒險指南 is the book).
    directory = { "Interface\\Icons\\INV_BannerPVP_01", "Interface\\Icons\\INV_Misc_GroupLooking", "Interface\\Icons\\INV_Shirt_GuildTabard_01",
        "Interface\\Icons\\INV_Misc_Note_02" },
    crafting = { "Interface\\Icons\\Trade_BlackSmithing", "Interface\\Icons\\INV_Hammer_20" },
    logistics = { "Interface\\Icons\\INV_Box_01", "Interface\\Icons\\INV_Misc_Bag_08" },
    adventure = { "Interface\\Icons\\INV_Misc_Map_01", "Interface\\Icons\\INV_Sword_04" },
    handbook = { "Interface\\Icons\\INV_Misc_Book_11", "Interface\\Icons\\INV_Misc_Book_09" },
    settings = { "Interface\\Icons\\INV_Misc_Gear_01", "Interface\\Icons\\Trade_Engineering" },
    page = { "Interface\\Icons\\INV_Misc_Note_01" }, -- an entry of its own (no entry given)
}
-- GF-026-A A2 (owner 2026-12-05, LOG #711): an Alliance character (by its
-- faction, not the theme): the human head and the Alliance battle standard.
F.ENTRY_ICON_ALLIANCE = {
    profile = { "Interface\\Icons\\INV_Misc_Head_Human_01", "Interface\\Icons\\INV_Misc_Note_01" },
    directory = { "Interface\\Icons\\INV_BannerPVP_02", "Interface\\Icons\\INV_Misc_GroupLooking", "Interface\\Icons\\INV_Shirt_GuildTabard_01",
        "Interface\\Icons\\INV_Misc_Note_02" },
}
-- The icon list of an entry for this character.
function F.entryIcons(key)
    if ns.Icons.isAlliance() and F.ENTRY_ICON_ALLIANCE[key] then return F.ENTRY_ICON_ALLIANCE[key] end
    return F.ENTRY_ICON[key] or F.ENTRY_ICON.page
end
-- What each entry button shows (the probe page lists it): key -> atlas or path.
F.navShown = {}
F.NAV_ICON = 22 -- GF-UI-G: 22 px in the module list (22-24)

---------------------------------------------------------------------------
-- Registry
---------------------------------------------------------------------------

function F.register(def)
    assert(type(def) == "table" and type(def.id) == "string", "module needs an id")
    if byId[def.id] then return byId[def.id] end
    def.order = def.order or 100
    def.title = def.title or def.id
    byId[def.id] = def
    modules[#modules + 1] = def
    table.sort(modules, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return a.id < b.id
    end)
    return def
end

function F.get(id) return byId[id] end

local function isAvailable(def)
    if type(def.available) ~= "function" then return true end
    local ok, result = pcall(def.available)
    return ok and result == true
end

-- Modules the current character may see, in list order.
function F.availableModules()
    local list = {}
    for _, def in ipairs(modules) do
        if isAvailable(def) then list[#list + 1] = def end
    end
    return list
end

-- GF-UI-E: the entry a page belongs to (see the top of this file).
local function knownEntry(key)
    return type(key) == "string" and F.NAMES.entry[key] ~= nil
end
function F.entryOf(def)
    if not def then return nil end
    if knownEntry(def.entry) then return def.entry end
    local d = F.DEFAULT_ENTRY[def.id]
    if knownEntry(d) then return d end
    return "page:" .. def.id
end

-- GF-070-A: the names in the toolkit's language (L gives the text itself in Chinese).
function F.entryName(key)
    if F.NAMES.entry[key] then return L(F.NAMES.entry[key]) end
    local id = type(key) == "string" and key:match("^page:(.+)$")
    local def = id and byId[id]
    if def then return L(def.short or F.SHORT_TITLE[def.id] or def.title) end
    return tostring(key or "")
end

function F.pageTitle(def)
    if not def then return "" end
    return L(def.subTitle or F.NAMES.page[def.id] or def.short or def.title)
end

local function subOrder(def) return def.subOrder or def.order end

-- The available pages of one entry, in sub-tab order.
function F.pagesOf(key)
    local list = {}
    for _, def in ipairs(F.availableModules()) do
        if F.entryOf(def) == key then list[#list + 1] = def end
    end
    table.sort(list, function(a, b)
        if subOrder(a) ~= subOrder(b) then return subOrder(a) < subOrder(b) end
        return a.id < b.id
    end)
    return list
end

-- The entries to show, in order: { key, name, pages }. The six first (only
-- those with a page), then pages with an entry of their own (by order).
-- 事務設定 is not in this list (it sits at the bottom, F.settingsPages()).
function F.entries()
    local out, seen = {}, {}
    for _, key in ipairs(F.ENTRIES) do
        local pages = F.pagesOf(key)
        if #pages > 0 then out[#out + 1] = { key = key, name = F.entryName(key), pages = pages } end
        seen[key] = true
    end
    seen[F.SETTINGS_ENTRY] = true
    for _, def in ipairs(F.availableModules()) do
        local key = F.entryOf(def)
        if not seen[key] then
            seen[key] = true
            out[#out + 1] = { key = key, name = F.entryName(key), pages = F.pagesOf(key) }
        end
    end
    return out
end
function F.settingsPages() return F.pagesOf(F.SETTINGS_ENTRY) end

-- The page an entry opens: the one last open there, else its first.
function F.entryPage(key)
    local pages = F.pagesOf(key)
    local last = lastPage[key]
    for _, def in ipairs(pages) do
        if def.id == last then return def end
    end
    return pages[1]
end
function F.currentEntry() return currentId and F.entryOf(byId[currentId]) or nil end

---------------------------------------------------------------------------
-- Settings helpers
---------------------------------------------------------------------------

function F.moduleSettings(id)
    local settings = ns.settings()
    if type(settings.modules) ~= "table" then settings.modules = {} end
    if type(settings.modules[id]) ~= "table" then settings.modules[id] = {} end
    return settings.modules[id]
end

-- Stable key for the logged-in character: its GUID, or nil (nothing is
-- stored then). GF-FIX-B (review low-11, savedvariables §5): never a name.
function F.charKey()
    local g = ns.selfGUID and ns.selfGUID()
    if type(g) == "string" and g:match("^Player%-") then return g end
    return nil
end

function F.charState(id)
    local key = F.charKey()
    if not key then return {} end
    local ms = F.moduleSettings(id)
    if type(ms.characters) ~= "table" then ms.characters = {} end
    if type(ms.characters[key]) ~= "table" then ms.characters[key] = {} end
    return ms.characters[key]
end

---------------------------------------------------------------------------
-- Unified window
---------------------------------------------------------------------------

local function createWindow()
    if window then return window end
    -- GF-026-A A2: the theme's colours go in before anything is built.
    if ns.Themes then pcall(ns.Themes.refresh) end
    -- GF-070-A: the wider module list in English (before anything is placed by it).
    if ns.Locale and ns.Locale.isEnglish() then F.NAV_WIDTH = F.NAV_WIDTH_EN end
    -- GF-UI-D: the theme's window (dark panel, 1 px line, gold title, the X).
    local f = ns.Theme.window(F.WINDOW_NAME, UIParent, F.NAV_WIDTH + F.PANEL_WIDTH + 10, F.PANEL_HEIGHT + F.SUBTAB_H, true) -- GF-UI-V3: main, no sub-window look
    if ns.Theme.C.main then ns.Theme.color(f.gfOpaque, ns.Theme.C.main) end -- GF-UI-G: the main window, more opaque
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetClampedToScreen(true)
    ns.escRegister(f, ns.ESC_LEVEL.window) -- GF-002-E: ESC closes the windows above it first
    local nav = CreateFrame("Frame", nil, f)
    nav:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -32)
    nav:SetSize(F.NAV_WIDTH - 14, F.PANEL_HEIGHT + F.SUBTAB_H - 44)
    -- GF-UI-D: the module list is a faint panel with a line on its right.
    nav.bg = ns.Theme.fill(nav, ns.Theme.C.side or ns.Theme.C.panel, "BACKGROUND") -- GF-UI-G / GF-UI-J: #292724
    nav.line = ns.Theme.vline(nav, 0, 0, 0, nil, true)
    f.nav = nav
    -- GF-UI-E: the sub-tab row over the page, with a thin line under it.
    local bar = CreateFrame("Frame", nil, f)
    bar:SetPoint("TOPLEFT", f, "TOPLEFT", F.NAV_WIDTH, F.SUBTAB_Y)
    bar:SetSize(F.PANEL_WIDTH, ns.BUTTON_H + 2)
    bar.line = ns.Theme.hline(f, F.SUBTAB_Y - ns.BUTTON_H - 4, F.NAV_WIDTH + 20, 20)
    f.subBar = bar
    -- GF-FIX-B (owner: 4:3): the window fits the screen (Theme.fit, when it
    -- opens); a new resolution or UI scale fits it, and the open windows, again.
    f.gfFitMain = true
    -- Guarded: an event name this client does not know must not stop the window from being built.
    pcall(f.RegisterEvent, f, "DISPLAY_SIZE_CHANGED")
    pcall(f.RegisterEvent, f, "UI_SCALE_CHANGED")
    f:SetScript("OnEvent", function(self, event)
        if event == "PLAYER_REGEN_ENABLED" then self:UnregisterEvent(event) end
        ns.Theme.refit()
        if ns.Theme.fitPending then self:RegisterEvent("PLAYER_REGEN_ENABLED") end
    end)
    f:Hide()
    window = f
    return f
end

-- GF-UI-B (GF-UI-A §2.1 item 3, §2.2 item 3): two-character names in the
-- module list; the window title keeps the full name, or what the module
-- puts there (def.windowTitle(), e.g. the roster's guild name).
F.SHORT_TITLE = { roster = N_("名冊"), recipes = N_("配方"), orders = N_("訂單"), adventure = N_("冒險"),
    sleepingbag = N_("睡袋"), character = N_("角色") }
function F.shortTitle(def)
    return def and L(F.SHORT_TITLE[def.id] or def.short or def.title) or ""
end
-- GF-UI-K (spec v2.0 §3): 「綠皮冒險工具箱｜<主入口名>」 on every page (the
-- sub-tab names the page); what a module adds (def.windowTitle(), the roster's
-- guild name) follows after one more ｜. GF-026-A A2: the theme's name.
function F.toolkitName() return ns.Themes and ns.Themes.name() or "爐邊的綠皮箱" end
-- GF-070-A: 「｜」 between the parts; " | " in English (no full-width signs there).
function F.windowTitle(def)
    if not def then return F.toolkitName() end
    local text = F.entryName(F.entryOf(def))
    if type(def.windowTitle) == "function" then
        local ok, t = pcall(def.windowTitle)
        if ok and type(t) == "string" and t ~= "" then text = text .. L("｜") .. t end
    end
    return F.toolkitName() .. L("｜") .. text
end
local function setTitle(def)
    if window and window.TitleText then window.TitleText:SetText(F.windowTitle(def)) end
end
F.refreshTitle = function() if currentId then setTitle(byId[currentId]) end end

-- GF-026-A: the one panel a page closed to a character in no guild shows.
local closedPanel
local function showClosed(text)
    if not closedPanel then
        local p = CreateFrame("Frame", nil, window)
        p:SetPoint("TOPLEFT", window, "TOPLEFT", F.NAV_WIDTH, -F.SUBTAB_H)
        p:SetSize(F.PANEL_WIDTH, F.PANEL_HEIGHT)
        local fs = p:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
        fs:SetPoint("TOP", p, "TOP", 0, -120)
        fs:SetWidth(F.PANEL_WIDTH - 120)
        if fs.SetJustifyH then fs:SetJustifyH("CENTER") end
        p.text = fs
        closedPanel = p
    end
    closedPanel.text:SetText(text)
    closedPanel:Show()
    return closedPanel
end
function F.closedPanel() return closedPanel end
function F.closedText(def)
    return def and def.noGuild and ns.noGuildClosed(def.noGuild) or nil
end

local function panelFor(def)
    if panels[def.id] then return panels[def.id] end
    local p = CreateFrame("Frame", nil, window)
    p:SetPoint("TOPLEFT", window, "TOPLEFT", F.NAV_WIDTH, -F.SUBTAB_H) -- GF-UI-E: under the sub-tab row
    p:SetSize(F.PANEL_WIDTH, F.PANEL_HEIGHT)
    p:Hide()
    panels[def.id] = p
    if type(def.create) == "function" then
        local ok, err = pcall(def.create, p)
        if not ok then ns.say("模組「" .. def.title .. "」載入失敗：" .. tostring(err)) end
    end
    return p
end

-- GF-UI-E: an entry button: the game's icon (20 px) and the 4-character name.
local function setNavIcon(b, key)
    -- GF-UI-M (owner): 職工檔案 shows the race head for the character's sex.
    if key == "profile" and b.icon.SetAtlas then
        local atlas = ns.Icons.navPortraitAtlas()
        if atlas and pcall(b.icon.SetAtlas, b.icon, atlas) then
            b.icon:SetTexCoord(0, 1, 0, 1)
            b.icon:Show()
            b.iconPath, b.iconAtlas = atlas, atlas
            F.navShown[key] = atlas
            return
        end
    end
    b.iconAtlas = nil
    local list = F.entryIcons(key)
    local shown = nil
    for _, path in ipairs(list) do
        if ns.Icons.set(b.icon, path) then shown = path; break end
    end
    if shown then
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.icon:Show()
    else
        b.icon:Hide()
    end
    b.iconPath = shown
    F.navShown[key] = shown
end

local function navButton(parent)
    -- GF-UI-B: 30 px, the toolkit's 16 px font (GF-UI-A §1.3). GF-UI-D: an
    -- outlined theme button; the open entry is the chosen one (gold).
    local b = ns.Theme.button(parent, nil, F.NAV_WIDTH - 24, ns.BUTTON_H)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(F.NAV_ICON, F.NAV_ICON)
    b.icon:SetPoint("LEFT", b, "LEFT", 8, 0)
    ns.leftText(b, 8 + F.NAV_ICON + 8)
    return b
end
-- GF-070-A: an entry name that does not fit takes a smaller font (English only).
function F.navTextRoom() return F.NAV_WIDTH - 24 - (8 + F.NAV_ICON + 8) - 6 end
local function fitNav(b)
    local fs = b.GetFontString and b:GetFontString()
    if fs and ns.Locale then ns.Locale.fit(fs, F.navTextRoom()) end
end

-- The bottom button: 事務設定. Its pages when a module registered entry =
-- "settings"; until then it opens the 同步與診斷 window (Diag.lua).
local function settingsButton()
    if window.settingsButton then return window.settingsButton end
    local b = navButton(window.nav)
    b:SetPoint("BOTTOMLEFT", window.nav, "BOTTOMLEFT", 5, 8)
    b.entryKey = F.SETTINGS_ENTRY
    b:SetText(L(F.NAMES.entry.settings))
    fitNav(b)
    setNavIcon(b, F.SETTINGS_ENTRY)
    b:SetScript("OnClick", function()
        local def = F.entryPage(F.SETTINGS_ENTRY)
        if def then F.select(def.id)
        elseif ns.Diag then ns.Diag.toggle() end
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L(F.NAMES.settingsTip))
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    window.settingsButton = b
    return b
end

---------------------------------------------------------------------------
-- GF-UI-L (owner, 2026-11-27: 「看得出當前版本、有沒有安裝 GF Sync」): the
-- version and what this computer shows of GF Sync, at the right end of the
-- sub-tab row, so every page has it. Secondary colour, no frame; a click
-- opens 同步與診斷. The signal is read when the window opens and when the
-- mouse is on it, never on a timer or OnUpdate; the text is set only when it
-- changed. The AddOn cannot see programs: the one sign of GF Sync it can see
-- is GreenFangToolkit_Inbox (WebOrders.gfSyncSignal), which GF Sync writes
-- only with web orders on (off by default), so 沒偵測到 never means 沒安裝.
--
-- GF-UI-L-2 (owner, 2026-11-27): GF Sync leaves no sign in the game folder
-- in normal use, so nearly everyone would see 沒偵測到. 0.16.10 shows the
-- version alone: with SHOW_SYNC_STATUS false the main window never reads the
-- signal (not on open, not on hover) and has no GF Sync text. 同步與診斷
-- still shows its 「GF Sync 偵測」 line. Set it true (when a reliable signal
-- exists, e.g. the site's guild summary file) to get GF-UI-L back.
---------------------------------------------------------------------------
F.SHOW_SYNC_STATUS = false
F.INFO_GAP = 16      -- at least this much between the last sub-tab and the text
F.INFO_RIGHT = 10    -- from the row's right end (where the line under it ends)
F.infoReads = 0      -- signal reads (tests: only on open / hover / 同步與診斷)
F.GFSYNC_WORD = { seen = "已偵測到", none = "沒偵測到", unknown = "無法判斷" }
F.GFSYNC_TIP = {
    inbox = { "依據：這次登入讀到 GF Sync 寫的「GreenFangToolkit_Inbox」（網站訂單）。",
        "括號裡是網站產生這份清單的時間，GF Sync 在那之後才寫進來。" },
    folder = { "依據：找到 GF Sync 建立的「GreenFangToolkit_Inbox」，但這次登入還沒讀到清單（還沒讀取、被停用，或 GF Sync 還沒拿到清單）。" },
    ["no-inbox"] = { "依據：找不到「GreenFangToolkit_Inbox」。",
        "沒偵測到不代表沒安裝：GF Sync 平常只讀存檔，不寫回遊戲資料夾；只有開啟網站訂單（Inbox）功能時才會建立這個 AddOn，而這個功能目前預設關閉。" },
    ["no-api"] = { "依據：這個遊戲版本查不到 AddOn 清單，看不出有沒有「GreenFangToolkit_Inbox」。" },
}
F.GFSYNC_SEEN_NOTE = "這只表示這台電腦裝過會寫網站訂單的 GF Sync，不代表它現在正在執行。"
F.GFSYNC_CHECK = "GF Sync 有沒有在上傳，請看工作列右下角的 GF Sync 圖示。"
F.GFSYNC_CLICK = N_("點一下打開「同步與診斷」")
-- GF-UI-S (owner 2026-11-28): the version takes the sync status colour (the
-- 「診斷」 buttons had it); the tooltip says what the colour means.
F.SYNC_COLOR_TIP = {
    on = N_("版本號是綠色：同步資料正常記錄中，下線後會上傳到公會網站。"),
    off = N_("版本號是灰色：同步資料還沒準備好（剛登入或沒有公會時會這樣）。"),
    -- GF-026-A3: a guild not on the sync list never uploads.
    nosite = N_("這個公會沒有連網站，不會上傳；公會內的分享照常。"),
}
function F.syncColorKey()
    if ns.guildState() == "guild" and not ns.isSyncGuild(ns.currentGuildName(), ns.realm()) then return "nosite" end
    local c = ns.Sync and ns.Sync.statusColor and ns.Sync.statusColor()
    if c and ns.Sync.COLOR_OFF and c == ns.Sync.COLOR_OFF then return "off" end
    return "on"
end
-- Puts the colour on the version's text (window open, sync change, mouse leaves).
function F.paintInfo()
    local b = window and window.info
    local fs = b and b.GetFontString and b:GetFontString()
    local c = ns.Sync and ns.Sync.statusColor and ns.Sync.statusColor()
    if not (fs and fs.SetTextColor and c) then return nil end
    fs:SetTextColor(c[1], c[2], c[3])
    return c
end

function F.versionText()
    local v = str(ns.VERSION)
    if v == "" then v = "dev" end
    return v:match("^%d") and ("v" .. v) or v
end

function F.gfSyncSignal()
    F.infoReads = F.infoReads + 1
    local ok, sig = pcall(function() return ns.WebOrders and ns.WebOrders.gfSyncSignal() end)
    if ok and type(sig) == "table" and F.GFSYNC_WORD[sig.state] then return sig end
    return { state = "unknown", why = "no-api" }
end

-- "11-27 14:05" (local time), or nil.
function F.shortTime(t)
    if not (date and ns.num(t)) then return nil end
    local ok, r = pcall(date, "%m-%d %H:%M", t)
    return ok and type(r) == "string" and r ~= "" and r or nil
end

-- 「GF Sync：已偵測到（清單 11-27 14:05）」; short: without the bracket.
function F.gfSyncText(sig, short)
    local text = "GF Sync：" .. (F.GFSYNC_WORD[sig and sig.state] or F.GFSYNC_WORD.unknown)
    if short or not sig or sig.state ~= "seen" then return text end
    local t = sig.why == "inbox" and F.shortTime(sig.at)
    if t then return text .. "（清單 " .. t .. "）" end
    if sig.why == "folder" then return text .. "（尚無清單）" end
    return text
end

-- The tooltip lines after the status line.
function F.gfSyncTip(sig)
    local out = {}
    for _, line in ipairs(F.GFSYNC_TIP[sig and sig.why] or F.GFSYNC_TIP["no-api"]) do out[#out + 1] = line end
    out[#out + 1] = (sig and sig.state == "seen") and F.GFSYNC_SEEN_NOTE or F.GFSYNC_CHECK
    return out
end

-- One line for 同步與診斷.
function F.gfSyncDiagText()
    local sig = F.gfSyncSignal()
    return F.gfSyncText(sig) .. "｜" .. table.concat(F.gfSyncTip(sig), "")
end

-- The text that fits between the last sub-tab and the row's right end: the
-- version, or nothing. With SHOW_SYNC_STATUS: the whole line, else without
-- the bracket, else the version alone.
local function placeInfo()
    local b = window and window.info
    if not b then return nil end
    local sync = F.SHOW_SYNC_STATUS
    if sync and not b.sig then return nil end
    local room = F.PANEL_WIDTH - F.INFO_RIGHT - (window.subTabsRight or 0) - F.INFO_GAP
    -- GF-UI-AB: with 流程 in the row, the text keeps to the room right of it.
    if window.flow and window.flow:IsShown() then room = math.min(room, F.flowInfoW()) end
    local v = F.versionText()
    local text = ""
    -- GF-026-A A2 (owner 2026-12-05): the 綠皮 / 爐石 themes put the family
    -- name 爐邊的綠皮箱 before the version; the version alone when it does not fit.
    local cv = ns.Themes and ns.Themes.cornerText(v) or v
    local tries = cv ~= v and { cv, v } or { v }
    if sync then tries = { v .. "｜" .. F.gfSyncText(b.sig), v .. "｜" .. F.gfSyncText(b.sig, true), v } end
    for _, t in ipairs(tries) do
        if ns.labelWidth(t) <= room then text = t; break end
    end
    if text ~= b.gfText then
        b.gfText = text
        b:SetText(text)
        b:SetWidth(math.max(1, ns.labelWidth(text)))
    end
    F.paintInfo()
    if text == "" then b:Hide() else b:Show() end
    return text
end
F.placeInfo = placeInfo

local function showInfoTip(self)
    F.refreshInfo()
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
    GameTooltip:AddLine(F.toolkitName() .. " " .. F.versionText())
    if F.SHOW_SYNC_STATUS then
        GameTooltip:AddLine(F.gfSyncText(self.sig))
        local c = ns.Theme.C.sub
        for _, line in ipairs(F.gfSyncTip(self.sig)) do GameTooltip:AddLine(line, c[1], c[2], c[3], true) end
    end
    local tc = ns.Theme.C.sub
    GameTooltip:AddLine(L(F.SYNC_COLOR_TIP[F.syncColorKey()]), tc[1], tc[2], tc[3], true)
    -- (no GF Sync words here: GF-UI-L-2 keeps them in 同步與診斷)
    if ns.Sync and ns.Sync.pending then GameTooltip:AddLine(ns.Ln("待上傳 %d 筆", ns.Sync.pending()), tc[1], tc[2], tc[3], true) end
    GameTooltip:AddLine(L(F.GFSYNC_CLICK))
    GameTooltip:Show()
end

local function infoButton()
    if window.info then return window.info end
    local b = CreateFrame("Button", nil, window.subBar)
    b:SetHeight(ns.BUTTON_H)
    b:SetPoint("TOPRIGHT", window.subBar, "TOPRIGHT", -F.INFO_RIGHT, 0)
    if b.SetNormalFontObject then pcall(b.SetNormalFontObject, b, ns.Theme.FONT.sub) end
    if b.SetHighlightFontObject then pcall(b.SetHighlightFontObject, b, ns.Theme.FONT.hover) end
    b:SetText(F.versionText())
    local fs = b.GetFontString and b:GetFontString()
    if fs and fs.ClearAllPoints then
        fs:ClearAllPoints()
        fs:SetPoint("RIGHT", b, "RIGHT", 0, 0)
        if fs.SetJustifyH then fs:SetJustifyH("RIGHT") end
        if fs.SetWordWrap then fs:SetWordWrap(false) end
    end
    b:SetScript("OnClick", function() if ns.Diag then ns.Diag.open() end end)
    b:SetScript("OnEnter", showInfoTip)
    b:SetScript("OnLeave", function() GameTooltip:Hide(); F.paintInfo() end)
    window.info = b
    return b
end

-- Redraw if it changed (window open, hover); reads the signal only with
-- SHOW_SYNC_STATUS.
function F.refreshInfo()
    if not window then return nil end
    local b = infoButton()
    b.sig = F.SHOW_SYNC_STATUS and F.gfSyncSignal() or nil
    return placeInfo()
end
function F.infoButton() return window and window.info or nil end

---------------------------------------------------------------------------
-- GF-UI-AB (owner 2026-12-02): 「流程」, one button in the sub-tab row, at the
-- same place on every page that has one (a def with flow = a FlowText key:
-- 製作委託, 綠皮調貨所, 臨時黑箱): right of the sub-tabs, left of the
-- version (FLOW_INFO_W kept for it). The page's own rows stay as they were;
-- 說明 (the title line) frames the parts, 流程 tells the steps. A press opens
-- the card under it (FlowText.toggle), a second press or ESC closes it;
-- another page or the window closing closes it too.
---------------------------------------------------------------------------

F.FLOW_ICON = "quest"
F.FLOW_INFO_W = 96 -- the version's room, right of 流程
-- GF-026-A A2: wider when the theme puts 爐邊的綠皮箱 before the version.
function F.flowInfoW()
    local cv = ns.Themes and ns.Themes.cornerText(F.versionText()) or ""
    return math.max(F.FLOW_INFO_W, math.ceil(ns.labelWidth(cv)) + 4)
end
F.FLOW_GAP = 12

local function flowButton()
    if window.flow then return window.flow end
    local FT = ns.FlowText
    local b = ns.OrdersUI.textButton(window.subBar, ns.GameIcons.markup(F.FLOW_ICON, 20) .. " " .. FT.BUTTON_TEXT,
        function(self) if self.flowKey then ns.FlowText.toggle(self.flowKey, self) end end)
    b.tip = FT.BUTTON_TIP
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
        GameTooltip:AddLine(ns.FlowText.BUTTON_TEXT, 1, 1, 1)
        GameTooltip:AddLine(self.tip, 0.85, 0.85, 0.85, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:Hide()
    window.flow = b
    window:HookScript("OnHide", function() if ns.FlowText then ns.FlowText.closeAll() end end)
    return b
end

-- Show 流程 for the open page (or hide it); a card of another page closes.
local function placeFlow()
    local def = currentId and byId[currentId]
    local key = def and def.flow
    local FT = ns.FlowText
    if not (key and FT and FT.TITLE[key] and ns.OrdersUI) then
        if window.flow then window.flow.flowKey = nil; window.flow:Hide() end
        if FT then FT.closeAll() end
        return nil
    end
    local b = flowButton()
    b:ClearAllPoints()
    b:SetPoint("TOPRIGHT", window.subBar, "TOPRIGHT", -(F.INFO_RIGHT + F.flowInfoW() + F.FLOW_GAP), 0)
    b.flowKey = key
    b:Show()
    FT.closeAll(key)
    return b
end
F.placeFlow = placeFlow
-- The 流程 button when it is shown (說明 frames it), else nil.
function F.flowButton()
    local b = window and window.flow
    return b and b:IsShown() and b or nil
end

-- The sub-tab row: one tab per page of the open entry; the open page is the
-- chosen one (gold) and cannot be pressed (it does not light up either).
local function rebuildSubTabs(key)
    for _, b in ipairs(subTabs) do b:Hide() end
    local pages = key and F.pagesOf(key) or {}
    -- GF-FIX-B (owner, after GF-UI-K): an entry with one page shows its one
    -- tab too, like the others (more pages will come under these entries).
    local x = 20
    for i, def in ipairs(pages) do
        local b = subTabs[i]
        if not b then
            b = ns.Theme.button(window.subBar, nil, 100, ns.BUTTON_H)
            subTabs[i] = b
        end
        local text = F.pageTitle(def)
        b:SetText(text)
        local w = math.max(96, ns.labelWidth(text) + 28)
        b:SetWidth(w)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", window.subBar, "TOPLEFT", x, 0)
        x = x + w + 8
        b.moduleId = def.id
        local id = def.id
        b:SetScript("OnClick", function() F.select(id) end)
        if b.SetEnabled then b:SetEnabled(def.id ~= currentId) end
        ns.Theme.setSelected(b, def.id == currentId)
        b:Show()
    end
    window.subTabsRight = x - 8 -- GF-UI-L: the version text keeps clear of the tabs
    placeFlow() -- GF-UI-AB (before the version: it keeps the room right of 流程)
    placeInfo()
    return pages
end

-- Rebuild the entry list: availability can change (joining a guild, level...).
local function rebuildNav()
    for _, b in ipairs(navButtons) do b:Hide() end
    local list = F.entries()
    local open = F.currentEntry()
    for i, e in ipairs(list) do
        local b = navButtons[i]
        if not b then
            b = navButton(window.nav)
            b:SetPoint("TOPLEFT", window.nav, "TOPLEFT", 5, -6 - (i - 1) * (ns.BUTTON_H + 6))
            navButtons[i] = b
        end
        local chosen = e.key == open
        local def = chosen and byId[currentId] or F.entryPage(e.key)
        b:SetText(e.name)
        fitNav(b)
        setNavIcon(b, e.key:find("^page:") and "page" or e.key)
        local id = def and def.id
        b:SetScript("OnClick", function() F.select(id) end)
        if b.SetEnabled then b:SetEnabled(not chosen) end
        ns.Theme.setSelected(b, chosen)
        b.entryKey = e.key
        b.moduleId = id -- the page this entry opens (the open one when chosen)
        b:Show()
    end
    local s = settingsButton()
    ns.Theme.setSelected(s, open == F.SETTINGS_ENTRY)
    rebuildSubTabs(open)
    return list
end

-- Show module id (or the remembered/first available one) inside the window.
function F.select(id)
    createWindow()
    if ns.Themes then pcall(ns.Themes.refresh) end -- GF-026-A A2: the guild may have arrived since
    local def = id and byId[id]
    if not (def and isAvailable(def)) then
        local remembered = byId[str(ns.settings().lastModule)]
        if remembered and isAvailable(remembered) then
            def = remembered
        else
            def = F.availableModules()[1]
        end
    end
    if currentId and panels[currentId] and (not def or currentId ~= def.id) then
        local old = byId[currentId]
        panels[currentId]:Hide()
        if old and type(old.hide) == "function" then pcall(old.hide, panels[currentId]) end
    end
    if closedPanel then closedPanel:Hide() end
    if not def then currentId = nil; rebuildNav(); setTitle(nil); return nil end
    currentId = def.id
    ns.settings().lastModule = def.id
    lastPage[F.entryOf(def)] = def.id -- GF-UI-E: the entry reopens this page
    local closed = F.closedText(def)
    if closed then
        if panels[def.id] then panels[def.id]:Hide() end
        showClosed(closed)
        setTitle(def)
        rebuildNav()
        return def
    end
    local p = panelFor(def)
    p:Show()
    setTitle(def)
    rebuildNav()
    if type(def.show) == "function" then
        local ok, err = pcall(def.show, p)
        if not ok then ns.say("模組「" .. def.title .. "」顯示失敗：" .. tostring(err)) end
    end
    return def
end

function F.open(id)
    local def = F.select(id)
    window:Show()
    F.refreshInfo() -- GF-UI-L: the version (+ the GF Sync signal if SHOW_SYNC_STATUS), once per opening
    return def
end

function F.toggle(id)
    if window and window:IsShown() and (id == nil or id == currentId) then
        window:Hide()
        return nil
    end
    return F.open(id)
end

function F.isShown() return window ~= nil and window:IsShown() end
function F.current() return currentId end
function F.isModuleShown(id) return F.isShown() and currentId == id end
function F.panel(id) return panels[id] end
function F.navButtons() return navButtons end
function F.subTabButtons() return subTabs end -- GF-UI-E: the sub-tab row (pooled; check IsShown)
function F.settingsButton() return window and window.settingsButton or nil end

---------------------------------------------------------------------------
-- Minimap button: the single entry point, sitting on the minimap rim.
-- Layout follows the common minimap-button convention (the same sizes and
-- anchors LibDBIcon uses, without depending on that library):
--   button 31x31; MiniMap-TrackingBorder 53x53 anchored TOPLEFT (the round
--   part of that texture covers the button's top-left 31x31 area); background
--   and icon anchored TOPLEFT so they sit centred in that round part.
---------------------------------------------------------------------------

F.MINIMAP_BUTTON_SIZE = 31
F.MINIMAP_RIM_OFFSET = 10      -- button centre this far outside the minimap edge
F.MINIMAP_BORDER = { texture = "Interface\\Minimap\\MiniMap-TrackingBorder", size = 53, x = 0, y = 0 }
F.MINIMAP_BACKGROUND = { texture = "Interface\\Minimap\\UI-Minimap-Background", size = 20, x = 7, y = -5 }
F.MINIMAP_ICON_LAYOUT = { size = 17, x = 7, y = -6 }
-- GF-UI-P (owner 2026-11-28: the bag does not look like a toolkit): the toolkit's
-- own icon (this button and the TOC's IconTexture) is a wrench (the game's
-- Arclight Spanner icon); the fallback is the engineering icon (already on 診斷,
-- so 16001 has it). Other candidates: INV_Misc_Wrench_02, Trade_BlackSmithing.
F.MINIMAP_ICON = "Interface\\Icons\\INV_Misc_Wrench_01"
F.MINIMAP_ICON_FALLBACK = "Interface\\Icons\\Trade_Engineering"

-- Radius from the minimap centre to the button centre: on the rim, not
-- floating outside it. Uses the real minimap size (16001 may differ from 140).
function F.minimapOrbitRadius()
    local diameter = 0
    if Minimap and Minimap.GetWidth and Minimap.GetHeight then
        diameter = math.max(ns.num((ns.call(Minimap.GetWidth, Minimap))) or 0,
            ns.num((ns.call(Minimap.GetHeight, Minimap))) or 0)
    end
    if diameter < 80 then diameter = 140 end
    return diameter / 2 + F.MINIMAP_RIM_OFFSET
end
local minimapOrbitRadius = F.minimapOrbitRadius

-- The chosen icon, or the fallback when the client does not have that file.
-- GetFileIDFromPath (Mainline) returns nil for a missing file; without it we
-- cannot tell, so the chosen icon is used and the fallback is applied only if
-- SetTexture reports failure.
function F.minimapIconPath()
    if type(GetFileIDFromPath) == "function" then
        local ok, id = pcall(GetFileIDFromPath, F.MINIMAP_ICON)
        if ok and id == nil then return F.MINIMAP_ICON_FALLBACK end
    end
    return F.MINIMAP_ICON
end

local function placeTexture(tex, spec, b)
    tex:SetSize(spec.size, spec.size)
    tex:SetPoint("TOPLEFT", b, "TOPLEFT", spec.x, spec.y)
end

local function minimapPosition()
    if not minimapButton or not Minimap then return end
    local angle = tonumber(ns.settings().minimapAngle) or ns.DEFAULT_MINIMAP_ANGLE
    minimapButton:ClearAllPoints()
    local radius = minimapOrbitRadius()
    minimapButton:SetPoint("CENTER", Minimap, "CENTER",
        math.cos(math.rad(angle)) * radius, math.sin(math.rad(angle)) * radius)
end

function F.resetMinimap()
    ns.settings().minimapAngle = ns.DEFAULT_MINIMAP_ANGLE
    minimapPosition()
end

local atan2 = math.atan2 or math.atan
local function moveMinimapButton()
    if not (Minimap and minimapButton and GetCursorPosition) then return end
    local mx, my = Minimap:GetCenter()
    local cursorX, cursorY = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    if not (mx and my and cursorX and cursorY and scale and scale > 0) then return end
    ns.settings().minimapAngle = math.deg(atan2(cursorY / scale - my, cursorX / scale - mx))
    minimapPosition()
end

function F.createMinimapButton()
    if minimapButton or not Minimap then return end
    local b = CreateFrame("Button", "GreenFangToolkit_MinimapButton", Minimap)
    b:SetSize(F.MINIMAP_BUTTON_SIZE, F.MINIMAP_BUTTON_SIZE)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    local background = b:CreateTexture(nil, "BACKGROUND")
    background:SetTexture(F.MINIMAP_BACKGROUND.texture)
    placeTexture(background, F.MINIMAP_BACKGROUND, b)
    local icon = b:CreateTexture(nil, "ARTWORK")
    local path = F.minimapIconPath()
    if icon:SetTexture(path) == false and path ~= F.MINIMAP_ICON_FALLBACK then
        path = F.MINIMAP_ICON_FALLBACK
        icon:SetTexture(path)
    end
    icon:SetTexCoord(0.05, 0.95, 0.05, 0.95) -- trim the square icon frame
    placeTexture(icon, F.MINIMAP_ICON_LAYOUT, b)
    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetTexture(F.MINIMAP_BORDER.texture)
    placeTexture(border, F.MINIMAP_BORDER, b)
    b.icon, b.border, b.background, b.iconPath = icon, border, background, path
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    b:SetScript("OnClick", function(self, mouseButton)
        if self.didDrag then self.didDrag = false; return end
        if mouseButton == "RightButton" then
            F.resetMinimap()
            ns.say("小地圖按鈕位置已重置。")
        else
            F.toggle()
        end
    end)
    b:SetScript("OnDragStart", function(self)
        self.didDrag = true
        self:SetScript("OnUpdate", moveMinimapButton)
    end)
    b:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        moveMinimapButton()
        ns.after(0.15, function() self.didDrag = false end)
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        -- GF-001-D19: the name only; how to move or reset it is common
        -- minimap-button behaviour, and sync status is in 「同步與診斷」.
        GameTooltip:AddLine(F.toolkitName())
        -- GF-002-B (R-8.2): adventure and order numbers on two lines.
        for _, fn in ipairs(F.tooltipLines or {}) do pcall(fn, GameTooltip) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    minimapButton = b
    F.minimapButton = b
    -- Keep an open tooltip current when sync or the outbox changes.
    ns.Sync.onChange(function()
        if GameTooltip and GameTooltip.GetOwner and GameTooltip:GetOwner() == b then
            GameTooltip:ClearLines()
            b:GetScript("OnEnter")(b)
        end
    end)
    minimapPosition()
    if Minimap.HookScript then
        Minimap:HookScript("OnSizeChanged", minimapPosition)
    end
end

---------------------------------------------------------------------------
-- GF-UI-C (owner: the toolkit covered the profession window). Choice (a):
-- while the game's profession window (TradeSkillFrame / CraftFrame) is open
-- the toolkit window and its popups step aside, and come back when it
-- closes. (b) docking beside it does not fit: the toolkit is ~1290 px wide
-- and the profession window ~350, more than a 1920 px screen at scale 1;
-- (c) a lower strata would still cover it whenever both are on the same
-- part of the screen, and the toolkit's popups would fall under the game's
-- windows too. Only frames that were shown are brought back; if the player
-- opens the toolkit again meanwhile, nothing is restored twice.
---------------------------------------------------------------------------

F.PROFESSION_EVENTS = { TRADE_SKILL_SHOW = "show", TRADE_SKILL_CLOSE = "close", CRAFT_SHOW = "show", CRAFT_CLOSE = "close" }
---------------------------------------------------------------------------
-- GF-UI-V (owner 0.16.25: 「點開自己的配方頁，會把工具箱介面隱藏…沒辦法把
-- 工具箱放到專業製作配方的後面繼續顯示嗎？地圖也是一樣」): replaces GF-UI-C's
-- choice (a). While the game's profession window or the world map is open,
-- the toolkit's windows stay where they are, one strata under the game's
-- windows (BEHIND_STRATA: LOW, the game's panels are MEDIUM / HIGH), and get
-- their own strata back when the last one closes. Only our own frames'
-- strata change (nothing protected is touched, nothing is hidden or shown):
-- no taint, also in combat. Menus close (they are above everything).
---------------------------------------------------------------------------
F.BEHIND_STRATA = "LOW"
local behind -- { frame = old strata } while a game window is open, or nil
local professionOpen = {}

local function strataOf(f)
    if f.GetFrameStrata then
        local okCall, v = pcall(f.GetFrameStrata, f)
        if okCall and type(v) == "string" then return v end
    end
    return "DIALOG"
end
-- The toolkit's frames that are shown now (the window, its popups, 同步與診斷).
function F.shownFrames()
    local list = {}
    if window and window:IsShown() then list[#list + 1] = window end
    for _, f in ipairs(ns.exclusivePopups and ns.exclusivePopups() or {}) do
        if f:IsShown() then list[#list + 1] = f end
    end
    local d = ns.Diag and ns.Diag.window and ns.Diag.window()
    if d and d:IsShown() then list[#list + 1] = d end
    for _, f in ipairs(F.behindExtra) do if f:IsShown() then list[#list + 1] = f end end
    return list
end
-- Other windows of ours that go behind too (調貨看板's 細項, GF-UI-V).
F.behindExtra = {}
function F.alsoBehind(f) if f then F.behindExtra[#F.behindExtra + 1] = f end end

-- kind: "trade" / "craft" (profession windows), "map" (the world map).
function F.gameWindowShown(kind)
    professionOpen[kind or "trade"] = true
    if behind then return behind end
    local list = F.shownFrames()
    if #list == 0 then return nil end
    if ns.closeMenus then ns.closeMenus() end
    behind = {}
    for _, f in ipairs(list) do
        behind[f] = strataOf(f)
        f:SetFrameStrata(F.BEHIND_STRATA)
    end
    return behind
end
function F.gameWindowClosed(kind)
    professionOpen[kind or "trade"] = nil
    if next(professionOpen) then return nil end -- another one is still open
    local list = behind
    behind = nil
    if not list then return nil end
    for f, strata in pairs(list) do f:SetFrameStrata(strata) end
    -- The page redraws (recipes read from the profession window, for one).
    if window and window:IsShown() and currentId then F.open(currentId) end
    return list
end
-- Old names (GF-UI-C).
function F.professionShown(kind) return F.gameWindowShown(kind) end
function F.professionClosed(kind) return F.gameWindowClosed(kind) end
function F.steppedBehind() return behind end
function F.steppedAside() return nil end -- GF-UI-V: nothing is hidden any more
function F.gameWindowOpen() return next(professionOpen) ~= nil end

-- The world map: behind it while it is open. ESC closes the map first (our
-- ESC catcher steps out while it is open); when the client hides every
-- window for the map (or hides UIParent for a full-screen map), that is not
-- the player's ESC, and nothing of ours closes (Core's catcher asks escIgnore).
function F.mapShown()
    F.gameWindowShown("map")
    local c = ns.escCatcher and ns.escCatcher()
    if c and c:IsShown() then c.quiet = true; c:Hide() end
    -- Closed by the client in the same moment the map opened: back.
    local last = ns.lastEscape
    if last and last.at ~= nil and last.at == ns.call(GetTime) and last.frame and not last.frame:IsShown() then
        last.frame:Show()
        if last.frame.SetFrameStrata and behind then behind[last.frame] = behind[last.frame] or strataOf(last.frame); last.frame:SetFrameStrata(F.BEHIND_STRATA) end
    end
    ns.lastEscape = nil
end
function F.mapHidden()
    F.gameWindowClosed("map")
    local c = ns.escCatcher and ns.escCatcher()
    if c and not c:IsShown() and ns.escAnyOpen and ns.escAnyOpen() then c:Show() end
end
function ns.escIgnore()
    if UIParent and UIParent.IsVisible and UIParent:IsVisible() == false then return true end
    local wm = rawget(_G, "WorldMapFrame")
    return type(wm) == "table" and wm.IsShown ~= nil and wm:IsShown() == true
end
function F.hookMap()
    local wm = rawget(_G, "WorldMapFrame")
    if F.mapHooked or type(wm) ~= "table" or type(wm.HookScript) ~= "function" then return false end
    F.mapHooked = true
    wm:HookScript("OnShow", function() F.mapShown() end)
    wm:HookScript("OnHide", function() F.mapHidden() end)
    return true
end

do
    local ev = CreateFrame("Frame")
    for name in pairs(F.PROFESSION_EVENTS) do pcall(ev.RegisterEvent, ev, name) end
    ev:SetScript("OnEvent", function(_, event)
        local kind = event:find("^CRAFT") and "craft" or "trade"
        if event == "ADDON_LOADED" or event == "PLAYER_LOGIN" then F.hookMap(); return end
        if F.PROFESSION_EVENTS[event] == "show" then F.gameWindowShown(kind) else F.gameWindowClosed(kind) end
    end)
    pcall(ev.RegisterEvent, ev, "ADDON_LOADED"); pcall(ev.RegisterEvent, ev, "PLAYER_LOGIN")
    F.hookMap()
    F.professionEventFrame = ev
end

---------------------------------------------------------------------------
-- Small filter widgets (GF-001-D19): plain frames and buttons only, so they
-- work without UIDropDownMenu or the newer menu system.
---------------------------------------------------------------------------

local openMenu

-- GF-UI-B (GF-UI-A §1.4 item 4, §1.6): a drop-down button has the game's
-- drop-down arrow on its right (a texture, never a text arrow) and its
-- text on the left.
F.DROP_ARROW = 24
function ns.dropArrow(b)
    if b.arrow then return b.arrow end
    b.arrow = b:CreateTexture(nil, "ARTWORK")
    b.arrow:SetSize(F.DROP_ARROW, F.DROP_ARROW)
    b.arrow:SetPoint("RIGHT", b, "RIGHT", -4, 0)
    ns.GameIcons.set(b.arrow, "dropdown")
    local fs = b.GetFontString and b:GetFontString()
    if fs and fs.ClearAllPoints then
        fs:ClearAllPoints()
        fs:SetPoint("LEFT", b, "LEFT", 10, 0)
        fs:SetPoint("RIGHT", b, "RIGHT", -(F.DROP_ARROW + 6), 0)
        if fs.SetJustifyH then fs:SetJustifyH("LEFT") end
        if fs.SetWordWrap then fs:SetWordWrap(false) end
    end
    return b.arrow
end

-- GF-UI-C (owner: 「選項沒對齊」): a list item's text starts at the same x on
-- every row (the game centres button text by default).
F.ITEM_TEXT_X = 8
function ns.leftText(b, x)
    local fs = b.GetFontString and b:GetFontString()
    if fs and fs.ClearAllPoints then
        fs:ClearAllPoints()
        fs:SetPoint("LEFT", b, "LEFT", x or F.ITEM_TEXT_X, 0)
        if fs.SetJustifyH then fs:SetJustifyH("LEFT") end
    end
    b.gfTextX = x or F.ITEM_TEXT_X
end

local function closeMenu()
    if openMenu then openMenu:Hide() end
    openMenu = nil
end
F.closeMenu = closeMenu

-- GF-UI-Y (owner 0.16.33, 職工名冊: 「篩選器…無法正常使用」): a drop-down's
-- list hangs on the screen (UIParent), not in its window. In the window it
-- took the window's strata whenever that changed (the client sets a frame's
-- strata on every frame under it): after the map or a profession window had
-- been open (GF-UI-V: the toolkit goes LOW and comes back DIALOG) the list
-- sat under the click-outside layer (TOOLTIP), which then took every click
-- on it and closed it. On the screen it stays TOOLTIP, level 100, above that
-- layer (level 1) whatever the window does; it is drawn at the window's size
-- (Theme.fit) and closes when its button hides (each caller's OnHide hook).
-- As the game's own lists (UIDropDownMenu's DropDownList, AceGUI's pullout).
F.MENU_LEVEL = 100
function F.ownerScale(owner)
    local s = ns.num((owner and owner.GetEffectiveScale and owner:GetEffectiveScale())) or 1
    local u = ns.num((UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale())) or 1
    if s <= 0 or u <= 0 then return 1 end
    return s / u
end
function ns.menuFrame(owner)
    local menu = CreateFrame("Frame", nil, UIParent)
    menu:SetFrameStrata("TOOLTIP")
    if menu.SetFrameLevel then menu:SetFrameLevel(F.MENU_LEVEL) end
    if menu.SetClampedToScreen then menu:SetClampedToScreen(true) end
    menu:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -2)
    ns.makeOpaque(menu, 0)
    menu:EnableMouse(true)
    menu:Hide()
    menu.gfOwner = owner
    menu:HookScript("OnShow", function(self) if self.SetScale then self:SetScale(F.ownerScale(owner)) end end)
    return menu
end

-- GF-070-A: a choice button's text in the toolkit's language; in English a
-- smaller font when it does not fit left of the arrow (Chinese: as before).
local function setChoiceText(b, w, text)
    b:SetText(L(text))
    local fs = b.GetFontString and b:GetFontString()
    if fs and ns.Locale.isEnglish() then ns.Locale.fit(fs, w - F.DROP_ARROW - 12) end
end
F.setChoiceText = setChoiceText

-- A button that shows the chosen option; a click opens a list below it.
-- options() returns { { value = v, text = "..." }, ... }; the first one is
-- "all" (value nil). onChoose(value) is called after a pick. options() is
-- only called when the list opens (it may walk the whole roster); the
-- button text comes from that list, or label(value) when given.
function ns.choiceButton(parent, w, x, y, options, onChoose, allText, label)
    local b = ns.Theme.button(parent, nil, w, ns.BUTTON_H) -- GF-UI-D: outlined, the arrow on the right
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    b.options, b.value = options, nil
    local menu = ns.menuFrame(b) -- GF-UI-Y: on the screen, above the click-outside blocker (GF-002-F)
    menu.items = {}
    b.menu = menu
    ns.escRegister(menu, ns.ESC_LEVEL.menu)
    function b.textFor(value)
        if value == nil and allText then return allText end
        for _, o in ipairs(b.lastOptions or {}) do
            if o.value == value then return o.text end
        end
        if label then
            local text = label(value)
            if text then return text end
        end
        local list = b.options()
        for _, o in ipairs(list) do
            if o.value == value then return o.text end
        end
        return list[1].text
    end
    ns.dropArrow(b)
    function b.choose(value)
        b.value = value
        setChoiceText(b, w, b.textFor(value))
        closeMenu()
        onChoose(value)
    end
    function b.refreshText() setChoiceText(b, w, b.textFor(b.value)) end
    b:SetScript("OnClick", function()
        if menu:IsShown() then closeMenu(); return end
        closeMenu()
        local list = b.options()
        b.lastOptions = list
        for i, o in ipairs(list) do
            local item = menu.items[i]
            if not item then
                item = CreateFrame("Button", nil, menu)
                item:SetSize(w + 20, 28)
                item:SetPoint("TOPLEFT", menu, "TOPLEFT", 4, -4 - (i - 1) * 28)
                pcall(item.SetNormalFontObject, item, ns.LABEL_FONT)
                ns.Theme.guardHover(item)
                ns.menuHover(item) -- GF-UI-V
                menu.items[i] = item
            end
            item:SetText(L(o.text))
            ns.leftText(item)
            local value = o.value
            item:SetScript("OnClick", function() b.choose(value) end)
            item:Show()
        end
        for i = #list + 1, #menu.items do menu.items[i]:Hide() end
        menu:SetSize(w + 28, #list * 28 + 8)
        menu:Show()
        openMenu = menu
    end)
    b:HookScript("OnHide", function() if openMenu == menu then closeMenu() end end)
    b.refreshText()
    return b
end

-- A check box with a label on its right; onChange(checked).
function ns.checkBox(parent, text, x, y, onChange)
    local c = ns.Theme.checkBox(parent, 28) -- GF-UI-D: the theme's box and the game's check mark
    c:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    c.label = ns.freeText(parent:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
    c.label:SetPoint("LEFT", c, "RIGHT", 0, 0)
    text = L(text) -- GF-070-A
    c.label:SetText(text)
    -- GF-UI-Y: its words take the click too (the box's hit area reaches over
    -- them, as the game's own option check boxes do).
    if c.SetHitRectInsets then c:SetHitRectInsets(0, -(ns.labelWidth(text) + 4), 0, 0) end
    c.checked = false
    function c.set(on)
        c.checked = on and true or false
        if c.SetChecked then c:SetChecked(c.checked) end
    end
    c:SetScript("OnClick", function()
        c.set(not c.checked)
        onChange(c.checked)
    end)
    return c
end

-- A small menu at the cursor (GF-001-D20: right-click on a recipe).
-- items = { { text = "...", fn = function() end }, ... }; header = true: a gold
-- line, disabled = true: a grey one (neither clickable). Opaque, above the
-- toolkit window; a pick or Esc closes it.
F.MENU_NAME = "GreenFangToolkit_Menu"
local popup

function ns.showMenu(owner, items)
    closeMenu()
    if type(items) ~= "table" or #items == 0 then return nil end
    if not popup then
        popup = CreateFrame("Frame", F.MENU_NAME, UIParent)
        -- GF-002-D: above every window (a toplevel window raised over level 100 hid half of it).
        popup:SetFrameStrata("TOOLTIP")
        if popup.SetFrameLevel then popup:SetFrameLevel(100) end
        if popup.SetClampedToScreen then popup:SetClampedToScreen(true) end
        ns.makeOpaque(popup, 0)
        popup:EnableMouse(true)
        popup.items = {}
        ns.escRegister(popup, ns.ESC_LEVEL.menu)
    end
    -- GF-002-E: the larger font; as wide as the longest item.
    local w = 200
    for _, item in ipairs(items) do w = math.max(w, ns.labelWidth(L(item.text)) + 24) end
    for i, item in ipairs(items) do
        local b = popup.items[i]
        if not b then
            b = CreateFrame("Button", nil, popup)
            b:SetPoint("TOPLEFT", popup, "TOPLEFT", 4, -4 - (i - 1) * 28)
            pcall(b.SetNormalFontObject, b, ns.LABEL_FONT)
            ns.Theme.guardHover(b) -- GF-UI-D2: the gold header line stays dark
            ns.menuHover(b) -- GF-UI-V
            popup.items[i] = b
        end
        b:SetSize(w - 8, 28)
        b:SetText(L(item.text))
        ns.leftText(b)
        -- GF-UI-C: a header line (e.g. the member's current rank): gold, not clickable.
        b.header = item.header == true
        -- GF-061-A: a greyed item (seen, not clickable; its words say why).
        b.off = item.disabled == true and not b.header
        if b.SetDisabledFontObject then pcall(b.SetDisabledFontObject, b, b.off and ns.DISABLED_FONT or ns.FIELD_FONT) end
        if b.SetEnabled then b:SetEnabled(not (b.header or b.off)) end
        local fn = item.fn
        if b.header or b.off then b:SetScript("OnClick", nil)
        else b:SetScript("OnClick", function() closeMenu(); fn() end) end
        b:Show()
    end
    for i = #items + 1, #popup.items do popup.items[i]:Hide() end
    popup:SetSize(w, #items * 28 + 8)
    popup:ClearAllPoints()
    local x, y = nil, nil
    if type(GetCursorPosition) == "function" then
        local cx, cy = GetCursorPosition()
        local scale = ns.num((UIParent:GetEffectiveScale())) or 1
        if ns.num(cx) and ns.num(cy) and scale > 0 then x, y = cx / scale, cy / scale end
    end
    if x and y then
        popup:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
    else
        popup:SetPoint("TOPLEFT", owner or UIParent, "BOTTOMLEFT", 0, 0)
    end
    popup.owner = owner
    popup:Show()
    openMenu = popup
    return popup
end

-- GF-UI-V (owner 0.16.25: 「下拉選單滑鼠移上去沒有變化」): every item of the
-- toolkit's menus (ns.showMenu, ns.choiceButton, the check-box lists) lights
-- under the mouse with art it shows itself on OnEnter (not the button's
-- highlight layer, which did not show there): a warm fill and the game's list
-- highlight (UI-Listbox-Highlight2, the bar the game's lists use). Gone on
-- OnLeave and when the menu closes; nothing runs every frame. A header line
-- (not clickable) stays dark (Theme.hoverable).
F.MENU_HOVER_ART = "Interface\\Buttons\\UI-Listbox-Highlight2"
F.MENU_HOVER_ALPHA = 0.22
function ns.menuHover(it)
    if not it or it.gfMenuHover then return it end
    local fill = it:CreateTexture(nil, "BACKGROUND", nil, 1)
    fill:SetAllPoints(it)
    ns.Theme.color(fill, ns.Theme.C.gold, F.MENU_HOVER_ALPHA)
    local bar = it:CreateTexture(nil, "BACKGROUND", nil, 2)
    bar:SetAllPoints(it)
    bar:SetTexture(F.MENU_HOVER_ART)
    if bar.SetBlendMode then bar:SetBlendMode("ADD") end
    fill:Hide(); bar:Hide()
    it.gfMenuHover = { fill, bar }
    local function light(self, on)
        on = (on and ns.Theme.hoverable(self)) and true or false
        for _, t in ipairs(self.gfMenuHover) do if on then t:Show() else t:Hide() end end
        self.gfMenuLit = on
    end
    it:HookScript("OnEnter", function(self) light(self, true) end)
    it:HookScript("OnLeave", function(self) light(self, false) end)
    it:HookScript("OnHide", function(self) light(self, false) end)
    return it
end

-- A button with a list of check boxes (GF-001-D22: the recipe page's 專業 and
-- 會做的人). options() returns { { value, text, icon? } }; 全選 (with its own
-- box, GF-UI-W) and 全不選 come first. b.selected is a set { [value] = true }, or nil = everything.
-- summary(selected, options) gives the button text; onChange() after a click.
F.CHECK_TEXTURE = "Interface\\Buttons\\UI-CheckBox-Check"

function ns.multiChoiceButton(parent, w, x, y, options, onChange, summary)
    local b = ns.Theme.button(parent, nil, w, ns.BUTTON_H) -- GF-UI-D: outlined, the arrow on the right
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    b.options, b.selected = options, nil
    local menu = ns.menuFrame(b) -- GF-UI-Y: on the screen, above the click-outside blocker (GF-002-F)
    menu.items = {}
    b.menu = menu
    ns.escRegister(menu, ns.ESC_LEVEL.menu)
    local ROW, WIDTH = 28, math.max(w + 40, 210)

    function b.isOn(value) return b.selected == nil or b.selected[value] == true end
    -- GF-FIX-B (review mid-8): while the list is open, one options() read
    -- (made when it opened) serves every tick; closed, it is read live.
    b.optionReads = 0 -- options() calls (tests)
    function b.currentOptions()
        if menu:IsShown() and b.lastOptions then return b.lastOptions end
        b.optionReads = b.optionReads + 1
        local list = b.options()
        if menu:IsShown() then b.lastOptions = list end
        return list
    end
    menu:HookScript("OnHide", function() b.lastOptions = nil end)
    function b.count()
        local n = 0
        for _, o in ipairs(b.currentOptions()) do if b.isOn(o.value) then n = n + 1 end end
        return n
    end
    ns.dropArrow(b)
    function b.refreshText() setChoiceText(b, w, summary(b)) end
    local function changed()
        -- Everything ticked is the same as "everything" (nil), so options
        -- added later (a new profession) are included.
        if b.selected and b.count() == #b.currentOptions() then b.selected = nil end
        b.refreshText()
        if menu:IsShown() then b.drawItems() end
        onChange()
    end
    function b.selectAll() b.selected = nil; changed() end
    function b.selectNone() b.selected = {}; changed() end
    -- GF-UI-W: 全選 has its own box, ticked when every option is on. Clicked:
    -- everything on; already everything = everything off.
    function b.allOn()
        local list = b.currentOptions()
        return #list > 0 and b.count() == #list
    end
    function b.toggleAll()
        if b.allOn() then b.selectNone() else b.selectAll() end
    end
    function b.toggle(value)
        if b.selected == nil then
            b.selected = {}
            for _, o in ipairs(b.currentOptions()) do b.selected[o.value] = true end
        end
        b.selected[value] = (not b.selected[value]) or nil
        changed()
    end
    function b.setOnly(value) b.selected = { [value] = true }; changed() end

    local function item(i)
        local it = menu.items[i]
        if it then return it end
        it = CreateFrame("Button", nil, menu)
        it:SetSize(WIDTH - 8, ROW)
        it:SetPoint("TOPLEFT", menu, "TOPLEFT", 4, -4 - (i - 1) * ROW)
        ns.Theme.guardHover(it)
        ns.menuHover(it) -- GF-UI-V
        it.check = it:CreateTexture(nil, "ARTWORK")
        it.check:SetSize(20, 20)
        it.check:SetPoint("LEFT", it, "LEFT", 2, 0)
        it.icon = it:CreateTexture(nil, "ARTWORK")
        it.icon:SetSize(22, 22)
        it.icon:SetPoint("LEFT", it, "LEFT", 26, 0)
        it.label = it:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
        it.label:SetJustifyH("LEFT")
        menu.items[i] = it
        return it
    end

    function b.drawItems()
        local list = b.currentOptions()
        local entries = { { text = L("全選"), on = b.allOn(), fn = b.toggleAll }, { text = L("全不選"), fn = b.selectNone } }
        -- GF-UI-C: every name starts at one x (after the box, and after the icon column when any option has one).
        local anyIcon = false
        for _, o in ipairs(list) do if o.icon then anyIcon = true end end
        local textX = anyIcon and 54 or 26
        b.textX = textX
        for _, o in ipairs(list) do
            local value = o.value
            entries[#entries + 1] = { text = o.text, icon = o.icon, on = b.isOn(value), fn = function() b.toggle(value) end }
        end
        for i, e in ipairs(entries) do
            local it = item(i)
            it.value = list[i - 2] and list[i - 2].value or nil
            it.label:SetText(L(e.text))
            it.label:ClearAllPoints()
            local hasIcon = e.icon and ns.Icons.set(it.icon, e.icon)
            if hasIcon then it.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93); it.icon:Show() else it.icon:Hide() end
            it.label:SetPoint("LEFT", it, "LEFT", textX, 0)
            -- GF-UI-B (GF-UI-A §1.6): ticked and empty boxes are both drawn.
            if e.on ~= nil then ns.GameIcons.set(it.check, e.on and "check_on" or "check_off") else it.check:Hide() end
            it.isOption = e.on ~= nil
            it.checked = e.on == true
            it:SetScript("OnClick", e.fn) -- the list stays open: tick several
            it:Show()
        end
        for i = #entries + 1, #menu.items do menu.items[i]:Hide() end
        menu:SetSize(WIDTH, #entries * ROW + 8)
    end

    b:SetScript("OnClick", function()
        if menu:IsShown() then closeMenu(); return end
        closeMenu()
        b.lastOptions = nil
        menu:Show() -- shown first: the one options() read below is kept while it is open
        b.drawItems()
        openMenu = menu
    end)
    b:HookScript("OnHide", function() if openMenu == menu then closeMenu() end end)
    b.refreshText()
    return b
end
