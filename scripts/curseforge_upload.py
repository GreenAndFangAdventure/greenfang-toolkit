"""Upload a published GitHub Release's zip to CurseForge, byte for byte (GF-059-A).

The tag build (.github/workflows/release.yml) only makes a DRAFT GitHub
Release. After claude-pm has checked it and it is published, the manual
workflow .github/workflows/curseforge.yml downloads that release's zip and
SHA256SUMS.txt and runs this script. Nothing is packaged again.

    python scripts/curseforge_upload.py changelog --version 0.16.67 [--file CHANGELOG.md]
        Print the CHANGELOG section of one version (what CurseForge gets).

    python scripts/curseforge_upload.py check --zip Z --sums SHA256SUMS.txt --tag v0.16.67-beta1 [--allow-no-project-id]
        Offline checks: SHA256SUMS matches the zip, one GreenFangToolkit/ folder
        with its TOC, the tag is v<TOC Version>[-suffix], the zip's CHANGELOG.md
        has that version's section, the TOC has ## X-Curse-Project-ID.

    python scripts/curseforge_upload.py upload --zip Z --sums S --tag T [--release-type beta] [--dry-run]
        check, then CF_API_TOKEN (environment) must be set; the game version
        is looked up on CurseForge the way the BigWigs packager does it
        (Interface 16001 -> "1.60.1", type Forever); then the zip is sent with
        only that version's changelog. --dry-run stops before the upload.

Standard library only.
"""
import argparse
import hashlib
import json
import os
import re
import sys
import urllib.error
import urllib.request
import uuid
import zipfile

ADDON = "GreenFangToolkit"
CF_SITE = "https://wow.curseforge.com"
# gameVersionTypeID per game type, as in the BigWigs packager (release.sh, upload_curseforge).
CF_GAME_TYPE = {"retail": 517, "classic": 67408, "bcc": 73246, "wrath": 73713, "cata": 77522,
                "mists": 79434, "titan": 81212, "forever": 88568}
RELEASE_TYPES = ("alpha", "beta", "release")
TAG = re.compile(r"^v(\d+\.\d+\.\d+)(-[A-Za-z0-9.]+)?$")


def fail(msg):
    print("ERROR: " + msg, file=sys.stderr)
    sys.exit(1)


def changelog_section(text, version):
    """The '## <version>...' section up to the next '## ' heading, or None."""
    text = text.replace("\r\n", "\n")
    m = re.search(r"^##\s+%s\b.*?(?=^##\s|\Z)" % re.escape(version), text, re.M | re.S)
    return m.group(0).strip() + "\n" if m else None


def toc_fields(raw):
    out = {}
    for line in raw.decode("utf-8-sig").splitlines():
        m = re.match(r"##\s*([\w-]+):\s*(.*?)\s*$", line)
        if m:
            out[m.group(1)] = m.group(2)
    return out


def interface_to_type(n):
    """BigWigs packager toc_to_type (release.sh)."""
    s = str(n)
    if len(s) == 5:
        for prefix, kind in (("11", "classic"), ("16", "forever"), ("20", "bcc"), ("30", "wrath"),
                             ("40", "cata"), ("50", "mists"), ("380", "titan")):
            if s.startswith(prefix):
                return kind
    return "retail"


def interface_to_version(n):
    """16001 -> 1.60.1 (release.sh: major = all but the last 4 digits, then 2 + 2)."""
    s = str(int(n))
    return "%d.%d.%d" % (int(s[:-4]), int(s[-4:-2]), int(s[-2:]))


def check(zip_path, sums_path, tag, need_project_id=True):
    if not os.path.isfile(zip_path):
        fail("no zip: " + zip_path)
    if not os.path.isfile(sums_path):
        fail("no SHA256SUMS: " + sums_path)
    with open(zip_path, "rb") as f:
        data = f.read()
    digest = hashlib.sha256(data).hexdigest()
    name = os.path.basename(zip_path)
    listed = {}
    with open(sums_path, encoding="utf-8") as f:
        for line in f:
            parts = line.strip().split(None, 1)
            if len(parts) == 2:
                listed[parts[1].lstrip("*")] = parts[0].lower()
    if name not in listed:
        fail("%s is not listed in %s" % (name, os.path.basename(sums_path)))
    if listed[name] != digest:
        fail("sha256 of %s is %s, SHA256SUMS says %s" % (name, digest, listed[name]))

    with zipfile.ZipFile(zip_path) as z:
        names = [i.filename for i in z.infolist() if not i.is_dir()]
        roots = {n.split("/")[0] for n in names}
        if roots != {ADDON}:
            fail("zip must contain exactly one top folder %s/, found %s" % (ADDON, sorted(roots)))
        toc_name = "%s/%s.toc" % (ADDON, ADDON)
        if toc_name not in names:
            fail("zip has no " + toc_name)
        toc = toc_fields(z.read(toc_name))
        log_name = ADDON + "/CHANGELOG.md"
        if log_name not in names:
            fail("zip has no " + log_name)
        log_text = z.read(log_name).decode("utf-8-sig")

    version = toc.get("Version", "")
    m = TAG.match(tag or "")
    if not m:
        fail("tag must look like v1.2.3 or v1.2.3-beta1, got %r" % tag)
    if m.group(1) != version:
        fail("tag %s does not match the zip's TOC Version %s" % (tag, version))
    section = changelog_section(log_text, version)
    if not section:
        fail("the zip's CHANGELOG.md has no '## %s' section" % version)
    interface = toc.get("Interface", "")
    if not interface.isdigit():
        fail("the zip's TOC has no numeric ## Interface")
    project_id = toc.get("X-Curse-Project-ID", "")
    if need_project_id and not project_id.isdigit():
        fail("the zip's TOC has no '## X-Curse-Project-ID: <number>' (add it to "
             "addon/GreenFangToolkit/GreenFangToolkit.toc and make a new release)")
    print("ok: %s sha256 %s, version %s, interface %s, project %s, changelog %d bytes"
          % (name, digest, version, interface, project_id or "-", len(section.encode("utf-8"))))
    return {"zip": zip_path, "name": name, "sha256": digest, "version": version, "tag": tag,
            "interface": int(interface), "projectId": project_id, "changelog": section}


def http(req):
    try:
        with urllib.request.urlopen(req, timeout=120) as r:
            return r.status, r.read()
    except urllib.error.HTTPError as e:
        return e.code, e.read()


def pick_version(versions, interface):
    """(the CurseForge game version to tag, warning or None), as the packager picks it."""
    gtype = interface_to_type(interface)
    type_id = CF_GAME_TYPE[gtype]
    wanted = interface_to_version(interface)
    mine = [v for v in versions if v.get("gameVersionTypeID") == type_id]
    exact = [v for v in mine if v.get("name") == wanted]
    if exact:
        return exact[0], gtype, None
    # Same fallback as the packager: the highest one below, else the highest one.
    pool = [v for v in mine if str(v.get("name")) < wanted] or mine
    if not pool:
        fail("CurseForge has no %s game version (type %d) for interface %d" % (gtype, type_id, interface))
    pick = max(pool, key=lambda v: v.get("id", 0))
    return pick, gtype, "no CurseForge game version %s (%s); using %s" % (wanted, gtype, pick.get("name"))


def version_key(name):
    """'1.60.10' -> (1, 60, 10), so versions compare as numbers, not as text."""
    return tuple(int(x) for x in re.findall(r"\d+", str(name)))


def pick_versions(versions, interface):
    """(every CurseForge game version to tag, game type, warning or None).

    The packager's pick for the TOC's Interface, plus every newer version of
    the same game type (Forever 1.60.1 -> 1.60.1, 1.60.2, ...): a file tagged
    with one patch only can be missed by players on the next one.
    """
    pick, gtype, warning = pick_version(versions, interface)
    floor = version_key(pick.get("name"))
    type_id = CF_GAME_TYPE[gtype]
    out = [v for v in versions if v.get("gameVersionTypeID") == type_id
           and version_key(v.get("name")) >= floor]
    out.sort(key=lambda v: version_key(v.get("name")))
    return out, gtype, warning


def game_version_ids(token, interface):
    req = urllib.request.Request(CF_SITE + "/api/game/wow/versions", headers={"x-api-token": token})
    status, body = http(req)
    if status != 200:
        fail("could not read CurseForge game versions (HTTP %s); is CF_API_TOKEN valid?" % status)
    versions = json.loads(body)
    picks, gtype, warning = pick_versions(versions, interface)
    if warning:
        print("WARNING: " + warning)
    every = sorted((v for v in versions if v.get("gameVersionTypeID") == CF_GAME_TYPE[gtype]),
                   key=lambda v: version_key(v.get("name")))
    print("CurseForge %s versions: %s" % (gtype, ", ".join(str(v.get("name")) for v in every)))
    names = ", ".join(str(v.get("name")) for v in picks)
    print("game versions: %s %s (ids %s)" % (gtype, names, ", ".join(str(v.get("id")) for v in picks)))
    return [v["id"] for v in picks], "%s %s" % (gtype, names)


def multipart(fields, file_field, file_name, file_bytes):
    boundary = "----gftk" + uuid.uuid4().hex
    out = []
    for k, v in fields.items():
        out.append(("--%s\r\nContent-Disposition: form-data; name=\"%s\"\r\n"
                    "Content-Type: application/json; charset=utf-8\r\n\r\n" % (boundary, k)).encode("utf-8"))
        out.append(v.encode("utf-8") + b"\r\n")
    out.append(("--%s\r\nContent-Disposition: form-data; name=\"%s\"; filename=\"%s\"\r\n"
                "Content-Type: application/zip\r\n\r\n" % (boundary, file_field, file_name)).encode("utf-8"))
    out.append(file_bytes + b"\r\n")
    out.append(("--%s--\r\n" % boundary).encode("utf-8"))
    return boundary, b"".join(out)


def upload(args):
    if args.release_type not in RELEASE_TYPES:
        fail("release type must be one of %s" % ", ".join(RELEASE_TYPES))
    token = os.environ.get("CF_API_TOKEN", "")
    if not token:
        fail("CF_API_TOKEN is not set (repo secret, made by the owner on CurseForge)")
    info = check(args.zip, args.sums, args.tag, need_project_id=True)
    gids, gname = game_version_ids(token, info["interface"])
    metadata = {
        "displayName": args.tag,
        "gameVersions": gids,
        "releaseType": args.release_type,
        "changelog": info["changelog"],
        "changelogType": "markdown",
    }
    if args.metadata_out:
        with open(args.metadata_out, "w", encoding="utf-8", newline="\n") as f:
            json.dump(dict(metadata, file=info["name"], sha256=info["sha256"], projectId=info["projectId"],
                           gameVersion=gname), f, ensure_ascii=False, indent=2)
            f.write("\n")
    print("upload %s to CurseForge project %s as %s (%s)"
          % (info["name"], info["projectId"], args.release_type, gname))
    if args.dry_run:
        print("dry run: nothing uploaded")
        return 0
    with open(info["zip"], "rb") as f:
        data = f.read()
    if hashlib.sha256(data).hexdigest() != info["sha256"]:
        fail("the zip changed after the check")
    boundary, body = multipart({"metadata": json.dumps(metadata, ensure_ascii=False)}, "file", info["name"], data)
    req = urllib.request.Request(
        "%s/api/projects/%s/upload-file" % (CF_SITE, info["projectId"]), data=body, method="POST",
        headers={"x-api-token": token, "Content-Type": "multipart/form-data; boundary=" + boundary})
    status, resp = http(req)
    text = resp.decode("utf-8", "replace")
    if status != 200:
        fail("CurseForge upload failed (HTTP %s): %s" % (status, text[:2000]))
    print("uploaded: " + text)
    return 0


def main():
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    c = sub.add_parser("changelog")
    c.add_argument("--version", required=True)
    c.add_argument("--file", default=os.path.join(os.path.dirname(__file__), "..", "CHANGELOG.md"))
    k = sub.add_parser("check")
    k.add_argument("--zip", required=True)
    k.add_argument("--sums", required=True)
    k.add_argument("--tag", required=True)
    k.add_argument("--allow-no-project-id", action="store_true")
    u = sub.add_parser("upload")
    u.add_argument("--zip", required=True)
    u.add_argument("--sums", required=True)
    u.add_argument("--tag", required=True)
    u.add_argument("--release-type", default="beta")
    u.add_argument("--dry-run", action="store_true")
    u.add_argument("--metadata-out")
    args = ap.parse_args()
    if args.cmd == "changelog":
        with open(args.file, encoding="utf-8-sig") as f:
            section = changelog_section(f.read(), args.version)
        if not section:
            fail("no '## %s' section in %s" % (args.version, args.file))
        sys.stdout.reconfigure(encoding="utf-8")
        sys.stdout.write(section)
        return 0
    if args.cmd == "check":
        check(args.zip, args.sums, args.tag, need_project_id=not args.allow_no_project_id)
        return 0
    return upload(args)


if __name__ == "__main__":
    sys.exit(main())
