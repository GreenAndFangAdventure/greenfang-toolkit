-- GF-026-A (D-026; plan docs/research/GF-026-A_multi-guild-plan.md): the
-- toolkit works in every guild, partly without one; only website sync is
-- limited to ns.Config.syncGuilds (only 綠皮與獠牙冒險事務所 in this
-- version). Each guild keeps its own data; the legacy guild's local order /
-- adventure tables stay where they always were. Offline only; made-up names.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR
    local LEGACY = "綠皮與獠牙冒險事務所"
    local HEARTH = "爐石休閒度假總部"
    local OTHER = "測試用隨便公會"

    local function player(guild)
        local p = wow.defaultPlayer()
        p.guild = guild
        return p
    end
    local function login(guild, saved)
        if guild then wow.reset({ player = player(guild) }) else wow.reset({ inGuild = false }) end
        local ns = wow.login(ADDON_DIR, saved)
        wow.advance(30)
        return ns
    end
    local function outboxGuilds()
        local out = {}
        for _, e in ipairs(GreenFangToolkitDB.sync.outbox or {}) do
            local g = type(e.uploader) == "table" and e.uploader.guild or "?"
            out[g] = (out[g] or 0) + 1
        end
        return out
    end
    test("GF-026-A config: only the legacy guild is on the sync list; no guild lock is left", function()
        local ns = login(LEGACY)
        eq(ns.Config.guild, nil, "Config.guild is gone")
        eq(#ns.Config.syncGuilds, 1, "one guild on the sync list")
        eq(ns.Config.syncGuilds[1].name, LEGACY, "the legacy guild")
        eq(ns.Config.legacyGuild, LEGACY, "legacy guild")
        eq(ns.isTargetGuild, nil, "isTargetGuild removed")
        eq(ns.targetGuildName, nil, "targetGuildName removed")
        eq(ns.isSyncGuild(HEARTH, "測試伺服器"), false, "hearth not synced yet")
        -- No "target" guild state anywhere in the AddOn.
        for _, file in ipairs(wow.TOC_FILES) do
            local fh = io.open(ADDON_DIR .. "/" .. file, "rb")
            if fh then
                local src = fh:read("*a"); fh:close()
                ok(not src:find('guildState%(%)%s*[=~]=%s*"target"'), file .. " still checks the target guild")
                ok(not src:find("isTargetGuild", 1, true), file .. " uses isTargetGuild")
            end
        end
    end)

    for _, guild in ipairs({ HEARTH, OTHER }) do
        test("GF-026-A " .. guild .. ": every guild feature works, nothing goes to the website", function()
            local ns = login(guild)
            eq(ns.guildState(), "guild", "state")
            ok(ns.Roster.current(), "own roster")
            eq(ns.Roster.current().guild, guild, "own guild's snapshot")
            ok(ns.Share.store(), "share store")
            ok(GreenFangToolkitDB.share.guilds["測試伺服器|" .. guild], "share kept under its own guild")
            for _, id in ipairs({ "orders", "adventure", "recipes", "supply", "bank" }) do
                ns.Framework.open(id)
                eq(ns.Framework.isModuleShown(id), true, id .. " opens")
                local cp = ns.Framework.closedPanel()
                ok(not (cp and cp:IsShown()), id .. " is not closed")
            end
            eq(ns.Orders.part(), GreenFangToolkitDB.orders.byGuild["測試伺服器|" .. guild], "orders part under byGuild")
            eq(ns.Adventure.part(), GreenFangToolkitDB.adventure.byGuild["測試伺服器|" .. guild], "adventure part under byGuild")
            wow.logout()
            eq(next(outboxGuilds()), nil, "outbox empty")
            ok(ns.Sync.statusText():find("這個公會沒有連網站", 1, true), "status says no website")
            local r = ns.WebOrders.import("anything", "paste")
            eq(r.code, "other-guild", "website orders not imported")
        end)
    end

    test("GF-026-A legacy guild: synced exactly as before, local tables at the top level", function()
        local ns = login(LEGACY)
        eq(ns.guildState(), "guild", "state")
        eq(ns.Orders.part(), GreenFangToolkitDB.orders, "orders part is the top level")
        eq(ns.Adventure.part(), GreenFangToolkitDB.adventure, "adventure part is the top level")
        eq(GreenFangToolkitDB.orders.byGuild, nil, "no byGuild for the legacy guild")
        wow.logout()
        local g = outboxGuilds()
        ok((g[LEGACY] or 0) >= 1, "legacy guild entries in the outbox")
        for name in pairs(g) do eq(name, LEGACY, "only the legacy guild") end
    end)

    test("GF-026-A no guild: roster, recipes, orders, adventure, supply, bank, guild bank closed with one sentence", function()
        local ns = login(nil)
        eq(ns.guildState(), "none", "state")
        for id, key in pairs({ orders = "orders", adventure = "adventure", recipes = "recipes", supply = "supply", bank = "bank" }) do
            ns.Framework.open(id)
            local cp = ns.Framework.closedPanel()
            ok(cp and cp:IsShown(), id .. " shows the closed panel")
            eq(cp.text:GetText(), ns.NO_GUILD_TEXT[key], id .. " sentence")
            local p = ns.Framework.panel(id)
            ok(not (p and p:IsShown()), id .. " itself not shown")
        end
        eq(ns.UI.unavailableText(), ns.NO_GUILD_TEXT.roster, "roster sentence")
        eq(ns.GuildBank.TEXT.none, ns.NO_GUILD_TEXT.guildBank, "guild bank sentence")
        -- Open pages: the sleeping bag guide and the character page.
        ns.Framework.open("sleepingbag")
        eq(ns.Framework.isModuleShown("sleepingbag"), true, "sleeping bag opens")
        ok(not ns.Framework.closedPanel():IsShown(), "closed panel hidden again")
        ns.Framework.open("character")
        eq(ns.Framework.isModuleShown("character"), true, "character opens")
        -- The price scan works without a guild (kept on this computer).
        ns.Prices.onAuctionEvent("AUCTION_HOUSE_SHOW")
        eq(ns.Prices.ah.open, true, "auction house taken as open")
        eq(ns.Prices.ah.blocked, 0, "not blocked")
        wow.logout()
        eq(next(outboxGuilds()), nil, "nothing for the website")
        eq(GreenFangToolkitDB.orders and GreenFangToolkitDB.orders.byGuild, nil, "no byGuild part saved without a guild")
    end)

    test("GF-026-A no guild -> joins a guild: the closed page opens", function()
        local ns = login(nil)
        ns.Framework.open("orders")
        ok(ns.Framework.closedPanel():IsShown(), "closed")
        wow.state.inGuild = true
        wow.state.player.guild = HEARTH
        ns.Framework.open("orders")
        ok(not ns.Framework.closedPanel():IsShown(), "closed panel hidden")
        eq(ns.Framework.isModuleShown("orders"), true, "orders open")
    end)

    test("GF-026-A same account, two guilds: the legacy guild's local order / adventure state survives the other guild", function()
        -- 綠皮 character: local state of orders and tickets that only its guild knows.
        local ns = login(LEGACY)
        local O, A = ns.Orders.part(), ns.Adventure.part()
        O.seen["gLEG.1|w"] = true
        O.unsure["gLEG.1"] = ns.now()
        O.pay["gLEG.1"] = { t = ns.now() }
        A.seen["aLEG.1|x"] = true
        A.reopen["aLEG.1"] = true
        A.deleted["aLEG.1"] = ns.now()
        local saved = wow.logout()
        -- 爐石 character on the same account: maintenance runs there.
        ns = login(HEARTH, saved)
        ns.Orders.maintain()
        ns.Adventure.maintain()
        ns.Orders.part().seen["gHS.1|w"] = true
        saved = wow.logout()
        local db = saved.GreenFangToolkitDB
        eq(db.orders.seen["gLEG.1|w"], true, "legacy seen kept")
        ok(db.orders.unsure["gLEG.1"], "legacy unsure kept")
        ok(db.orders.pay["gLEG.1"], "legacy pay kept")
        eq(db.adventure.seen["aLEG.1|x"], true, "legacy ticket seen kept")
        eq(db.adventure.reopen["aLEG.1"], true, "legacy reopen kept")
        ok(db.adventure.deleted["aLEG.1"], "legacy deleted kept")
        local hp = db.orders.byGuild["測試伺服器|" .. HEARTH]
        ok(hp, "hearth part saved")
        eq(hp.seen["gLEG.1|w"], nil, "nothing of the legacy guild in the hearth part")
        eq(db.orders.seen["gHS.1|w"], nil, "nothing of the hearth guild at the top level")
        -- Each guild's roster and shared records stay apart.
        ok(db.roster.snapshots["測試伺服器|" .. LEGACY], "legacy roster")
        ok(db.roster.snapshots["測試伺服器|" .. HEARTH], "hearth roster")
        ok(db.share.guilds["測試伺服器|" .. LEGACY], "legacy shares")
        ok(db.share.guilds["測試伺服器|" .. HEARTH], "hearth shares")
        for _, e in ipairs(db.sync.outbox) do eq(e.uploader.guild, LEGACY, "outbox: only the legacy guild") end
        -- Back on the 綠皮 character: its own state, the hearth roster never shown.
        ns = login(LEGACY, saved)
        eq(ns.Orders.part().pay["gLEG.1"] ~= nil, true, "legacy pay read back")
        eq(ns.Roster.current().guild, LEGACY, "own roster")
    end)

    test("GF-026-A old save (0.16.45): nothing moved, the legacy guild reads it where it was", function()
        local t = 1763360000
        local old = { GreenFangToolkitDB = {
            schema = "gf.toolkit", schemaVersion = 2, settings = {}, roster = { snapshots = {} },
            sync = { enabled = true, noticeShown = true, outbox = {} },
            orders = { history = {}, seen = { ["gOLD.1|w"] = true }, trades = {}, unsure = {},
                reagents = {}, pay = { ["gOLD.1"] = { t = t } } },
            adventure = { seen = {}, reopen = { ["aOLD.1"] = true }, log = {}, deleted = { ["aOLD.1"] = t } },
        } }
        local ns = login(LEGACY, old)
        eq(ns.Orders.part(), GreenFangToolkitDB.orders, "the same table")
        ok(GreenFangToolkitDB.orders.pay["gOLD.1"], "old pay where it was")
        eq(GreenFangToolkitDB.orders.byGuild, nil, "no byGuild made")
        eq(GreenFangToolkitDB.adventure.byGuild, nil, "no byGuild made")
        eq(GreenFangToolkitDB.schemaVersion, 2, "schemaVersion unchanged")
    end)

    test("GF-026-A whisper: someone not on this guild's roster is dropped", function()
        local ns = login(HEARTH)
        local r = ns.Share.onMessage(ns.Share.PREFIX, "x", "WHISPER", "陌生人-測試伺服器")
        eq(r, "not-in-roster", "share")
        r = ns.Orders.ledger:onMessage(ns.Orders.ledger.cfg.prefix, "x", "WHISPER", "陌生人-測試伺服器")
        eq(r, "not-in-roster", "ledger")
    end)

    test("GF-026-A peers carry the guild the character is in", function()
        local ns = login(HEARTH)
        for _, p in pairs(GreenFangToolkitDB.peers or {}) do eq(p.guild, HEARTH, "peer guild") end
        eq(ns.currentGuildName(), HEARTH, "current guild")
    end)
end
