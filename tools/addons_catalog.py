#!/usr/bin/env python3
"""The addon catalogue's manifests and timestamps (addons.json, manifests/<id>.json).

    addons_catalog.py build [--only id,id] [--force]   write the manifests and each addon's "updated"
    addons_catalog.py check [--base REF]               check them (what a pull request's check runs)

addons.json lists every addon and plugin the launcher installs from GitHub. For each one, manifests/<id>.json
says exactly which files it has, so the launcher can compare them with the player's copy and download only
what differs, with nothing else to keep track of:

    {"schema": 1, "id": ..., "sha": <commit, null for this repository's own>, "ref": ..., "base": <raw URL folder>,
     "asset": {name, url, sha256} (only for an addon released as a zip),
     "files": {"relative/path": {"h": <first 6 hex of SHA-1, the launcher's Utils.GetFileHash>, "s": <bytes>}}}

The files are the ones git stores (what raw.githubusercontent.com serves), not a working copy's: the index
for this repository's own addons, a fetch of exactly the pinned commit for the author's.

"updated" in addons.json is when the addon's files last changed (UTC, ISO 8601): an author's addon takes its
pinned commit's date; this repository's own takes the time `build` saw its files change.

"retired" lists Ashita addon folders the launcher's R2 build still carries but that are no longer wanted (HXUI, cam:
xicamera replaced it). The launcher never downloads them from R2 while it takes addons from here, and they are not offered.

"inc" says whether the launcher offers the addon (true, the default) or only knows about it (false): a player who adds
an addon with inc false by hand gets its name, author and description from "launcher", but it is never installed or updated.

"flags" can carry "no_retail": true for an addon that can't work on retail (it needs a private server's own packets, search
server or content). It can still be installed: VanaStore and the VanaCore App say so to a player on retail. Left out, false.

An entry can carry "exclude" (patterns of files left out, added to the catalogue's) and "allow" (patterns of files the
updater's rules refuse that have been reviewed and are shipped anyway: a .dll an addon needs, say). The check fails a pull
request that changes an addon's files without moving "updated" past the base's, so every change reaches players.

Own addons: stage the change first (`git add`), since `build` and `check` read the index.
"""
import argparse
import datetime
import fnmatch
import hashlib
import json
import os
import re
import subprocess
import sys
import tempfile
from collections import OrderedDict

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, ".github", "scripts", "addon_updater"))
import config  # noqa: E402  (the updater's file rules and hash length)

CATALOG = os.path.join(ROOT, "addons.json")
MANIFEST_DIR = os.path.join(ROOT, "manifests")
OWN_REPO = "CatsAndBoats/cexi-addons"
OWN_BRANCH = "main"
RAW = "https://raw.githubusercontent.com"
MAX_FILES = 10000  # the launcher fetches an addon released as a zip in one download, so this is only a sanity limit


class Problem(Exception):
    pass


# ---------------------------------------------------------------------------
# git
# ---------------------------------------------------------------------------

def git(cwd, *args, data=None, check=True):
    env = dict(os.environ, GIT_TERMINAL_PROMPT="0")
    p = subprocess.run(["git", *args], cwd=cwd, input=data, capture_output=True, env=env)
    if check and p.returncode != 0:
        raise Problem(f"git {' '.join(args[:3])} failed: {p.stderr.decode('utf-8', 'replace').strip()[:300]}")
    return p.stdout


def blobs(cwd, listing):
    """{path: bytes} of [(path, oid)], one `git cat-file --batch`."""
    if not listing:
        return {}
    out = git(cwd, "cat-file", "--batch", data="".join(f"{oid}\n" for _, oid in listing).encode())
    result, pos = {}, 0
    for path, _ in listing:
        end = out.index(b"\n", pos)
        _oid, kind, size = out[pos:end].decode().split()
        if kind != "blob":
            raise Problem(f"{path} is not a file in git")
        size = int(size)
        result[path] = out[end + 1:end + 1 + size]
        pos = end + 1 + size + 1
    return result


def list_index(path):
    """[(path, oid)] of the files under `path` in this repository's index."""
    out = git(ROOT, "ls-files", "-s", "-z", "--", path).split(b"\0")
    found = []
    for line in out:
        if not line:
            continue
        meta, name = line.decode("utf-8").split("\t", 1)
        mode, oid, _stage = meta.split()
        if mode == "160000" or mode == "120000":
            continue  # a submodule or a symlink is not a file the launcher can place
        found.append((name, oid))
    return found


def list_tree(work, sha, path):
    out = git(work, "ls-tree", "-r", "-z", sha, "--", path or ".").split(b"\0")
    found = []
    for line in out:
        if not line:
            continue
        meta, name = line.decode("utf-8").split("\t", 1)
        mode, kind, oid = meta.split()
        if kind != "blob" or mode == "120000":
            continue
        found.append((name, oid))
    return found


# ---------------------------------------------------------------------------
# The files an addon ships
# ---------------------------------------------------------------------------

def excluded(rel, patterns):
    base = rel.rsplit("/", 1)[-1]
    return any(fnmatch.fnmatch(rel, p) or fnmatch.fnmatch(base, p) for p in patterns)


def file_rules(entry, rel):
    """Why the updater's rules refuse this file for this entry, or ''."""
    segments = rel.split("/")
    if any(s.lower() in config.EXCLUDED_NAMES for s in segments):
        return "skip"
    if any(c in rel for c in config.URL_UNSAFE_CHARS):
        return f"{rel!r} has a character R2 and URLs can't carry"
    name = segments[-1]
    ext = os.path.splitext(name)[1].lower()
    if entry["launcher"].get("p") and ext == ".dll":
        return ""
    if ext:
        return "" if ext in config.ALLOWED_EXTENSIONS else f"{rel!r}: {ext} files aren't allowed in addons"
    return "" if name.lower() in config.ALLOWED_EXTENSIONLESS_NAMES else f"{rel!r}: no extension and not a known file"


def shape(entry, doc, listing, contents):
    """{rel: {"h", "s"}} for the files of an addon, after the exclude lists and the updater's file rules."""
    path = entry["source"].get("path") or ""
    patterns = list(doc.get("exclude", [])) + list(entry.get("exclude", []))
    single = len(listing) == 1 and listing[0][0] == path
    files, refused = {}, []
    for name, _oid in sorted(listing):
        rel = os.path.basename(name) if single else (name[len(path) + 1:] if path else name)
        if excluded(rel, patterns):
            continue
        if config.DROP_DOTFILES and any(s.startswith(".") for s in rel.split("/")):
            continue
        # "allow" lists files the updater's rules would refuse that a pull request has reviewed and accepted
        why = "" if excluded(rel, entry.get("allow", [])) else file_rules(entry, rel)
        if why == "skip":
            continue
        if why:
            refused.append(why)
            continue
        data = contents[name]
        files[rel] = OrderedDict(h=hashlib.sha1(data).hexdigest()[:config.HASH_LENGTH], s=len(data))
    if refused:
        raise Problem("; ".join(refused[:6]) + (f" (+{len(refused) - 6} more)" if len(refused) > 6 else ""))
    if not files:
        raise Problem(f"no files found at {path or '.'}")
    if len(files) > MAX_FILES:
        raise Problem(f"{len(files)} files is over the {MAX_FILES} file limit")
    return files


def utc(iso):
    t = datetime.datetime.fromisoformat(iso.replace("Z", "+00:00")).astimezone(datetime.timezone.utc)
    return t.strftime("%Y-%m-%dT%H:%M:%SZ")


def now():
    return datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def is_own(entry):
    return entry["source"]["repo"] == OWN_REPO


def own_files(entry, doc):
    path = entry["source"]["path"]
    listing = list_index(path)
    return shape(entry, doc, listing, blobs(ROOT, listing))


def base_url(entry):
    s = entry["source"]
    ref = OWN_BRANCH if is_own(entry) else s["sha"]
    path = (s.get("path") or "").strip("/")
    single = path.lower().endswith(".dll")
    folder = path.rsplit("/", 1)[0] if single and "/" in path else ("" if single else path)
    return f"{RAW}/{s['repo']}/{ref}/" + (folder + "/" if folder else "")


def asset_of(entry):
    """The release's zip for an addon released as one: {name, url, sha256}, from `gh`."""
    s = entry["source"]
    out = subprocess.run(
        ["gh", "release", "view", s["ref"], "-R", s["repo"], "--json", "assets"], capture_output=True, text=True
    )
    if out.returncode != 0:
        raise Problem(f"gh release view {s['ref']} failed: {out.stderr.strip()[:200]}")
    import re
    pattern = re.compile(s["asset"])
    hits = [a for a in json.loads(out.stdout)["assets"] if pattern.search(a["name"])]
    if len(hits) != 1:
        raise Problem(f"{len(hits)} release files match {s['asset']!r}")
    data = subprocess.run(
        ["gh", "release", "download", s["ref"], "-R", s["repo"], "-p", hits[0]["name"], "-O", "-"],
        capture_output=True,
    )
    if data.returncode != 0:
        raise Problem(f"downloading {hits[0]['name']} failed")
    return OrderedDict(name=hits[0]["name"], url=hits[0]["url"], sha256=hashlib.sha256(data.stdout).hexdigest()), data.stdout


def asset_files(entry, doc, zip_bytes):
    """The files of a released zip that hold the addon: its folder `path` at the zip's root."""
    import io
    import zipfile
    path = (entry["source"].get("path") or "").strip("/")
    z = zipfile.ZipFile(io.BytesIO(zip_bytes))
    names = [n for n in z.namelist() if not n.endswith("/") and n.startswith(path + "/")]
    return shape(entry, doc, [(n, n) for n in names], {n: z.read(n) for n in names})


def fetch_external(entry, doc):
    """(files, commit date, asset or None) of an author's addon at its pinned commit."""
    s = entry["source"]
    sha = s["sha"]
    if len(sha or "") != 40:
        raise Problem("source.sha is not a full commit hash")
    with tempfile.TemporaryDirectory(prefix="catalog-") as work:
        git(work, "init", "-q")
        git(work, "-c", "credential.helper=", "fetch", "-q", "--depth=1", "--no-tags",
            f"https://github.com/{s['repo']}.git", sha)
        if git(work, "rev-parse", "FETCH_HEAD").decode().strip() != sha:
            raise Problem(f"git did not return commit {sha[:12]}")
        date = utc(git(work, "show", "-s", "--format=%cI", sha).decode().strip())
        if s.get("asset"):
            asset, data = asset_of(entry)
            return asset_files(entry, doc, data), date, asset
        listing = list_tree(work, sha, (s.get("path") or "").strip("/"))
        return shape(entry, doc, listing, blobs(work, listing)), date, None


# ---------------------------------------------------------------------------
# catalogue + manifests
# ---------------------------------------------------------------------------

def load_catalog():
    with open(CATALOG, encoding="utf-8-sig") as f:
        return json.load(f, object_pairs_hook=OrderedDict)


def save_catalog(doc):
    with open(CATALOG, "w", encoding="utf-8", newline="\n") as f:
        f.write(json.dumps(doc, indent=2, ensure_ascii=False) + "\n")


def manifest_path(entry_id):
    return os.path.join(MANIFEST_DIR, f"{entry_id}.json")


def read_manifest(entry_id):
    try:
        with open(manifest_path(entry_id), encoding="utf-8") as f:
            return json.load(f, object_pairs_hook=OrderedDict)
    except OSError:
        return None


def write_manifest(entry_id, manifest):
    os.makedirs(MANIFEST_DIR, exist_ok=True)
    with open(manifest_path(entry_id), "w", encoding="utf-8", newline="\n") as f:
        f.write(json.dumps(manifest, indent=1, ensure_ascii=False) + "\n")


def make_manifest(entry_id, entry, files, asset):
    m = OrderedDict()
    m["schema"] = 1
    m["id"] = entry_id
    m["sha"] = entry["source"].get("sha")
    m["ref"] = entry["source"].get("ref")
    m["base"] = base_url(entry)
    if asset:
        m["asset"] = asset
    m["files"] = OrderedDict(sorted(files.items()))
    return m


def check_structure(doc):
    problems = []
    if doc.get("schema") != 2 or not isinstance(doc.get("addons"), dict):
        return ["addons.json is not the schema 2 catalogue ({'schema': 2, 'addons': {...}})"]
    retired = doc.get("retired", [])
    if not isinstance(retired, list) or not all(isinstance(r, str) and re.fullmatch(r"[A-Za-z0-9._-]+", r) for r in retired):
        problems.append("retired must be a list of Ashita addon folder names")
    else:
        installed = {e.get("install", "").lower() for e in doc["addons"].values() if "ashita" in e.get("targets", [])}
        for r in retired:
            if r.lower() in installed:
                problems.append(f"retired {r}: an addon of that name is still in the catalogue")
    seen = {}
    for entry_id, e in doc["addons"].items():
        where = f"{entry_id}"
        for key in ("launcher", "source", "install", "targets", "flags"):
            if key not in e:
                problems.append(f"{where}: no '{key}'")
        if "source" not in e or "launcher" not in e:
            continue
        s = e["source"]
        if not s.get("repo"):
            problems.append(f"{where}: source.repo is empty")
        if not is_own(e) and len(s.get("sha") or "") != 40:
            problems.append(f"{where}: an author's addon needs the full 40-character source.sha it is pinned to")
        if "inc" in e and not isinstance(e["inc"], bool):
            problems.append(f"{where}: inc must be true or false")
        if not isinstance(e.get("flags", {}).get("no_retail", False), bool):
            problems.append(f"{where}: flags.no_retail must be true or false")
        if e.get("manifest") != f"manifests/{entry_id}.json":
            problems.append(f"{where}: manifest should be manifests/{entry_id}.json")
        for target in e.get("targets", []):
            key = (e["install"].lower(), target)
            if key in seen:
                problems.append(f"{where}: installs to the same folder as {seen[key]} on {target}")
            seen[key] = entry_id
        u = e.get("updated")
        if u is not None:
            try:
                utc(u)
            except ValueError:
                problems.append(f"{where}: updated {u!r} is not an ISO 8601 time")
    return problems


def cmd_build(args):
    doc = load_catalog()
    only = {x.strip() for x in args.only.split(",")} if args.only else None
    failed = []
    for entry_id, entry in doc["addons"].items():
        if only and entry_id not in only:
            continue
        old = read_manifest(entry_id)
        try:
            if is_own(entry):
                files = own_files(entry, doc)
                asset = None
                changed = old is None or old.get("files") != json.loads(json.dumps(files))
                if entry.get("updated") is None and old is None:
                    log = git(ROOT, "log", "-1", "--format=%cI", "--", entry["source"]["path"]).decode().strip()
                    date = utc(log) if log else now()
                else:
                    date = now() if changed else entry["updated"]
            else:
                if (not args.force and old and old.get("sha") == entry["source"]["sha"] and entry.get("updated")
                        and old.get("ref") == entry["source"].get("ref")):
                    print(f"  same   {entry_id}")
                    continue
                files, date, asset = fetch_external(entry, doc)
        except Problem as e:
            failed.append((entry_id, str(e)))
            print(f"  FAIL   {entry_id}: {e}")
            continue
        m = make_manifest(entry_id, entry, files, asset)
        write_manifest(entry_id, m)
        entry["updated"] = date
        print(f"  built  {entry_id}: {len(files)} files, updated {date}")
    save_catalog(doc)
    if failed:
        print(f"\n{len(failed)} addon(s) failed:")
        for entry_id, why in failed:
            print(f"  {entry_id}: {why}")
        return 1
    return 0


def base_doc(ref):
    try:
        return json.loads(git(ROOT, "show", f"{ref}:addons.json"), object_pairs_hook=OrderedDict)
    except Problem:
        return None


def base_manifest(ref, entry_id):
    try:
        return json.loads(git(ROOT, "show", f"{ref}:manifests/{entry_id}.json"))
    except (Problem, ValueError):
        return None


def cmd_check(args):
    doc = load_catalog()
    problems = check_structure(doc)
    base = base_doc(args.base) if args.base else None
    if args.base and not (isinstance(base, dict) and isinstance(base.get("addons"), dict)):
        print(f"note: {args.base} has no addon catalogue yet, so there is nothing to compare 'updated' against")
        base = None
    for entry_id, entry in doc.get("addons", {}).items():
        m = read_manifest(entry_id)
        if m is None:
            problems.append(f"{entry_id}: manifests/{entry_id}.json is missing (run tools/addons_catalog.py build)")
            continue
        if m.get("id") != entry_id or m.get("sha") != entry["source"].get("sha") or m.get("ref") != entry["source"].get("ref"):
            problems.append(f"{entry_id}: its manifest is for another commit or release (run build)")
        if entry.get("updated") is None:
            problems.append(f"{entry_id}: no 'updated' (run build)")
        if is_own(entry):
            try:
                files = own_files(entry, doc)
            except Problem as e:
                problems.append(f"{entry_id}: {e}")
                continue
            if json.loads(json.dumps(files)) != m.get("files"):
                problems.append(f"{entry_id}: its files changed since its manifest was built (git add them, then run build)")
        if base is not None:
            prev = base_manifest(args.base, entry_id)
            prev_entry = base.get("addons", {}).get(entry_id)
            if prev and prev_entry and (prev.get("files") != m.get("files") or prev.get("sha") != m.get("sha")):
                was, now_ = prev_entry.get("updated"), entry.get("updated")
                if not now_ or (was and utc(now_) <= utc(was)):
                    problems.append(f"{entry_id}: its files changed but 'updated' ({now_}) is not after the base's ({was})")
    for p in problems:
        print(f"::error::{p}")
    print(f"{len(doc.get('addons', {}))} addon(s) checked, {len(problems)} problem(s)")
    return 1 if problems else 0


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    sub = ap.add_subparsers(dest="cmd", required=True)
    b = sub.add_parser("build")
    b.add_argument("--only")
    b.add_argument("--force", action="store_true", help="fetch an author's addon again even when its manifest is for the same commit")
    c = sub.add_parser("check")
    c.add_argument("--base", help="a git ref (origin/main): an addon whose files changed must have a later 'updated'")
    args = ap.parse_args()
    return {"build": cmd_build, "check": cmd_check}[args.cmd](args)


if __name__ == "__main__":
    sys.exit(main())
