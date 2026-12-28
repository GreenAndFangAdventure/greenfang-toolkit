"""Build addon/GreenFangToolkit/RecipeListData.lua (GF-035-B, cross-guild.md §7.1 RecipeList).

Usage (from the repo root):
    python -I scripts/build_recipe_list.py --sla SkillLineAbility.csv --tsc TradeSkillCategory.csv \
        --build 1.60.1.71346 --lv 1 [--prev addon/GreenFangToolkit/RecipeListData.lua] [--out FILE]
    python -I scripts/build_recipe_list.py --sla ... --tsc ... --check addon/GreenFangToolkit/RecipeListData.lua
    python -I scripts/build_recipe_list.py --selftest

--check (GF-057-A) writes nothing: it says, per profession, which recipes a
new client build has that the list lacks (added at the next --prev run),
which list IDs the build no longer has, and which it now files under another
profession (they keep their place; see the rules in RecipeListData.lua).
Exit code 1 when anything would be added.

Inputs: DB2 table exports (CSV with a header row) of one Forever client build
(product wowf), as wago.tools serves them (https://wago.tools/db2/SkillLineAbility,
https://wago.tools/db2/TradeSkillCategory, "Download CSV" for that build).
wago.tools is a third-party mirror and is not affiliated with Blizzard.

What counts as a recipe of a profession: a SkillLineAbility row of that
skill line (the professions of Recipes.CRAFTS) with a TradeSkillCategoryID,
i.e. a line of the profession window. Rows without a category (the
profession's rank spells, Disenchant, Find Minerals...) are not recipes.
Rows whose category is a ROOT category of its own (ParentTradeSkillCategoryID
0: the client's "SEASON OF DISCOVERY" groups) are left out of the list: they
are Season of Discovery data the Forever client still carries; if Forever
players turn out to know them, they go out as "outside the list" IDs until a
later list version appends them.

Order: the first version is sorted by spell ID. The order of a published
version never changes. With --prev, every ID already in the old file keeps
its place (even when the new client no longer has it) and new IDs are added
at the END of their profession, sorted; that needs a higher --lv, and the
count of every older version stays in the file (n[lv]) so a newer client
can read an older sender's bitmap. Standard library only.
"""
import argparse
import csv
import io
import re
import sys

# Recipes.CRAFTS (Recipes.lua), in this order in the file.
SKILLS = [164, 165, 197, 202, 171, 333, 185, 129, 186]
NAMES = {164: "Blacksmithing", 165: "Leatherworking", 197: "Tailoring", 202: "Engineering",
         171: "Alchemy", 333: "Enchanting", 185: "Cooking", 129: "First Aid", 186: "Mining (smelting)"}
PER_LINE = 10
BEGIN, END = "-- BEGIN DATA (scripts/build_recipe_list.py)", "-- END DATA"


def _int(v):
    try:
        return int(str(v).strip())
    except (TypeError, ValueError):
        return None


def _rows(text):
    return list(csv.DictReader(io.StringIO(text)))


def select(sla_text, tsc_text):
    """{skill: sorted spell IDs} from the two exports."""
    root = set()
    for r in _rows(tsc_text):
        if _int(r.get("ParentTradeSkillCategoryID")) == 0:
            root.add(_int(r.get("ID")))
    out = {s: set() for s in SKILLS}
    for r in _rows(sla_text):
        skill, spell, cat = _int(r.get("SkillLine")), _int(r.get("Spell")), _int(r.get("TradeSkillCategoryID"))
        if skill in out and spell and spell > 0 and cat and cat not in root:
            out[skill].add(spell)
    return {s: sorted(v) for s, v in out.items()}


def read_prev(text):
    """(lv, {skill: [ids]}, {lv: {skill: n}}) from an old RecipeListData.lua."""
    m = re.search(r"\blv\s*=\s*(\d+)", text)
    lv = int(m.group(1)) if m else None
    lists = {}
    for sm in re.finditer(r"\[(\d+)\]\s*=\s*\{([^{}]*)\}", text.split("lists = {", 1)[1] if "lists = {" in text else ""):
        body = re.sub(r"--[^\n]*", "", sm.group(2))
        lists[int(sm.group(1))] = [int(x) for x in re.findall(r"\d+", body)]
    counts = {}
    nm = re.search(r"\bn = \{(.*?)\n  \},", text, re.S)
    if nm:
        for vm in re.finditer(r"\[(\d+)\]\s*=\s*\{([^{}]*)\}", nm.group(1)):
            counts[int(vm.group(1))] = {int(k): int(v) for k, v in re.findall(r"\[(\d+)\]\s*=\s*(\d+)", vm.group(2))}
    return lv, lists, counts


def merge(prev_lists, fresh):
    """Old order kept, new IDs appended sorted. Returns (lists, added count)."""
    out, added = {}, 0
    for s in SKILLS:
        old = list(prev_lists.get(s, []))
        seen = set(old)
        new = sorted(i for i in fresh.get(s, []) if i not in seen)
        added += len(new)
        out[s] = old + new
    return out, added


def check(prev_lists, fresh):
    """GF-057-A: {skill: {"added": [...], "gone": [...], "moved": [(id, to_skill)]}} (only non-empty)."""
    home = {}
    for s in SKILLS:
        for i in fresh.get(s, []):
            home.setdefault(i, s)
    out = {}
    for s in SKILLS:
        old, new = set(prev_lists.get(s, [])), set(fresh.get(s, []))
        added = sorted(new - old)
        gone, moved = [], []
        for i in sorted(old - new):
            if i in home:
                moved.append((i, home[i]))
            else:
                gone.append(i)
        if added or gone or moved:
            out[s] = {"added": added, "gone": gone, "moved": moved}
    return out


def render(lists, lv, counts, build, source):
    total = sum(len(lists[s]) for s in SKILLS)
    lines = [
        BEGIN,
        "-- Forever client build %s, source: %s." % (build, source),
        "-- %d recipes; %s." % (total, ", ".join("%d %s %d" % (s, NAMES[s], len(lists[s])) for s in SKILLS)),
        "ns.RecipeListData = {",
        "  lv = %d," % lv,
        '  build = "%s",' % build,
        "  n = {",
    ]
    for v in sorted(counts):
        lines.append("    [%d] = { %s }," % (v, ", ".join("[%d] = %d" % (s, counts[v][s]) for s in SKILLS if s in counts[v])))
    lines += ["  },", "  lists = {"]
    for s in SKILLS:
        ids = lists[s]
        lines.append("    [%d] = { -- %s, %d" % (s, NAMES[s], len(ids)))
        for i in range(0, len(ids), PER_LINE):
            lines.append("      " + ", ".join(str(x) for x in ids[i:i + PER_LINE]) + ",")
        lines.append("    },")
    lines += ["  },", "}", END]
    return "\n".join(lines)


def build_file(template, block):
    """Put the data block between the markers of the hand-written file."""
    a, b = template.find(BEGIN), template.find(END)
    if a < 0 or b < a:
        raise SystemExit("markers not found in the target file")
    return template[:a] + block + template[b + len(END):]


def run(args):
    with open(args.sla, encoding="utf-8") as f:
        sla = f.read()
    with open(args.tsc, encoding="utf-8") as f:
        tsc = f.read()
    fresh = select(sla, tsc)
    if args.check:
        with open(args.check, encoding="utf-8") as f:
            _, prev_lists, _ = read_prev(f.read())
        report = check(prev_lists, fresh)
        for s in SKILLS:
            r = report.get(s)
            if r:
                print("%d %s: added %s; gone %s; moved %s" % (s, NAMES[s], r["added"], r["gone"],
                      ["%d->%d" % m for m in r["moved"]]))
        n = sum(len(r["added"]) for r in report.values())
        print("check: %d to add, %d gone, %d moved" % (n, sum(len(r["gone"]) for r in report.values()),
              sum(len(r["moved"]) for r in report.values())))
        return 1 if n else 0
    prev_lv, prev_lists, counts = None, {}, {}
    if args.prev:
        with open(args.prev, encoding="utf-8") as f:
            prev_lv, prev_lists, counts = read_prev(f.read())
    lists, added = merge(prev_lists, fresh)
    if prev_lists:
        if added == 0:
            lv = prev_lv
        elif args.lv <= (prev_lv or 0):
            raise SystemExit("%d new recipes: --lv must be higher than %s" % (added, prev_lv))
        else:
            lv = args.lv
    else:
        lv = args.lv
    counts = dict(counts)
    counts[lv] = {s: len(lists[s]) for s in SKILLS}
    block = render(lists, lv, counts, args.build, args.source)
    out = args.out or args.prev
    with open(out, encoding="utf-8") as f:
        template = f.read()
    with open(out, "w", encoding="utf-8", newline="\n") as f:
        f.write(build_file(template, block))
    print("lv %d, %d recipes, %d added" % (lv, sum(len(lists[s]) for s in SKILLS), added))


def selftest():
    tsc = "ID,Name_lang,ParentTradeSkillCategoryID\n1,Root,0\n2,Reagents,9\n"
    sla = ("ID,SkillLine,Spell,TradeSkillCategoryID\n1,164,30,2\n2,164,10,2\n3,164,20,0\n"
           "4,164,40,1\n5,999,50,2\n6,164,10,2\n7,129,5,2\n")
    got = select(sla, tsc)
    assert got[164] == [10, 30], got
    assert got[129] == [5]
    lists, added = merge({164: [30, 10]}, {164: [10, 30, 25, 12], 129: [5]})
    assert lists[164] == [30, 10, 12, 25] and lists[129] == [5] and added == 3, lists
    counts = {1: {164: 2, 129: 0}, 2: {164: 4, 129: 1}}
    full = {s: lists.get(s, []) for s in SKILLS}
    block = render(full, 2, {v: {s: c.get(s, 0) for s in SKILLS} for v, c in counts.items()}, "x", "test")
    lv, back, n = read_prev(block)
    assert lv == 2 and back[164] == [30, 10, 12, 25] and n[1][164] == 2 and n[2][129] == 1, (lv, back, n)
    assert build_file("a\n" + BEGIN + "\nold\n" + END + "\nb", "NEW") == "a\nNEW\nb"
    rep = check({164: [10, 30, 77], 165: [5]}, {164: [10, 30, 31], 165: [5, 77]})
    assert rep == {164: {"added": [31], "gone": [], "moved": [(77, 165)]},
                   165: {"added": [77], "gone": [], "moved": []}}, rep
    assert check({164: [1, 2]}, {164: [1]}) == {164: {"added": [], "gone": [2], "moved": []}}
    print("selftest ok")


def main(argv):
    p = argparse.ArgumentParser()
    p.add_argument("--sla")
    p.add_argument("--tsc")
    p.add_argument("--build")
    p.add_argument("--lv", type=int, default=1)
    p.add_argument("--prev")
    p.add_argument("--out")
    p.add_argument("--source", default="wago.tools DB2 CSV export (SkillLineAbility, TradeSkillCategory)")
    p.add_argument("--check")
    p.add_argument("--selftest", action="store_true")
    a = p.parse_args(argv)
    if a.selftest:
        return selftest()
    if a.check:
        if not (a.sla and a.tsc):
            p.error("--check needs --sla and --tsc")
        return run(a)
    if not (a.sla and a.tsc and a.build and (a.out or a.prev)):
        p.error("--sla, --tsc, --build and --out (or --prev) are needed")
    run(a)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]) or 0)
