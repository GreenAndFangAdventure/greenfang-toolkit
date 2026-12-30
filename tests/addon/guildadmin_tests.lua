-- GF-001-Q (0.12.5): guild management on the 「公會名冊」 page (owner: 「我希望
-- 公會清單上也能進行公會的設定操作（同原公會介面）」). Only with the game's
-- permission, only functions the client has, the game's confirm box before
-- removing or demoting, and the officer note never leaves the game's UI.
-- Made-up data only.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR
    local C, D, B = "測試丙-測試伺服器", "測試丁-測試伺服器", "測試乙-測試伺服器"
    local ALL = { invite = true, promote = true, demote = true, remove = true, publicNote = true, officerNote = true,
        viewOfficer = true, motd = true, info = true }

    local function login(opts)
        wow.reset(opts)
        local ns = wow.login(ADDON_DIR)
        ns.Framework.open("roster")
        return ns
    end
    local function rowFor(ns, name)
        for _, row in ipairs(ns.UI.rows()) do if row:IsShown() and row.memberName == name then return row end end
    end
    local function memberOf(ns, name) local r = rowFor(ns, name); return r and r.member end
    local function barKeys(ns)
        local out = {}
        for _, b in ipairs(ns.UI.actionBar.buttons) do if b:IsShown() then out[#out + 1] = b.action end end
        return table.concat(out, ",")
    end
    -- GF-UI-C (owner): the bar keeps 密語 / 組隊 / 查看; every action is in the right-click menu.
    local function menuKeys(ns, name)
        local out = {}
        for _, it in ipairs(ns.UI.memberMenuItems(memberOf(ns, name))) do
            if not it.header and it.key ~= "recipes" then out[#out + 1] = it.key end
        end
        return table.concat(out, ",")
    end
    local function pressItem(ns, name, key)
        for _, it in ipairs(ns.UI.memberMenuItems(memberOf(ns, name))) do
            if it.key == key then it.fn(); return true end
        end
    end
    local function selectRow(ns, name)
        local row = rowFor(ns, name)
        ok(row, "row " .. name)
        row._scripts.OnMouseUp(row, "LeftButton")
        return row
    end
    local function plain(t) return (tostring(t or ""):gsub("|T.-|t", ""):gsub("^%s+", "")) end
    local function calls() return table.concat(wow.state.guildCalls, ",") end

    test("GF-001-Q without guild rights: only whisper, group and look up; no admin buttons", function()
        local ns = login()
        selectRow(ns, C)
        eq(barKeys(ns), "whisper,group", "the member bar (查看 only for an inspectable unit, GF-UI-C)")
        local items = ns.UI.memberMenuItems(memberOf(ns, C))
        local texts = {}
        for _, it in ipairs(items) do texts[#texts + 1] = plain(it.text) end
        eq(table.concat(texts, ","), "會階 3 會員,密語,組隊,龍火護符：" .. ns.UI.AMULET_RESULT["no-authority"], "the right-click menu: the rank, then the same (GF-061-A: 龍火護符 greyed, with why)")
        eq(ns.UI.inviteButton._shown, false, "no 邀請入會")
        eq(ns.UI.infoButton._shown, true, "公會資訊 (reading is for everyone)")
        eq(ns.UI.gameGuildButton, nil, "GF-UI-C: no 遊戲公會 button")
        eq(ns.UI.officerVisible, false, "no 幹部註記 column")
        local row = rowFor(ns, C)
        eq(row.cell.note:GetText(), "公開備註", "the guild note is shown")
        eq(row.cell.officerNote._shown, false, "officer note cell hidden")
        -- The guild info window: read only.
        local f = ns.UI.openGuildInfo()
        eq(f.editMotd._shown, false, "no edit for the message of the day")
        eq(f.editInfo._shown, false, "no edit for the guild info")
        -- Whisper, group and look up call the game's functions.
        selectRow(ns, C)
        for _, b in ipairs(ns.UI.actionBar.buttons) do if b:IsShown() then wow.click(b) end end
        eq(calls(), "tell:" .. C .. ",group:" .. C, "whisper, group")
    end)

    test("GF-001-Q with rights: by the target's rank (never up to mine, never on higher ranks or myself)", function()
        local ns = login({ guildPerms = ALL, myRankIndex = 1 })
        selectRow(ns, C) -- 會員 (2)
        eq(barKeys(ns), "whisper,group", "GF-UI-C: no officer tools in the bar")
        eq(menuKeys(ns, C), "whisper,group,demote,publicNote,officerNote,remove,amulet-off", "會員: not promoted to my own rank")
        eq(menuKeys(ns, D), "whisper,group,promote,publicNote,officerNote,remove,amulet-off", "新進: promote, no demote below the lowest")
        eq(menuKeys(ns, B), "whisper,group,publicNote,officerNote,amulet-off", "the guild master: notes only (GF-061-A: 龍火護符 greyed)")
        eq(menuKeys(ns, "測試甲-測試伺服器"), "whisper,publicNote,officerNote,amulet", "myself: no group, no rank change, no remove (GF-055-A: 龍火護符 last, anyone marks oneself)")
        eq(ns.UI.inviteButton._shown, true, "邀請入會")
        eq(ns.UI.officerVisible, true, "幹部註記 column")
        eq(rowFor(ns, C).cell.officerNote:GetText(), "幹部備註", "officer note shown")
        local items = ns.UI.memberMenuItems(memberOf(ns, D))
        eq(#items, 8, "right-click: the rank and 6 actions, then 龍火護符 greyed (GF-061-A)")
    end)

    test("GF-001-Q removing, demoting and (GF-019-B) promoting ask first in the game's confirm box", function()
        local ns = login({ guildPerms = ALL, myRankIndex = 1 })
        local function press(key) return pressItem(ns, C, key) end
        ok(press("remove"), "踢出公會 pressed")
        eq(calls(), "", "nothing yet")
        local p = wow.popup()
        ok(p and p.text:find("測試丙", 1, true) and p.text:find("踢出公會", 1, true), "the box names who and what: " .. tostring(p and p.text))
        wow.cancelPopup()
        eq(calls(), "", "cancelled: nothing")
        press("remove")
        wow.acceptPopup()
        eq(calls(), "uninvite:" .. C, "confirmed: removed")
        wow.state.guildCalls = {}
        press("demote")
        ok(wow.popup().text:find("降一階", 1, true), "demote asks too")
        wow.acceptPopup()
        eq(calls(), "demote:" .. C, "confirmed: demoted")
        wow.state.guildCalls = {}
        -- GF-019-B (D-022): promoting asks first too.
        pressItem(ns, D, "promote")
        eq(calls(), "", "promote: nothing yet")
        ok(wow.popup() and wow.popup().text:find("升一階", 1, true), "promote asks too")
        wow.acceptPopup()
        eq(calls(), "promote:" .. D, "confirmed: promoted")
    end)

    test("GF-001-Q notes, the message of the day, guild info, invite, the game's guild window", function()
        local ns = login({ guildPerms = ALL, myRankIndex = 1 })
        local function press(key) return pressItem(ns, C, key) end
        press("publicNote")
        eq(wow.popup().editBox:GetText(), "公開備註", "the box starts with the note")
        wow.acceptPopup("新的公會註記")
        eq(calls(), "publicNote:3:新的公會註記", "GuildRosterSetPublicNote(index, text)")
        ns.GuildAdmin.invalidate(); ns.UI.refresh()
        eq(rowFor(ns, C).cell.note:GetText(), "新的公會註記", "shown")
        wow.state.guildCalls = {}
        press("officerNote")
        wow.acceptPopup("新的幹部註記")
        eq(calls(), "officerNote:3:新的幹部註記", "GuildRosterSetOfficerNote(index, text)")
        wow.state.guildCalls = {}
        wow.click(ns.UI.inviteButton)
        wow.acceptPopup("測試戊")
        eq(calls(), "invite:測試戊", "GuildInvite")
        wow.state.guildCalls = {}
        wow.state.motd = "今天打黑石"
        local f = ns.UI.openGuildInfo()
        eq(f.motd:GetText(), "今天打黑石", "message of the day")
        ok(f.editMotd._shown and f.editInfo._shown, "editable with the rights")
        wow.click(f.editMotd)
        wow.acceptPopup("明天打通靈")
        eq(calls(), "motd:明天打通靈", "GuildSetMOTD")
        eq(f.motd:GetText(), "明天打通靈", "shown at once")
        -- ESC closes the info window first, the roster after.
        ns.UI.openGuildInfo()
        wow.pressEscape()
        ok(not f:IsShown() and ns.Framework.isShown(), "ESC: the info window first")
    end)

    test("GF-001-Q functions the client lacks are hidden; 同步與診斷 says which", function()
        local ns = login({ guildPerms = ALL, myRankIndex = 1, noGuildAdmin = true })
        selectRow(ns, C)
        eq(menuKeys(ns, C), "whisper,group,amulet-off", "only what needs no guild function (GF-061-A: 龍火護符 greyed)")
        eq(ns.UI.inviteButton._shown, false, "no 邀請入會")
        eq(ns.UI.officerVisible, false, "no officer column without CanViewOfficerNote")
        local text = ns.GuildAdmin.diagText()
        ok(text:find("GuildUninvite", 1, true) and text:find("沒有", 1, true), "diag lists the missing ones: " .. text)
        ok(text:find("沒有管理權限", 1, true), "and no rights")
        local d = ns.Diag.open()
        local all = {}
        for _, l in ipairs(ns.Diag.lines()) do all[#all + 1] = l:GetText() end
        ok(table.concat(all, "\n"):find("函式", 1, true), "in the 同步與診斷 window")
        -- Without the confirm box, removing and demoting are hidden too.
        ns = login({ guildPerms = ALL, myRankIndex = 1 })
        StaticPopup_Show = nil
        ns.GuildAdmin.invalidate()
        selectRow(ns, C)
        eq(menuKeys(ns, C), "whisper,group,publicNote,officerNote,amulet-off", "no remove / demote without a confirm box (GF-061-A: 龍火護符 greyed)")
    end)

    test("GF-001-Q the officer note never reaches SavedVariables, the outbox or shared records", function()
        local SECRET = "幹部私密測試字串"
        local roster = wow.defaultRoster()
        roster[3].officerNote = SECRET
        roster[3].note = "公開測試字串"
        local ns = login({ guildPerms = ALL, myRankIndex = 1, roster = roster })
        eq(rowFor(ns, C).cell.officerNote:GetText(), SECRET, "shown in game to an officer")
        wow.advance(120)
        local saved = wow.logout()
        local text = wow.serializeSV("GreenFangToolkitDB", saved.GreenFangToolkitDB)
        ok(not text:find(SECRET, 1, true), "not in SavedVariables (outbox, roster snapshot, share)")
        ok(not text:find("幹部備註", 1, true), "no officer note at all")
        ok(not text:find("公開測試字串", 1, true), "the guild note is not stored either (unchanged rules)")
        for _, m in ipairs(wow.state.sent) do ok(not m.msg:find(SECRET, 1, true), "never sent") end
    end)

    test("GF-001-Q the page: the guild buttons (bottom row, GF-UI-B) and the member bar do not overlap", function()
        local ns = login({ guildPerms = ALL, myRankIndex = 1 })
        local list = { ns.UI.inviteButton, ns.UI.infoButton }
        local prevRight
        for _, b in ipairs(list) do
            local x = b._points[1][4]
            eq(b._points[1][1], "BOTTOMLEFT", "on the bottom row")
            ok(x >= 20, "inside the page on the left")
            if prevRight then ok(x >= prevRight, "apart") end
            prevRight = x + b.gfWidth
            ok(b._h >= 30, "30 px buttons")
        end
        ok(prevRight <= ns.UI.diagLeft, "left of 診斷")
        selectRow(ns, D)
        local last
        for _, b in ipairs(ns.UI.actionBar.buttons) do
            if b:IsShown() then
                eq(b._h, 30, "GF-UI-C: 30 px text buttons")
                if last then ok(b.flowX >= last.flowX + last.gfWidth + 8, "no overlap: " .. last._text .. " / " .. b._text) end
                last = b
            end
        end
        ok(last.flowX + last.gfWidth <= ns.UI.ROW_WIDTH, "inside the bar")
        ok(ns.UI.actionBar.nameWidth >= 22 + wow.textWidth("測試丁", ns.FIELD_FONT), "the name before the buttons")
    end)
end
