"""English text check for GreenFangToolkit (GF-070-A, D-040).

    python scripts/i18n_check.py [--file NAME] [--keys] [--strict]
    python scripts/release_checks.py i18n [--strict]

The add-on keeps its Chinese text in the code and uses it as the key
("中文原文當鍵", addon/GreenFangToolkit/Locale.lua); the English lines are in
addon/GreenFangToolkit/Locale_enUS_*.lua (one file per area). For every file
of the TOC this prints:

    wrapped       Chinese strings marked for English: N_("..."), L("..."),
                  Lf("..."), Ln("..."), or the text argument of a shared
                  widget that translates by itself (textButton, checkBox,
                  fieldLabel, ...)
    no English    wrapped strings with no English line yet
    not wrapped   Chinese strings not marked yet (later versions)
    英文完成度     distinct Chinese strings with an English line / all of them

and, over all area files: English lines no code uses any more, and English
lines that are not plain ASCII (the English client's fonts have no Chinese
glyphs or full-width punctuation).

--strict fails (exit 1) when a file in SCOPE (the parts in English since
GF-070-A) has a wrapped string without English, or an English line is not
ASCII. --keys lists the strings themselves (with --file: of that file only).

Standard library only.
"""
import argparse
import os
import re
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
ADDON = os.path.join(ROOT, "addon", "GreenFangToolkit")
TOC = os.path.join(ADDON, "GreenFangToolkit.toc")

# Calls whose text argument is put into English by the call itself.
WRAPPERS = {"N_", "L", "Lf", "Ln"}
SELF_TRANSLATING = {"textButton", "checkBox", "fieldLabel", "setLabel", "confirm", "header", "iconButton", "L"}

# The files (or parts of files) in English since GF-070-A: in these, every
# wrapped string must have an English line (--strict). A later version adds
# its files here.
SCOPE = [
    "Core.lua", "Themes.lua", "Theme.lua", "Framework.lua", "Widgets.lua",
    "UI.lua", "GuildAdmin.lua", "Profile.lua", "ProfileUI.lua", "Character.lua", "SettingsUI.lua",
    "KeyItemsUI.lua", "LevelStats.lua", "Alts.lua", "Talents.lua", "Attune.lua", "AttuneRank.lua",
    "Recommend.lua", "Sync.lua", "Diag.lua", "Locale.lua", "RosterPick.lua",
]

CJK = re.compile(r"[\u3000-\u303f\u3400-\u9fff\uff00-\uffef\u2014\u2026\u300c-\u300f]")


def toc_files(toc=TOC):
    out = []
    with open(toc, encoding="utf-8-sig") as f:
        for line in f:
            line = line.strip()
            if line and not line.startswith("#") and line.endswith(".lua"):
                out.append(line.replace("\\", "/"))
    return out


def _unescape(body):
    out, i = [], 0
    while i < len(body):
        ch = body[i]
        if ch == "\\" and i + 1 < len(body):
            nxt = body[i + 1]
            out.append({"n": "\n", "t": "\t", "\\": "\\", '"': '"', "'": "'"}.get(nxt, nxt))
            i += 2
            continue
        out.append(ch)
        i += 1
    return "".join(out)


def tokens(src):
    """Lua tokens: (kind, value, line). kinds: str, name, op. Comments dropped."""
    i, n, line = 0, len(src), 1
    out = []
    while i < n:
        ch = src[i]
        if ch == "\n":
            line += 1
            i += 1
            continue
        if ch in " \t\r":
            i += 1
            continue
        if src.startswith("--", i):
            m = re.match(r"--\[(=*)\[", src[i:])
            if m:
                close = "]" + m.group(1) + "]"
                j = src.find(close, i)
                j = n if j < 0 else j + len(close)
            else:
                j = src.find("\n", i)
                j = n if j < 0 else j
            line += src.count("\n", i, j)
            i = j
            continue
        m = re.match(r"\[(=*)\[", src[i:])
        if m:
            close = "]" + m.group(1) + "]"
            j = src.find(close, i + len(m.group(0)))
            j = n if j < 0 else j
            out.append(("str", src[i + len(m.group(0)):j], line))
            line += src.count("\n", i, j)
            i = j + len(close)
            continue
        if ch in "\"'":
            j = i + 1
            while j < n and src[j] != ch:
                j += 2 if src[j] == "\\" else 1
            out.append(("str", _unescape(src[i + 1:j]), line))
            i = j + 1
            continue
        m = re.match(r"[A-Za-z_][A-Za-z0-9_]*", src[i:])
        if m:
            out.append(("name", m.group(0), line))
            i += len(m.group(0))
            continue
        m = re.match(r"0[xX][0-9a-fA-F]+|\d+\.?\d*(?:[eE][+-]?\d+)?", src[i:])
        if m:
            out.append(("num", m.group(0), line))
            i += len(m.group(0))
            continue
        out.append(("op", ch, line))
        i += 1
    return out


def strings_of(path):
    """Every Chinese string literal of a Lua file: [(text, line, wrapped)]."""
    with open(path, encoding="utf-8-sig") as f:
        toks = tokens(f.read())
    out = []
    stack = []  # call names of the open parentheses (None: not a call)
    for k, (kind, val, line) in enumerate(toks):
        if kind == "op" and val == "(":
            prev = toks[k - 1] if k > 0 else None
            stack.append(prev[1] if prev and prev[0] == "name" else None)
            continue
        if kind == "op" and val == ")":
            if stack:
                stack.pop()
            continue
        if kind != "str" or not CJK.search(val):
            continue
        prev = toks[k - 1] if k > 0 else None
        prev2 = toks[k - 2] if k > 1 else None
        wrapped = False
        if prev and prev[1] == "(" and prev2 and prev2[0] == "name" and prev2[1] in WRAPPERS:
            wrapped = True
        elif prev and prev[1] == "[" and prev2 and prev2[0] == "name" and prev2[1] == "L":
            wrapped = True
        elif stack and stack[-1] in SELF_TRANSLATING:
            wrapped = True
        out.append((val, line, wrapped))
    return out


def english_lines(addon=ADDON):
    """The English lines of every Locale_enUS_*.lua: {chinese: (english, file, line)}."""
    lines = {}
    for name in sorted(os.listdir(addon)):
        if not (name.startswith("Locale_enUS_") and name.endswith(".lua")):
            continue
        with open(os.path.join(addon, name), encoding="utf-8-sig") as f:
            toks = tokens(f.read())
        k = 0
        while k < len(toks) - 4:
            a, key, b, eq = toks[k], toks[k + 1], toks[k + 2], toks[k + 3]
            if a[1] == "[" and key[0] == "str" and b[1] == "]" and eq[1] == "=":
                v = toks[k + 4]
                if v[0] == "str":
                    lines.setdefault(key[1], ([v[1]], name, key[2]))
                    k += 5
                    continue
                if v[1] == "{":
                    vals, j = [], k + 5
                    while j < len(toks) and toks[j][1] != "}":
                        if toks[j][0] == "str":
                            vals.append(toks[j][1])
                        j += 1
                    lines.setdefault(key[1], (vals, name, key[2]))
                    k = j + 1
                    continue
            k += 1
    return lines


def report(addon=ADDON, only=None, show_keys=False, strict=False, out=sys.stdout):
    files = toc_files(os.path.join(addon, "GreenFangToolkit.toc"))
    en = english_lines(addon)
    used = set()
    problems = []
    rows = []
    tot = {"all": 0, "done": 0, "wrapped": 0, "missing": 0, "unwrapped": 0}
    for rel in files:
        if os.path.basename(rel).startswith("Locale_enUS_"):
            continue
        path = os.path.join(addon, rel)
        if not os.path.isfile(path):
            continue
        found = strings_of(path)
        distinct = {}
        for text, line, wrapped in found:
            used.add(text)
            d = distinct.setdefault(text, [line, False])
            d[1] = d[1] or wrapped
        if not distinct:
            continue
        done = sum(1 for t in distinct if t in en)
        wrapped = [t for t, (_, w) in distinct.items() if w]
        missing = [t for t in wrapped if t not in en]
        unwrapped = [t for t, (_, w) in distinct.items() if not w]
        rows.append((rel, len(distinct), done, len(wrapped), missing, unwrapped, distinct))
        tot["all"] += len(distinct)
        tot["done"] += done
        tot["wrapped"] += len(wrapped)
        tot["missing"] += len(missing)
        tot["unwrapped"] += len(unwrapped)
        if strict and rel in SCOPE and missing:
            for t in missing:
                problems.append("%s:%d wrapped without English: %s" % (rel, distinct[t][0], t))
    print("%-24s %6s %6s %6s %6s  %s" % ("file", "中文", "包住", "缺英文", "未包", "英文完成度"), file=out)
    for rel, n, done, w, missing, unwrapped, distinct in rows:
        if only and os.path.basename(rel) != only:
            continue
        mark = "*" if rel in SCOPE else " "
        print("%s%-23s %6d %6d %6d %6d  %5.1f%%" % (mark, rel, n, w, len(missing), len(unwrapped), 100.0 * done / n), file=out)
        if show_keys:
            for t in missing:
                print("    缺英文 %d: %s" % (distinct[t][0], t), file=out)
            if only:
                for t in unwrapped:
                    print("    未包 %d: %s" % (distinct[t][0], t), file=out)
    scope = [r for r in rows if r[0] in SCOPE]
    s_all = sum(r[1] for r in scope)
    s_done = sum(r[2] for r in scope)
    s_missing = sum(len(r[4]) for r in scope)
    print("全部：中文 %d 種、有英文 %d（英文完成度 %.1f%%）；包住 %d、缺英文 %d、未包 %d" % (
        tot["all"], tot["done"], 100.0 * tot["done"] / max(1, tot["all"]), tot["wrapped"], tot["missing"], tot["unwrapped"]), file=out)
    print("這一版範圍（* 的檔案）：中文 %d 種、有英文 %d（%.1f%%）、包住但缺英文 %d" % (
        s_all, s_done, 100.0 * s_done / max(1, s_all), s_missing), file=out)
    unused = sorted(t for t in en if t not in used)
    print("沒有程式用到的英文條目：%d" % len(unused), file=out)
    if show_keys:
        for t in unused:
            print("    %s:%d %s" % (en[t][1], en[t][2], t), file=out)
    for t, (vals, name, line) in sorted(en.items(), key=lambda x: (x[1][1], x[1][2])):
        for v in vals:
            if any(ord(ch) > 126 for ch in v):
                problems.append("%s:%d English is not ASCII: %s" % (name, line, v))
    print("英文條目：%d（%s）" % (len(en), "、".join("%s %d" % (n, sum(1 for v in en.values() if v[1] == n))
                                       for n in sorted({v[1] for v in en.values()}))), file=out)
    for p in problems:
        print("i18n check: " + p, file=out)
    if strict:
        print("i18n check: %s" % ("ok" if not problems else "%d problems" % len(problems)), file=out)
    return problems


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--addon", default=ADDON)
    ap.add_argument("--file")
    ap.add_argument("--keys", action="store_true")
    ap.add_argument("--strict", action="store_true")
    args = ap.parse_args(argv)
    problems = report(args.addon, args.file, args.keys, args.strict)
    return 1 if (args.strict and problems) else 0


if __name__ == "__main__":
    sys.exit(main())
