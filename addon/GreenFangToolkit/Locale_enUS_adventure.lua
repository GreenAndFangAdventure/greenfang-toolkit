-- English lines for 冒險業務 (Adventures): adventures, raids, raid wishes, camps, sleeping bag.
-- GF-070-A made this file empty so a later version adds its lines here
-- without touching the TOC or another area's file (see
-- docs/guide/en/GLOSSARY.md for the terms, Locale.lua for the rules:
-- the Chinese text is the key, ASCII English only).

local _, ns = ...

ns.Locale.add("adventure", {
    -- GF-071-A: the 組隊 (Invite to Group) tooltip of a ticket for more than 5.
    ["超過 5 人：遊戲的小隊最多 5 人。前 4 位進隊後，請用遊戲的隊伍選單轉成團隊，再按一次組隊邀請其他人。"] =
        "More than 5: a party holds 5. Once the first 4 have joined, convert to a raid from the game's group menu, then press Invite to Group again for the rest.",
    -- GF-073-A: the 人數 (Group size) panel the 職責 row of a new adventure opens.
    ["設定人數"] = "Set the group size",
    ["合計 %d／建議 %d"] = "Total %d / suggested %d",
    ["超過這個副本一般的人數"] = "More than this instance usually takes",
    ["超過一般小隊的人數"] = "More than a usual party",
})
