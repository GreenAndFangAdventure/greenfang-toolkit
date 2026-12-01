-- Config: the guild this toolkit serves. Loaded first.
--
-- Every guild check reads ns.Config.guild: site sync (Sync.lua), the roster
-- window (UI.lua / Roster.lua) and the player-facing text that names the
-- guild. To use the toolkit for another guild, change it here (and see
-- docs/research/guild-config.md for what else must change outside the AddOn).
--
--   name  : exact in-game guild name (GetGuildInfo("player"))
--   realm : exact realm name (GetRealmName()), or nil to accept any realm
--
-- report (GF-UI-AA): where players report the toolkit's problems; 同步與診斷
-- shows a 「問題回報」 button that gives this link to copy. The only place
-- the link is written.
--   url   : the link ("" = no 問題回報 button at all)
--   place : the name of that place, in the window's one-line how-to

local _, ns = ...

ns.Config = {
    guild = {
        name = "綠皮與獠牙冒險事務所",
        realm = nil,
    },
    report = {
        url = "https://discord.com/channels/1291774352815030293/1577175905892180031",
        place = "綠皮工具箱維修所",
    },
}
