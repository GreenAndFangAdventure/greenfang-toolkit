-- Config. Loaded first.
--
-- GF-026-A (D-026): the toolkit works in every guild (and partly without
-- one); only website sync is limited to a list.
--
-- syncGuilds: guilds whose data GF Sync may upload to the website. Only
-- guilds the website's upload contract accepts (docs/contracts/upload-api.md
-- §3). Adding one needs the conditions in
-- docs/research/GF-026-A_multi-guild-plan.md §4 (contract, GF Sync, outbox
-- per guild, the notice). Each entry:
--   name  : exact in-game guild name (GetGuildInfo("player"))
--   realm : exact realm name (GetRealmName()), or nil to accept any realm
--
-- legacyGuild: the only guild the toolkit served before GF-026. Its local
-- order / adventure tables stay where they always were (top level of
-- db.orders / db.adventure); every other guild gets its own byGuild part
-- (plan §2.3). Never change it: old saves of this guild live there.
--
-- report (GF-UI-AA): where players report the toolkit's problems; 同步與診斷
-- shows a 「問題回報」 button that gives this link to copy. The only place
-- the link is written.
--   url   : the link ("" = no 問題回報 button at all)
--   place : the name of that place, in the window's one-line how-to

local _, ns = ...

ns.Config = {
    syncGuilds = {
        { name = "綠皮與獠牙冒險事務所", realm = nil },
    },
    legacyGuild = "綠皮與獠牙冒險事務所",
    -- GF-026-A A2: guilds that get a theme automatically (Themes.lua); every
    -- other guild, and no guild, gets the neutral theme 爐邊的綠皮箱.
    themeGuilds = {
        greenfang = { "綠皮與獠牙冒險事務所" },
        hearth = { "爐石休閒度假總部" },
    },
    report = {
        url = "https://discord.com/channels/1291774352815030293/1577175905892180031",
        place = "綠皮工具箱維修所",
    },
}

-- GF-052-A: the level cap of this game (永恆服: 60), the one place it is
-- written for 等級統計 and the 龍火護符 counts. Other modules that still
-- write 60 themselves (the adventure table) are not changed by this.
ns.MAX_LEVEL = 60
