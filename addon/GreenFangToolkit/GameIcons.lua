-- GameIcons (GF-002-C, 0.12.1): the game's own art for roles, dungeons,
-- time and paging, each with a fallback (as Icons.lua): a file the client
-- does not have (SetTexture returns false) falls through to the next
-- candidate, and the last one is an icon every 1.x client ships. Nothing
-- is packaged with the AddOn and nothing comes from other addons.
--
-- 16001 (ForeverAPI) has no texture list, so none of the group finder
-- files below is verified; the client does ship Blizzard_GroupFinder
-- (LFGFrame/LFDFrame), so they are likely there. tests/addon/MANUAL.md §3x.

local _, ns = ...
local str = ns.str

local G = {}
ns.GameIcons = G

local ROLES_FILE = "Interface\\LFGFrame\\UI-LFG-ICON-ROLES"
-- Pixel boxes in the 64x64 role sheet (the same as the game's GetTexCoordsForRole).
local ROLE_BOX = { t = { 0, 19, 22, 41 }, h = { 20, 39, 1, 20 }, d = { 20, 39, 22, 41 } }
-- GF-002-J: the group finder's round role portraits (same layout as the sheet above)
-- and the LFG role strip (four icons side by side: leader, dps, tank, healer).
local PORTRAIT_FILE = "Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES"
local LFGROLE_FILE = "Interface\\LFGFrame\\LFGRole"
local LFGROLE_BOX = { t = { 32, 48, 0, 64 }, h = { 48, 64, 0, 64 }, d = { 16, 32, 0, 64 } }
-- Square spell / item icons: cut the dark border (GF-UI-A §1.4 item 5; owner 0.14.0:
-- no black square on the buttons): 0.08 - 0.92, in 64ths 5 - 59.
G.ICON_CROP = { 0.08, 0.92, 0.08, 0.92 }

-- Each entry: a list of candidates { file, box = { l, r, t, b } in 64ths } tried in order.
G.ART = {
    -- GF-002-F: whole spell icons first (the role sheet came out dark and cut in
    -- half on 16001: its layout differs), the role sheet as a fallback.
    -- GF-002-J (owner 0.14.0: 「職責用遊戲同款圓形圖示、不要文字」): the round role
    -- icons of the group finder first (their place in the sheet from the client's own
    -- GetTexCoordsForRoleSmallCircle when it has it), the LFG role strip next, then
    -- the whole spell icons (GF-002-F) and the old sheet.
    role_t = { { PORTRAIT_FILE, box = ROLE_BOX.t, role = "TANK" }, { LFGROLE_FILE, box = LFGROLE_BOX.t },
        { "Interface\\Icons\\Ability_Warrior_DefensiveStance" }, { "Interface\\Icons\\Ability_Defend" },
        { ROLES_FILE, box = ROLE_BOX.t } },
    role_h = { { PORTRAIT_FILE, box = ROLE_BOX.h, role = "HEALER" }, { LFGROLE_FILE, box = LFGROLE_BOX.h },
        { "Interface\\Icons\\Spell_Holy_FlashHeal" }, { "Interface\\Icons\\Spell_Holy_Heal" },
        { ROLES_FILE, box = ROLE_BOX.h } },
    role_d = { { PORTRAIT_FILE, box = ROLE_BOX.d, role = "DAMAGER" }, { LFGROLE_FILE, box = LFGROLE_BOX.d },
        { "Interface\\Icons\\Ability_DualWield" }, { "Interface\\Icons\\INV_Sword_04" },
        { ROLES_FILE, box = ROLE_BOX.d } },
    -- GF-002-G (owner: 「組隊與人數的圖標，採用社交那種人頭或多人頭」): the
    -- social window's portraits: one head for a person / the number of people,
    -- several heads for forming a group.
    person = { { "Interface\\FriendsFrame\\UI-Toast-FriendOnlineIcon" }, { "Interface\\Icons\\INV_Misc_GroupLooking" },
        { "Interface\\Icons\\INV_Misc_Head_Human_01" } },
    group = { { "Interface\\Icons\\INV_Misc_GroupNeedMore" }, { "Interface\\FriendsFrame\\UI-Toast-ChatInviteIcon" },
        { "Interface\\Icons\\Ability_Warrior_BattleShout" } },
    quest = { { "Interface\\Icons\\INV_Misc_Note_01" } },
    now = { { "Interface\\Icons\\Spell_Nature_TimeStop" } },
    today = { { "Interface\\Icons\\INV_Misc_PocketWatch_01" }, { "Interface\\Icons\\Spell_Nature_TimeStop" } },
    -- GF-002-F: the calendar button art came out as a stretched pill; a book (an agenda).
    future = { { "Interface\\Icons\\INV_Misc_Book_09" }, { "Interface\\Icons\\INV_Misc_Note_01" } },
    key = { { "Interface\\Icons\\INV_Misc_Key_03" } },
    prev = { { "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up" } },
    next = { { "Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up" } },
    yes = { { "Interface\\RaidFrame\\ReadyCheck-Ready" } },
    no = { { "Interface\\RaidFrame\\ReadyCheck-NotReady" } },
    wait = { { "Interface\\RaidFrame\\ReadyCheck-Waiting" } }, -- GF-002-I: ⏳ in the checklists
    paste = { { "Interface\\Icons\\INV_Scroll_03" } },
    received = { { "Interface\\Icons\\INV_Letter_15" } },
    placed = { { "Interface\\Icons\\INV_Misc_Note_02" } },
    -- GF-002-E (owner: 「有些圖示與主題不合」): each picked for its meaning;
    -- the table with the reasons is tests/addon/MANUAL.md §3z.
    -- 職工單 = "I want to join". GF-UI-G: ＋職工單 and 我的職工單 share the game's
    -- recruiting sign. GF-UI-J (owner, 0.16.2: the gossip mark reads as a speech bubble):
    -- a posted notice scroll (a square game icon, always in the client), then a note.
    worker = { { "Interface\\Icons\\INV_Scroll_05" }, { "Interface\\Icons\\INV_Misc_Note_06" },
        { "Interface\\Icons\\Spell_Holy_SealOfSalvation" } },
    -- GF-UI-G: 現在 and a set time share one small brass clock.
    clock = { { "Interface\\Icons\\INV_Misc_PocketWatch_01" }, { "Interface\\Icons\\Spell_Nature_TimeStop" } },
    -- 冒險單 = going on an adventure: a map.
    adventure = { { "Interface\\Icons\\INV_Misc_Map_01" }, { "Interface\\Icons\\INV_Sword_04" } },
    -- 調整 (the number of people): the group finder's "need more" group.
    adjust = { { "Interface\\Icons\\INV_Misc_GroupLooking" }, { "Interface\\Buttons\\UI-PlusButton-Up" } },
    -- The game's group finder (尋求組隊).
    lfg = { { "Interface\\LFGFrame\\BattlenetWorking0" }, { "Interface\\Icons\\INV_Misc_Spyglass_02" },
        { "Interface\\Icons\\INV_Misc_GroupLooking" } },
    -- 直接錄取 = in at once: the green check; 團長同意 = the leader decides: the leader's crown.
    direct = { { "Interface\\RaidFrame\\ReadyCheck-Ready" } },
    consent = { { "Interface\\GroupFrame\\UI-Group-LeaderIcon" }, { "Interface\\RaidFrame\\ReadyCheck-Waiting" } },
    -- Tags: 解任務 the quest "!", 連刷 the round arrows (again and again), 慢慢打 a turtle,
    -- 速刷 a running boot (Sprint), 語音 a shout.
    tag_quest = { { "Interface\\GossipFrame\\AvailableQuestIcon" }, { "Interface\\Icons\\INV_Misc_Note_01" } },
    tag_farm = { { "Interface\\Buttons\\UI-RefreshButton" }, { "Interface\\Icons\\Spell_Nature_Reincarnation" } },
    tag_slow = { { "Interface\\Icons\\Ability_Hunter_Pet_Turtle" }, { "Interface\\Icons\\Spell_Nature_Sleep" } },
    tag_fast = { { "Interface\\Icons\\Ability_Rogue_Sprint" }, { "Interface\\Icons\\INV_Gauntlets_04" } },
    tag_voice = { { "Interface\\Icons\\Ability_Warrior_BattleShout" }, { "Interface\\Icons\\INV_Misc_Horn_01" } },
    -- GF-002-H: 定案 = the date is sealed: a rolled scroll; 行事曆 = an agenda book.
    final = { { "Interface\\Icons\\INV_Scroll_04" }, { "Interface\\Icons\\INV_Scroll_03" }, { "Interface\\RaidFrame\\ReadyCheck-Ready" } },
    -- GF-UI-G: 行事曆 is the game's calendar page (the minimap calendar button, its
    -- first frame), never a book (冒險指南 is the book) nor people (職工名冊).
    calendar = { { "Interface\\Calendar\\UI-Calendar-Button", box = { 0, 25, 0, 50 } }, { "Interface\\Icons\\INV_Misc_Note_04" },
        { "Interface\\Icons\\INV_Misc_PocketWatch_02" } },
    -- GF-UI-N (owner 0.16.12: 「冒險單的修改圖標之前說過要修改」, not the quill):
    -- 編輯 / 修改 everywhere is the friends list's pencil-and-note (the game's own
    -- "edit the note" mark), then the guild roster's note button, then a plain note.
    edit = { { "Interface\\FriendsFrame\\UI-FriendsFrame-Note" }, { "Interface\\Buttons\\UI-GuildButton-PublicNote-Up" },
        { "Interface\\Icons\\INV_Misc_Note_01" } },
    -- 我的服務 (crafter settings): the smith's hammer.
    services = { { "Interface\\Icons\\Trade_BlackSmithing" }, { "Interface\\Icons\\INV_Hammer_20" } },
    -- ＋下單 (place an order): a letter (an order sent to a crafter).
    order = { { "Interface\\Icons\\INV_Letter_15" }, { "Interface\\Icons\\INV_Misc_Note_02" } },
    -- GF-002-I (spec §17, design review GF-UI-A §1.4 / §1.7; MANUAL §3ae): the state
    -- badges, 退回, 規則, the arrow of the rules card, 邀請, a raid's fallback.
    state_open = { { "Interface\\FriendsFrame\\UI-Toast-FriendOnlineIcon" }, { "Interface\\Icons\\INV_Misc_GroupLooking" },
        { "Interface\\Icons\\INV_Misc_Head_Human_01" } },
    state_final = { { "Interface\\Icons\\INV_Scroll_04" }, { "Interface\\Icons\\INV_Scroll_03" }, { "Interface\\RaidFrame\\ReadyCheck-Ready" } },
    state_formed = { { "Interface\\Icons\\INV_Misc_GroupNeedMore" }, { "Interface\\FriendsFrame\\UI-Toast-ChatInviteIcon" },
        { "Interface\\Icons\\Ability_Warrior_BattleShout" } },
    state_done = { { "Interface\\RaidFrame\\ReadyCheck-Ready" } },
    -- 過期 = the time ran out: Borrowed Time (an hourglass), a watch, then the waiting mark.
    state_ended = { { "Interface\\Icons\\Spell_Holy_BorrowedTime" }, { "Interface\\Icons\\INV_Misc_PocketWatch_02" },
        { "Interface\\RaidFrame\\ReadyCheck-Waiting" } },
    -- 未成行 = formed but never went: lying down (Feign Death).
    state_unfinished = { { "Interface\\Icons\\Ability_Rogue_FeignDeath" }, { "Interface\\RaidFrame\\ReadyCheck-NotReady" } },
    state_cancel = { { "Interface\\RaidFrame\\ReadyCheck-NotReady" } },
    -- A worker ticket that is up (上架): the same raised hand as 職工單.
    state_worker = { { "Interface\\Icons\\Spell_Holy_SealOfSalvation" }, { "Interface\\Icons\\INV_Scroll_05" },
        { "Interface\\Icons\\INV_Misc_Note_01" } },
    -- 退回 = a step back (Feint), then the page-back arrow.
    back = { { "Interface\\Icons\\Ability_Rogue_Feint" }, { "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up" } },
    -- GF-UI-G: 規則 = a small round "i" (the game's information mark), then the question mark.
    rules = { { "Interface\\FriendsFrame\\InformationIcon" }, { "Interface\\Icons\\INV_Misc_QuestionMark" } },
    -- 重開 (the same as the row button, AdventureUI.ICON.reopen) for the rules card.
    reopen = { { "Interface\\Buttons\\UI-RefreshButton" }, { "Interface\\Icons\\Spell_Nature_Reincarnation" } },
    arrow = { { "Interface\\ChatFrame\\ChatFrameExpandArrow" }, { "Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up" } },
    -- 邀請 (design review §1.4: the letter stays for orders): a group prayer.
    invite = { { "Interface\\Icons\\Spell_Holy_PrayerOfSpirit" }, { "Interface\\Icons\\INV_Letter_15" } },
    raid = { { "Interface\\Icons\\INV_Misc_Head_Dragon_01" }, { "Interface\\Icons\\INV_Misc_Key_03" } },
    -- GF-002-I (R-17.19): 自動 (group / elite quests): an elite's black dragon head.
    elite = { { "Interface\\Icons\\INV_Misc_Head_Dragon_Black" }, { "Interface\\Icons\\Ability_Warrior_Rampage" },
        { "Interface\\Icons\\INV_Misc_QuestionMark" } },
}

-- Group finder dungeon art (LFGIcon-<name>), the key when the client has none.
-- GF-002-I (R-17.14): the names come from AdventureData's icon field; it calls
-- registerDungeons when it loads (and again after Data.add).
local LFG = "Interface\\LFGFrame\\LFGIcon-"
local KEY_FILE = "Interface\\Icons\\INV_Misc_Key_03"
G.DUNGEON_FILE = {}
-- GF-002-K3: the WoW Forever dungeons have no LFGIcon art; their own loading
-- screen (2992 x 1684, grey bands above and below) cropped to the middle square
-- stands in. A big file (about 5 MB each, no mipmaps), so it is drawn only where
-- G.dungeonKey(id, true) asks for it (the destination picker, the ticket list and
-- the ticket's destination) and let go when its frame hides (see G.set).
G.SCREEN_CROP = { 0.3143, 0.6857, 0.17, 0.83 }
G.SCREEN_PX = { 2992, 1684 }
G.BIG = {}
local registered = {}
function G.registerDungeons(list)
    -- A line taken out (Data.remove) loses its art too.
    for k in pairs(registered) do G.ART[k] = nil end
    registered, G.BIG, G.DUNGEON_FILE = {}, {}, {}
    for _, d in ipairs(list or {}) do
        if d.art or d.artPath then
            -- The file ID first (what the client's own tables point to), then the
            -- file name, then the key.
            local art = {}
            for _, file in ipairs({ d.art, d.artPath }) do
                art[#art + 1] = { file, tc = G.SCREEN_CROP, px = G.SCREEN_PX, big = true }
            end
            art[#art + 1] = { KEY_FILE }
            G.ART["dungeon_" .. d.id] = art
            G.BIG[d.id] = true
            registered["dungeon_" .. d.id] = true
        elseif d.icon then
            registered["dungeon_" .. d.id] = true
            G.DUNGEON_FILE[d.id] = d.icon
            local art = { { LFG .. d.icon } }
            if d.category == "raid" then art[#art + 1] = { G.ART.raid[1][1] } end
            art[#art + 1] = { KEY_FILE }
            G.ART["dungeon_" .. d.id] = art
        end
    end
end

local function isSquareIcon(file) return type(file) == "string" and file:find("^Interface\\Icons\\") ~= nil end
G.isSquareIcon = isSquareIcon
-- A candidate's texture coordinates (0 - 1): the client's own role layout when it has
-- one, else its box, else the cropped square for spell / item icons, else the whole file.
local function coords(c)
    if c.role and type(GetTexCoordsForRoleSmallCircle) == "function" then
        local ok, l, r, t, b = pcall(GetTexCoordsForRoleSmallCircle, c.role)
        if ok and type(l) == "number" and type(b) == "number" then return l, r, t, b end
    end
    if c.tc then return c.tc[1], c.tc[2], c.tc[3], c.tc[4] end
    local box = c.box
    if box then return box[1] / 64, box[2] / 64, box[3] / 64, box[4] / 64 end
    if isSquareIcon(c[1]) then return G.ICON_CROP[1], G.ICON_CROP[2], G.ICON_CROP[3], G.ICON_CROP[4] end
    return 0, 1, 0, 1
end
G.coords = coords

-- Does the client have this file? One hidden probe texture, results cached.
local probe, known = nil, {}
function G.has(file)
    if known[file] ~= nil then return known[file] end
    if not probe then
        local f = CreateFrame("Frame")
        probe = f:CreateTexture(nil, "ARTWORK")
    end
    known[file] = ns.Icons.set(probe, file)
    -- GF-002-K3: the probe texture does not keep the file (a loading screen is big).
    pcall(probe.SetTexture, probe, nil)
    return known[file]
end
function G.reset() known = {} end

-- GF-002-K3: a big file is let go when the frame it is on hides and put back
-- when that frame shows again (a texture without a file frees it in the client).
local function release(tex)
    if tex.gfBigKey and not tex.gfReleased then
        pcall(tex.SetTexture, tex, nil)
        tex.gfReleased = true
    end
end
G.release = release
local function watchBig(tex)
    if tex.gfBigWatched then return end
    local parent = type(tex.GetParent) == "function" and tex:GetParent() or nil
    if not (parent and type(parent.HookScript) == "function") then return end
    tex.gfBigWatched = true
    parent:HookScript("OnHide", function() release(tex) end)
    parent:HookScript("OnShow", function()
        if tex.gfReleased and tex.gfBigKey then
            tex.gfReleased = nil
            G.set(tex, tex.gfBigKey)
        end
    end)
end

-- The first candidate the client has: candidate, index. nil for an unknown key.
function G.pick(key)
    local list = G.ART[key]
    if not list then return nil end
    for i, c in ipairs(list) do
        if G.has(c[1]) then return c, i end
    end
    return list[#list], #list
end

-- Put art on a texture: true when one of the candidates worked.
-- GF-FIX-B (review low-7): a file the client is known not to have (G.has
-- cache) is not tried again on every row; each try's result is remembered.
function G.set(tex, key)
    if not tex then return false end
    local list = G.ART[key]
    tex.gfBigKey, tex.gfReleased = nil, nil
    if not list then tex:Hide(); return false end
    for _, c in ipairs(list) do
        local file = c[1]
        local works = known[file] ~= false and ns.Icons.set(tex, file)
        if known[file] == nil then known[file] = works and true or false end
        if works then
            if c.big then tex.gfBigKey = key; watchBig(tex) end
            if tex.SetTexCoord then tex:SetTexCoord(coords(c)) end
            tex:Show()
            return true
        end
    end
    tex:Hide()
    return false
end

-- Inline markup for a FontString ("|T...|t"), using the first file the client has.
function G.markup(key, size)
    size = size or 14
    local c = G.pick(key)
    if not c then return "" end
    -- GF-002-J: the same coordinates as on a texture (the crop of square icons too).
    local l, r, t, b = coords(c)
    if l == 0 and r == 1 and t == 0 and b == 1 then return "|T" .. c[1] .. ":" .. size .. "|t" end
    -- GF-002-K3: a file that is not 64 x 64 gives its own size (c.px).
    local w, h = c.px and c.px[1] or 64, c.px and c.px[2] or 64
    local function px(v, n) return math.floor(v * n + 0.5) end
    return string.format("|T%s:%d:%d:0:0:%d:%d:%d:%d:%d:%d|t", tostring(c[1]), size, size, w, h,
        px(l, w), px(r, w), px(t, h), px(b, h))
end

-- GF-002-K3: big = true where a loading screen may stand in (the destination
-- picker, the ticket list, the ticket's destination); elsewhere those dungeons
-- keep the key.
function G.dungeonKey(id, big)
    id = str(id)
    if not G.ART["dungeon_" .. id] then return "key" end
    if G.BIG[id] and not big then return "key" end
    return "dungeon_" .. id
end

-- Level colour for a dungeon (R-4.1, GF-002-C item 8): fits = white, too low
-- for me = grey (I out-level it), too high = red. r, g, b.
function G.levelColor(id, level)
    local d = ns.AdventureData.byId[id]
    if not d or type(level) ~= "number" then return 1, 1, 1 end
    if level > d.max + ns.AdventureData.LEVEL_SLACK then return 0.55, 0.55, 0.55 end
    if level < d.min - ns.AdventureData.LEVEL_SLACK then return 1, 0.3, 0.3 end
    return 1, 1, 1
end

-- GF-UI-B (GF-UI-A §1.4, §1.5, §2.2, §2.11; 0.13.1): art for the roster, the
-- lists, the drop-downs, 同步與診斷 and the order test mode. Each with a
-- fallback; the last one is a file every 1.x client ships. None of the first
-- choices is verified on 16001: tests/addon/MANUAL.md「GF-UI-B 圖示與版面」.
local UIB = {
    -- The chosen list row: the quest log's title glow (gold, ADD).
    row_select = { { "Interface\\QuestFrame\\UI-QuestLogTitleHighlight" }, { "Interface\\QuestFrame\\UI-QuestTitleHighlight" } },
    -- Sort arrows on the column headers, the drop-down arrow on choice buttons.
    sort_up = { { "Interface\\Buttons\\Arrow-Up-Up" }, { "Interface\\Buttons\\UI-ScrollBar-ScrollUpButton-Up" } },
    sort_down = { { "Interface\\Buttons\\Arrow-Down-Up" }, { "Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Up" } },
    dropdown = { { "Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up" }, { "Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Up" } },
    -- Multi-select lists: a ticked and an empty box, both always drawn.
    check_on = { { "Interface\\Common\\UI-DropDownRadioChecks", box = { 0, 32, 0, 32 } }, { "Interface\\Buttons\\UI-CheckBox-Check" } },
    check_off = { { "Interface\\Common\\UI-DropDownRadioChecks", box = { 32, 64, 0, 32 } }, { "Interface\\Buttons\\UI-CheckBox-Up" } },
    -- Online / offline (the friends list).
    online = { { "Interface\\FriendsFrame\\StatusIcon-Online" }, { "Interface\\RaidFrame\\ReadyCheck-Ready" } },
    offline = { { "Interface\\FriendsFrame\\StatusIcon-Offline" }, { "Interface\\RaidFrame\\ReadyCheck-NotReady" } },
    -- Roster states in the middle of the list.
    loading = { { "Interface\\RaidFrame\\ReadyCheck-Waiting" }, { "Interface\\Icons\\INV_Misc_PocketWatch_01" } },
    noguild = { { "Interface\\RaidFrame\\ReadyCheck-NotReady" }, { "Interface\\Icons\\INV_Misc_QuestionMark" } },
    tabard = { { "Interface\\Icons\\INV_Shirt_GuildTabard_01" }, { "Interface\\Icons\\INV_Misc_QuestionMark" } },
    refresh = { { "Interface\\Buttons\\UI-RefreshButton" }, { "Interface\\Icons\\Spell_Nature_Reincarnation" } },
    -- 診斷 (a gear), 匯出 (a scroll), 小地圖 (the tracking dot), 測試 (a gizmo).
    diag = { { "Interface\\Icons\\Trade_Engineering" }, { "Interface\\Icons\\INV_Misc_Gear_01" }, { "Interface\\Icons\\INV_Misc_QuestionMark" } },
    export = { { "Interface\\Icons\\INV_Scroll_03" }, { "Interface\\Icons\\INV_Misc_Note_01" } },
    minimap = { { "Interface\\Minimap\\Tracking\\None" }, { "Interface\\Icons\\INV_Misc_Map_01" } },
    test = { { "Interface\\Icons\\INV_Misc_EngGizmos_01" }, { "Interface\\Icons\\INV_Misc_Gear_02" }, { "Interface\\Icons\\INV_Misc_QuestionMark" } },
    invite = { { "Interface\\Icons\\Spell_Holy_PrayerOfSpirit" }, { "Interface\\Icons\\INV_Misc_GroupNeedMore" } },
    guildinfo = { { "Interface\\Icons\\INV_Misc_Note_06" }, { "Interface\\Icons\\INV_Misc_Note_01" } },
}
for k, v in pairs(UIB) do if not G.ART[k] then G.ART[k] = v end end
