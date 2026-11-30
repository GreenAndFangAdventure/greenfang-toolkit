-- GF-001-D24: owner on 0.16.30, two of their own characters: an order sent
-- from one never reached the other. The receiving side's 同步與診斷 showed
-- 「伺服器 不明」 and 「寄件人不在名冊 8」. With the realm unknown
-- (ns.realm() == ""), a bare sender 「名字 姓氏」 became 「名字 姓氏-」, which
-- neither the roster's names nor the "Name-Realm" split could match, so every
-- message from a guild member was dropped as not-in-roster. On this realm
-- every character has a two-part name and the roster gives it without the
-- realm. Made-up names and GUIDs; offline only.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local REALM = "測試 伺服器"
    local GUID_A, GUID_B = "Player-0000-0000000A", "Player-0000-0000000B"
    local A_B = "0000-0000000B"

    -- The roster as this realm gives it: 「名字 姓氏」, no realm.
    local function roster()
        return {
            { name = "測試甲 姓甲", rank = "會員", level = 32, class = "德魯伊", classToken = "DRUID",
              zone = "雷霆崖", online = true, guid = GUID_A },
            { name = "測試乙 姓乙", rank = "會長", level = 60, class = "戰士", classToken = "WARRIOR",
              zone = "奧格瑪", online = true, guid = GUID_B },
        }
    end
    local function login(realm)
        local p = wow.defaultPlayer()
        p.name, p.guid, p.realm = "測試甲", GUID_A, realm
        wow.reset({ player = p, roster = roster() })
        local ns = wow.login(ADDON_DIR)
        ns.Share.rand = function(a) return a end
        wow.advance(25)
        return ns
    end
    local function vMsg(ns, a, t)
        local v = ns.Share.encodeValue("B", { level = 44, classToken = "WARRIOR" })
        return "S1~V~" .. a .. "~B~" .. ns.Share.b36(t) .. "~" .. ns.Share.hash(v) .. "~" .. v
    end
    local FORMS = { "測試乙 姓乙", "測試乙姓乙", "測試乙 姓乙-測試伺服器", "測試乙姓乙-測試伺服器" }

    test("GF-001-D24 1 realm unknown: the four ways a sender is written all find the member", function()
        local ns = login("")
        eq(ns.realm(), "", "the realm cannot be read")
        ok(ns.Roster.current(), "the roster is there")
        for _, s in ipairs(FORMS) do
            local m = ns.Comm.memberFor(s)
            ok(m and m.guid == GUID_B, "found: " .. s)
            ok(not ns.Comm.isSelf(s), "not us: " .. s)
        end
        -- Bank/Delivery add "-" .. ns.realm() to a bare name.
        local m = ns.Comm.memberFor("測試乙 姓乙-" .. ns.realm())
        ok(m and m.guid == GUID_B, "a bare name plus an empty realm")
        eq(ns.Comm.memberFor("無此人"), nil, "someone not in the roster")
        eq(ns.Comm.memberFor("無此人-測試伺服器"), nil, "someone not in the roster, with a realm")
    end)

    test("GF-001-D24 2 realm unknown: messages from a member are kept (were not-in-roster)", function()
        local ns = login("")
        local before = ns.Comm.rx().roster
        for _, s in ipairs(FORMS) do
            local lr = ns.Orders.ledger:onMessage(ns.Orders.PREFIX, "x", "GUILD", s)
            ok(lr ~= "not-in-roster", "orders ledger knows " .. s .. ": " .. tostring(lr))
            ns.Comm.noteRx(ns.Orders.PREFIX, s, lr)
        end
        eq(ns.Comm.rx().roster, before, "nothing counted as 寄件人不在名冊")
        local r = ns.Share.onMessage("GFTKS", vMsg(ns, A_B, wow.state.now - 10), "GUILD", "測試乙 姓乙")
        ok(r ~= "not-in-roster", "share: " .. tostring(r))
        ok(ns.Share.get(A_B, "B"), "the record is kept")
    end)

    test("GF-001-D24 3 realm unknown: our own echo is still ours", function()
        local ns = login("")
        ok(ns.Comm.isSelf("測試甲 姓甲"), "two-part name")
        ok(ns.Comm.isSelf("測試甲"), "UnitName")
        eq(ns.Comm.memberFor("測試甲 姓甲").guid, GUID_A, "the roster member is us")
    end)

    test("GF-001-D24 4 realm known: same realm matches, another realm never does", function()
        local ns = login(REALM)
        eq(ns.realm(), REALM, "the realm is read")
        for _, s in ipairs(FORMS) do
            local m = ns.Comm.memberFor(s)
            ok(m and m.guid == GUID_B, "found: " .. s)
        end
        eq(ns.Comm.memberFor("測試乙 姓乙-別的伺服器"), nil, "another realm, two-part")
        eq(ns.Comm.memberFor("測試乙姓乙-別的伺服器"), nil, "another realm, compact")
        ok(ns.Comm.isSelf("測試甲 姓甲-測試伺服器"), "us, with the realm")
    end)

    test("GF-001-D24 5 同步與診斷 says in plain words when the realm is unknown", function()
        local ns = login("")
        local text = ns.Comm.rxText()
        ok(text:find("伺服器名稱讀不到", 1, true), "diag: " .. text)
        local known = login(REALM)
        ok(not known.Comm.rxText():find("伺服器名稱讀不到", 1, true), "nothing said when the realm is known")
    end)
end
