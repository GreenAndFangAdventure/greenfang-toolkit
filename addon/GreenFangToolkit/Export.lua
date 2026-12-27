-- Export: copyable TSV and JSON, unchanged from v0.3.1 so the site's existing
-- admin import (gfguildroster.report schemaVersion 1) keeps working.
-- Manual export is the player's own choice and still includes zone/online.

local _, ns = ...
local str = ns.str

local Export = {}
ns.Export = Export
Export.PART_LIMIT = 14500 -- conservative EditBox text length per copyable part

function Export.timestampText(snapshot)
    if not snapshot then return "未取得" end
    if type(snapshot.capturedAtLocal) == "string" and snapshot.capturedAtLocal ~= "" then
        return snapshot.capturedAtLocal
    end
    if type(snapshot.capturedAt) == "number" then
        local t = ns.localTime(snapshot.capturedAt)
        if t ~= "" then return t end
    end
    return "未取得"
end

function Export.professionText(m)
    if type(m.professions) ~= "table" or #m.professions == 0 then return "未取得" end
    local text = table.concat(m.professions, "、")
    if m.professionSource == "cached" then text = text .. "（舊資料）" end
    return text
end

function Export.raceText(m)
    if not m.race or m.race == "" then return "未取得" end
    if m.raceSource == "cached" then return m.race .. "（舊資料）" end
    return m.race
end

local function safeCell(value)
    return (str(value):gsub("[\t\r\n]", " "))
end

local escaped = {
    ['"'] = '\\"', ['\\'] = '\\\\', ['\b'] = '\\b', ['\f'] = '\\f',
    ['\n'] = '\\n', ['\r'] = '\\r', ['\t'] = '\\t',
}
function Export.jsonString(value)
    local valueString = str(value)
    return '"' .. valueString:gsub('[%z\1-\31\\"]', function(ch)
        return escaped[ch] or string.format("\\u%04x", ch:byte())
    end) .. '"'
end
local jsonString = Export.jsonString

local function numberOrNull(value)
    return type(value) == "number" and tostring(value) or "null"
end

local function jsonMember(m)
    local prof = {}
    for _, p in ipairs(type(m.professions) == "table" and m.professions or {}) do
        prof[#prof + 1] = jsonString(p)
    end
    return table.concat({
        '{"name":', jsonString(m.name), ',"race":', jsonString(m.race),
        ',"raceID":', numberOrNull(m.raceID), ',"raceSource":', jsonString(m.raceSource),
        ',"class":', jsonString(m.class), ',"classToken":', jsonString(m.classToken),
        ',"professions":[', table.concat(prof, ","), '],"professionSource":', jsonString(m.professionSource),
        ',"level":', numberOrNull(m.level), ',"zone":', jsonString(m.zone),
        ',"onlineAtCapture":', tostring(m.online == true), ',"guildRank":', jsonString(m.guildRank), '}'
    })
end

local function chunkRows(rows)
    local parts, this, length = {}, {}, 0
    for _, row in ipairs(rows) do
        if #this > 0 and (length + #row + 2 > Export.PART_LIMIT) then
            parts[#parts + 1] = this
            this, length = {}, 0
        end
        this[#this + 1] = row
        length = length + #row + 2
    end
    if #this > 0 then parts[#parts + 1] = this end
    return parts
end

function Export.jsonParts(s)
    local encoded = {}
    for _, m in ipairs(s.members) do encoded[#encoded + 1] = jsonMember(m) end
    local groups, parts = chunkRows(encoded), {}
    for i, group in ipairs(groups) do
        parts[i] = table.concat({
            '{"schema":"gfguildroster.report","schemaVersion":1,"addonVersion":', jsonString(ns.VERSION),
            ',"guild":', jsonString(s.guild), ',"realm":', jsonString(s.realm),
            ',"capturedAtUnix":', numberOrNull(s.capturedAt),
            ',"capturedAtUTC":', jsonString(s.capturedAtUTC),
            ',"capturedAtLocal":', jsonString(Export.timestampText(s)),
            ',"total":', numberOrNull(s.total), ',"onlineAtCapture":', numberOrNull(s.online),
            ',"part":', tostring(i), ',"partCount":', tostring(#groups),
            ',"members":[', table.concat(group, ","), ']}'
        })
    end
    return parts
end

function Export.tsvParts(s)
    local header = "角色\t種族\t職業\t專業技能\t等級\t位置\t掃描時狀態\t掃描時間（本機）"
    local lines = {}
    for _, m in ipairs(s.members) do
        lines[#lines + 1] = table.concat({
            safeCell(m.name), safeCell(Export.raceText(m)), safeCell(m.class),
            safeCell(Export.professionText(m)), tostring(m.level or 0),
            safeCell(str(m.zone) ~= "" and m.zone or "未記錄"),
            m.online and "在線" or "離線", Export.timestampText(s)
        }, "\t")
    end
    local groups, parts = chunkRows(lines), {}
    for i, group in ipairs(groups) do
        parts[i] = header .. "\n" .. table.concat(group, "\n")
    end
    return parts
end

---------------------------------------------------------------------------
-- GF-018-E: the guild bank's gold log (公會銀行頁「匯出」). Ranges: this
-- month, the last 3 months, every line kept, the monthly totals. Rows are
-- made in batches of BATCH per frame (GBankClassic's export streams its
-- lines 300 at a time the same way: Modules/UI.lua, BATCH = 300, a newer
-- export stops an older one by a generation number); never in combat. Each
-- part is at most BANK_PART_LIMIT characters; every JSON part is a whole
-- JSON document with the same outer keys.
---------------------------------------------------------------------------

Export.BATCH = 300
-- Characters per part of the guild bank export. 14,500 as the roster's until
-- the owner has tried one 100,000-character part in the game (MANUAL.md).
Export.BANK_PART_LIMIT = 14500
Export.RANGES = { "month", "3m", "all", "monthly" }
Export.RANGE_TEXT = { month = "本月", ["3m"] = "近三個月", all = "全部明細", monthly = "每月合計" }
Export.KIND_KEY = { d = "deposit", w = "withdraw", r = "repair", t = "withdrawForTab", b = "buyTab",
    s = "depositSummary", n = "buyRename", f = "refundRename", o = "other" }
Export.SOURCE_TEXT = { read = "自己讀", shared = "會友分享", archive = "封存" }

local function num(n) return string.format("%.0f", tonumber(n) or 0) end

-- Rows of parts at most limit characters (each row + 2).
function Export.chunk(rows, limit)
    local parts, this, length = {}, {}, 0
    for _, row in ipairs(rows) do
        if #this > 0 and (length + #row + 2 > limit) then
            parts[#parts + 1] = this
            this, length = {}, 0
        end
        this[#this + 1] = row
        length = length + #row + 2
    end
    if #this > 0 then parts[#parts + 1] = this end
    return parts
end

function Export.sourceOf(e)
    if e.src == "a" then return "archive" end
    return e.o and "shared" or "read"
end

-- 「12 金 34 銀 5 銅」 (no icons, for a spreadsheet).
function Export.coinText(copper)
    local cv = math.floor(math.abs(tonumber(copper) or 0))
    local g, s, c = math.floor(cv / 10000), math.floor(cv / 100) % 100, cv % 100
    local out = {}
    if g > 0 then out[#out + 1] = num(g) .. " 金" end
    if s > 0 then out[#out + 1] = s .. " 銀" end
    if c > 0 or #out == 0 then out[#out + 1] = c .. " 銅" end
    return table.concat(out, " ")
end

-- 「前後 30 分」「前後 5 小時」「前後 2 天」 (no ±: the game font lacks it).
function Export.errorText(p)
    p = math.max(0, tonumber(p) or 0)
    if p < 3600 then return "前後 " .. math.max(1, math.floor(p / 60 + 0.5)) .. " 分" end
    if p < 2 * 86400 then return "前後 " .. math.floor(p / 3600 + 0.5) .. " 小時" end
    return "前後 " .. math.floor(p / 86400 + 0.5) .. " 天"
end

local function when(t)
    if not date then return "" end
    local okD, s = pcall(date, "%Y-%m-%d %H:%M", math.floor(t))
    return okD and s or ""
end

Export.BANK_TSV_HEAD = "大約時間\t誤差\t最早\t最晚\t類型\t角色\t金額（銅）\t金額\t來源"
function Export.bankTSV(e)
    local GB = ns.GuildBank
    return table.concat({ when(e.t), Export.errorText(e.p), when(e.t - e.p), when(e.t + e.p),
        GB.KIND_NAME[e.k] or "其他", safeCell(e.n), num(e.a), Export.coinText(e.a),
        Export.SOURCE_TEXT[Export.sourceOf(e)] }, "\t")
end
function Export.bankJSON(e)
    return table.concat({ '{"at":', num(e.t), ',"atError":', num(e.p), ',"kind":', jsonString(Export.KIND_KEY[e.k] or "other"),
        ',"actorName":', jsonString(e.k == "s" and "" or e.n), ',"amount":', num(e.a),
        ',"source":', jsonString(Export.sourceOf(e)), '}' })
end

-- Monthly totals: one row per month and name, then the guild as a whole.
Export.MONTHLY_TSV_HEAD = "月份\t角色\t存入次數\t存入（銅）\t公會獎勵次數\t公會獎勵（銅）\t領出次數\t領出（銅）\t修裝次數\t修裝（銅）"
    .. "\t其他次數\t其他（銅）\t收入合計（銅）\t支出合計（銅）\t淨額（銅）\t讀到的天數\t明細"
local OTHER = { t = true, b = true, n = true, f = true, o = true }
function Export.monthlyTSV(r)
    local function k(x) local v = r.kinds[x]; return v and v.c or 0, v and v.s or 0 end
    local oc, os_ = 0, 0
    for x, v in pairs(r.kinds) do if OTHER[x] then oc, os_ = oc + v.c, os_ + v.s end end
    local dc, ds = k("d"); local sc, ss = k("s"); local wc, ws = k("w"); local rc, rs = k("r")
    local inc, out = ns.GuildBank.flows(r.kinds, r.pair)
    return table.concat({ r.month, r.guild and "（公會整體）" or safeCell(r.name), dc, num(ds), sc, num(ss), wc, num(ws), rc, num(rs),
        oc, num(os_), num(inc), num(out), num(inc - out), r.days, r.frozen and "已清除" or "還在" }, "\t")
end
function Export.monthlyJSON(r)
    local kinds = {}
    for _, x in ipairs(ns.GuildBank.KIND_ORDER) do
        local v = r.kinds[x]
        if v then kinds[#kinds + 1] = jsonString(Export.KIND_KEY[x]) .. ':{"count":' .. num(v.c) .. ',"amount":' .. num(v.s) .. "}" end
    end
    local inc, out = ns.GuildBank.flows(r.kinds, r.pair)
    return table.concat({ '{"month":', jsonString(r.month), ',"scope":', jsonString(r.guild and "guild" or "member"),
        ',"actorName":', jsonString(r.guild and "" or r.name), ',"coveredDays":', num(r.days),
        ',"detailKept":', tostring(not r.frozen), ',"income":', num(inc), ',"spend":', num(out), ',"net":', num(inc - out),
        ',"kinds":{', table.concat(kinds, ","), '}}' })
end

-- The months a range takes (oldest first).
function Export.bankMonths(range, g, now)
    local GB = ns.GuildBank
    local cur = GB.monthOf(now)
    if range == "month" then return { cur } end
    if range == "3m" then local p = GB.prevMonth(cur); return { GB.prevMonth(p), p, cur } end
    local out = {}
    for _, M in ipairs(GB.months(g)) do
        if range == "monthly" or not GB.frozen(g, M) then table.insert(out, 1, M) end
    end
    return out
end

-- Wrap encoded rows into parts. meta: { format, kind, guild, realm, exportedAt, range, coverage }.
function Export.bankParts(rows, meta)
    local limit = meta.limit or Export.BANK_PART_LIMIT
    if meta.format == "json" then
        local cov = {}
        for _, x in ipairs(meta.coverage or {}) do
            cov[#cov + 1] = '{"from":' .. num(x.f) .. ',"to":' .. num(x.t) .. ',"reads":' .. num(x.r) .. (x.m and ',"merged":true' or "") .. "}"
        end
        local function head(i, n)
            return '{"schema":"gf.toolkit.export","v":1,"kind":' .. jsonString(meta.kind) .. ',"guild":' .. jsonString(meta.guild)
                .. ',"realm":' .. jsonString(meta.realm) .. ',"exportedAt":' .. num(meta.exportedAt) .. ',"range":' .. jsonString(meta.range)
                .. ',"addonVersion":' .. jsonString(ns.VERSION) .. ',"part":' .. i .. ',"parts":' .. n .. ',"rows":['
        end
        local tail = '],"coverage":[' .. table.concat(cov, ",") .. "]}"
        local room = math.max(200, limit - #head(99999, 99999) - #tail)
        local groups = Export.chunk(rows, room)
        if #groups == 0 then groups = { {} } end
        local parts = {}
        for i, group in ipairs(groups) do parts[i] = head(i, #groups) .. table.concat(group, ",") .. tail end
        return parts
    end
    local header = meta.kind == "guild.bankMoney.monthly" and Export.MONTHLY_TSV_HEAD or Export.BANK_TSV_HEAD
    local groups = Export.chunk(rows, math.max(200, limit - #header - 1))
    if #groups == 0 then groups = { {} } end
    local parts = {}
    for i, group in ipairs(groups) do parts[i] = header .. (#group > 0 and ("\n" .. table.concat(group, "\n")) or "") end
    return parts
end

-- The export as a job over several frames. opts: { format, range, limit }.
-- onDone(parts, info) or onDone(nil, why) with why "combat" / "none" / "stopped".
-- onStep(done, total) after each batch. Returns the job (job.step() runs one
-- step now; tests).
Export.gen = 0
Export.stats = { jobs = 0, steps = 0, rows = 0, stopped = 0 }
function Export.startBank(opts, onDone, onStep)
    local GB = ns.GuildBank
    opts = opts or {}
    Export.gen = Export.gen + 1
    local gen = Export.gen
    local format = opts.format == "json" and "json" or "tsv"
    local range = opts.range or "month"
    local g = GB.guildData()
    if not g then onDone(nil, "none"); return nil end
    if ns.inCombat() then Export.stats.stopped = Export.stats.stopped + 1; onDone(nil, "combat"); return nil end
    Export.stats.jobs = Export.stats.jobs + 1
    local now = math.floor(ns.Share.serverNow())
    local months = Export.bankMonths(range, g, now)
    local monthly = range == "monthly"
    local items, encoded = {}, {}
    local mi, ei = 1, 1
    local job = { gen = gen, format = format, range = range }
    local function finish()
        local meta = { format = format, kind = monthly and "guild.bankMoney.monthly" or "guild.bankMoney",
            guild = str((ns.call(GetGuildInfo, "player"))), realm = ns.realm(), exportedAt = now, range = range,
            coverage = GB.coverage(g), limit = opts.limit }
        local parts = Export.bankParts(encoded, meta)
        job.done = true
        onDone(parts, { rows = #encoded, months = months, format = format, range = range })
    end
    function job.step()
        if gen ~= Export.gen or job.done then return false end
        if ns.inCombat() then
            job.done = true
            Export.stats.stopped = Export.stats.stopped + 1
            onDone(nil, "combat")
            return false
        end
        Export.stats.steps = Export.stats.steps + 1
        if mi <= #months then
            -- One month per step: its lines (oldest first) or its totals rows.
            local M = months[mi]
            mi = mi + 1
            if monthly then
                local tot = GB.monthTotals(g, M)
                if tot.n > 0 then
                    local names = {}
                    for n in pairs(tot.names) do names[#names + 1] = n end
                    table.sort(names)
                    for _, n in ipairs(names) do
                        items[#items + 1] = { month = M, name = n, kinds = tot.names[n], days = tot.days, frozen = tot.frozen,
                            pair = GB.pairOf(tot, n) } -- GF-051-A: a tab bought counts once
                    end
                    items[#items + 1] = { month = M, guild = true, kinds = tot.guild, days = tot.days, frozen = tot.frozen,
                        pair = GB.pairOf(tot) }
                end
            elseif not GB.frozen(g, M) then
                local rows = GB.monthRows(g, M)
                for i = #rows, 1, -1 do items[#items + 1] = rows[i] end
            end
        else
            local stop = math.min(#items, ei + Export.BATCH - 1)
            for i = ei, stop do
                local it = items[i]
                if monthly then
                    encoded[#encoded + 1] = format == "json" and Export.monthlyJSON(it) or Export.monthlyTSV(it)
                else
                    encoded[#encoded + 1] = format == "json" and Export.bankJSON(it) or Export.bankTSV(it)
                end
            end
            Export.stats.rows = Export.stats.rows + (stop - ei + 1)
            ei = stop + 1
            if ei > #items then finish(); return false end
        end
        if onStep then onStep(math.min(ei - 1, #items), #items, mi - 1, #months) end
        return true
    end
    local function tick()
        if job.step() then ns.after(0, tick) end
    end
    ns.after(0, tick)
    return job
end

function Export.stopBank() Export.gen = Export.gen + 1 end
