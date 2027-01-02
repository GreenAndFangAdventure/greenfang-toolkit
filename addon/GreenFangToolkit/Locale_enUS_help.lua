-- English lines for 冒險指南 (Adventure Tips) and the help boxes (HelpText, FlowText).
-- GF-070-A made this file empty so a later version adds its lines here
-- without touching the TOC or another area's file (see
-- docs/guide/en/GLOSSARY.md for the terms, Locale.lua for the rules:
-- the Chinese text is the key, ASCII English only).

local _, ns = ...

ns.Locale.add("help", {
    -- GF-073-A: the 職責 row opens the 人數 panel; 更多設定 no longer holds 人數.
    ["這團要幾個坦克、治療、輸出；點這一列打開小面板改人數。"] =
        "How many tanks, healers and damage this group wants; click the row to change the numbers in a small panel.",
    ["打開後可以改錄取方式和標籤。"] = "Open it to change how people are accepted and the tags.",
})
