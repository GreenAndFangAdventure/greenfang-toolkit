-- GF-UI-X (owner, 物資調度 screenshot: 「開關改 ON OFF」): the two-cell
-- switches of 自動集料 and 手動刊登 read 「ON｜OFF」 instead of 「開｜關」.
-- The lit cell, the clicks and the line beside it are as before; the words
-- fit their cells and nothing on the row is pushed. Offline only.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local function login()
        wow.reset()
        local ns = wow.login(ADDON_DIR)
        wow.advance(25)
        ns.Framework.open("supply")
        return ns
    end

    -- GF-067-A: the switches are on 個人設定 → 物資調度 (the same cells and setters).
    local function rows(ns)
        ns.SettingsUI.open("supply")
        local r = ns.SettingsUI.controls.supply
        return r.auto, r.manual
    end

    test("gfuix GF-UI-X 1 the switch cells read ON and OFF, on both rows", function()
        local ns = login()
        local UI = ns.SupplyUI
        eq(UI.SWITCH_STATE.on .. "|" .. UI.SWITCH_STATE.off, "ON|OFF", "the words")
        for _, r in ipairs({ rows(ns) }) do
            local c = r.pair
            eq(c.cells.on.text:GetText(), "ON", r.name:GetText() .. ": left cell")
            eq(c.cells.off.text:GetText(), "OFF", r.name:GetText() .. ": right cell")
            eq(c.cells.on.gfLit, c.gfOn, r.name:GetText() .. ": the lit cell")
        end
        eq(UI.switchState(true) .. "|" .. UI.switchState(false), "ON|OFF", "switchState")
        -- The other pair on the page (分享的餘料: 全部｜只算身上) is not an on/off switch: unchanged.
        eq(UI.SHARE_STATE.on .. "|" .. UI.SHARE_STATE.off, "全部|只算身上", "the share pair kept")
    end)

    test("gfuix GF-UI-X 2 the lit cell and the clicks as before; the line beside it unchanged", function()
        local ns = login()
        local UI, S = ns.SupplyUI, ns.Supply
        local ra, rm = rows(ns)
        local a, m = ra.pair, rm.pair
        eq(S.autoOn(), true, "自動集料 on by default (GF-009-R)")
        a.cells.on._scripts.OnClick(a.cells.on)
        eq(S.autoOn(), true, "the lit cell does nothing")
        a.cells.off._scripts.OnClick(a.cells.off)
        eq(S.autoOn(), false, "OFF turns it off")
        eq(a.cells.off.gfLit, true, "OFF lit"); eq(a.cells.on.gfLit, false, "ON grey")
        eq(ra.desc:GetText(), "已關閉：不計算、不分享", "the off line, in words")
        a.cells.on._scripts.OnClick(a.cells.on)
        eq(S.autoOn(), true, "ON turns it on")
        eq(a.cells.on.gfLit, true, "ON lit"); eq(a.gfOn, true, "reads ON")
        eq(ra.desc:GetText(), "依任務與存貨算缺件並分享", "the on line")
        eq(S.manualOn(), true, "手動刊登 on by default")
        m.cells.off._scripts.OnClick(m.cells.off)
        eq(S.manualOn(), false, "OFF turns it off"); eq(m.gfOn, false, "reads OFF")
        eq(rm.desc:GetText(), "已關閉：不分享、不顯示刊登", "the off line")
    end)

    test("gfuix GF-UI-X 3 ON and OFF fit their cells; the cells are equal; nothing on the row is pushed", function()
        local ns = login()
        local UI, SU = ns.SupplyUI, ns.SettingsUI
        for _, r in ipairs({ rows(ns) }) do
            local c = r.pair
            local on, off = c.cells.on, c.cells.off
            eq(on._w, off._w, "two equal cells")
            for _, b in ipairs({ on, off }) do
                local t = b.text:GetText()
                -- The upper estimate (ns.labelWidth) and the mock's width, 4 px each side.
                ok(ns.labelWidth(t) + 8 <= b._w, t .. " fits its cell (" .. ns.labelWidth(t) .. " + 8 <= " .. b._w .. ")")
                ok(wow.textWidth(t, b.text._font) + 8 <= b._w, t .. " fits its cell (mock width)")
            end
            eq(off._points[1][4], on._w, "OFF right after ON")
            eq(c._w, on._w + off._w, "the pair is the two cells")
            ok(c._points[1][4] >= SU.LEFT_X + ns.labelWidth(r.name:GetText()), "the name before the pair")
            ok(c._points[1][4] + c._w + 8 <= SU.LEFT_X + SU.SUPPLY_DESC_X, "the line after the pair")
            local lineRight = SU.LEFT_X + SU.SUPPLY_DESC_X + r.desc._fixedWidth
            ok(lineRight <= SU.LEFT_X + SU.LEFT_W, "the line ends inside the column (the scope words are on the header line)")
            for _, on2 in ipairs({ true, false }) do
                local t = r.def.desc(on2)
                ok(ns.labelWidth(t) <= r.desc._fixedWidth, "the line fits: " .. t)
            end
        end
    end)
end
