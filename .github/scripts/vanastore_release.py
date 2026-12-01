"""Builds a VanaCore addon's self-update release (VanaStore's, or with --name, VanaRadio's), for .github/workflows/vanastore-release.yaml
and vanaradio-release.yaml.

    vanastore_release.py --out dist        writes dist/vanastore-<version>.vcaddon and dist/vanastore.json
    vanastore_release.py --version         prints the version addons/vanacore/vanastore/vanastore.lua says
    vanastore_release.py --name vanaradio ...   the same for VanaRadio: vanaradio-<version>.vcaddon, vanaradio.json, tag vanaradio-latest

VanaStore (addons/vanacore/vanastore) checks for a newer copy of itself as it loads: it reads vanastore.json from this
repository's rolling release (tag vanastore-latest), and when the version there is newer than its own it downloads the
package the file names, checks its size and SHA-256 against the file's, and hands it to VanaCore
(vana.addons.package_update_self), which puts it in place of VanaStore's folder at the next frame and loads it again.

The package is a VanaCore addon package (.vcaddon: VanaCore's tools/vcaddon/README.md): addon.json at the root, the
addon's files under vanastore/. Its files are checked as Publish to R2 checks them (publish_r2.check: the types addons
ship, sizes, names), and it's the same bytes for the same files (sorted, fixed dates), so a rebuild of an unchanged
VanaStore doesn't differ.

vanastore.json:
    { "name": "vanastore", "version": "0.3.1", "url": "<the package's download address>", "size": <bytes>,
      "sha256": "<hex>", "min_vanacore": "<or empty>", "commit": "<the commit it was built from>" }

Standard library only.
"""
import argparse
import hashlib
import json
import os
import re
import sys
import zipfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import publish_r2  # noqa: E402  (its file checks: what the launcher's build may hold, a package may too)

NAME = "vanastore"  # (set by --name: the addon this run builds)
TITLES = {"vanastore": "VanaStore", "vanaradio": "VanaRadio"}
REPOSITORY = os.environ.get("GITHUB_REPOSITORY", "CatsAndBoats/cexi-addons")
FIXED_DATE = (2020, 1, 1, 0, 0, 0)
VERSION_RE = re.compile(r"^\d+(\.\d+){1,3}$")


def tag_for(version):
    return f"{NAME}-v{version}"


def package_name(version):
    return f"{NAME}-{version}.vcaddon"


def header(folder):
    """addon.<key> = '<value>' lines near the top of the addon's Lua."""
    with open(os.path.join(folder, NAME + ".lua"), "rb") as f:
        text = f.read(64 * 1024).decode("utf-8", "replace")
    found = {}
    for m in re.finditer(r"""^[ \t]*addon\.(name|version|author|desc|link)[ \t]*=[ \t]*(['"])(.*?)\2""", text, re.M):
        found.setdefault(m.group(1), m.group(3))
    return found


def build(source, out, commit=""):
    folder = os.path.join(source, NAME)
    addon = publish_r2.Addon(NAME, folder)
    problems = publish_r2.check(addon)
    if problems:
        raise SystemExit(f"{TITLES.get(NAME, NAME)} can't be packaged:\n  " + "\n  ".join(problems))
    h = header(folder)
    version = h.get("version", "")
    if not VERSION_RE.match(version):
        raise SystemExit(f"{NAME}.lua's addon.version is {version!r}: it must be numbers and dots (0.3.1)")
    manifest = {
        "format": 1,
        "kind": "vanacore",
        "name": NAME,
        "version": version,
        "title": TITLES.get(NAME, NAME),
        "author": h.get("author", ""),
        "description": h.get("desc", ""),
        "homepage": h.get("link", ""),
    }
    os.makedirs(out, exist_ok=True)
    path = os.path.join(out, package_name(version))
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        def put(name, data):
            info = zipfile.ZipInfo(name, FIXED_DATE)
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = 0o644 << 16
            z.writestr(info, data)
        put("addon.json", json.dumps(manifest, indent=2) + "\n")
        for rel in sorted(addon.files, key=str.lower):
            with open(addon.files[rel], "rb") as f:
                put(NAME + "/" + rel.replace("\\", "/"), f.read())
    with open(path, "rb") as f:
        data = f.read()
    info = {
        "name": NAME,
        "version": version,
        "url": f"https://github.com/{REPOSITORY}/releases/download/{tag_for(version)}/{package_name(version)}",
        "size": len(data),
        "sha256": hashlib.sha256(data).hexdigest(),
        "min_vanacore": "",
        "commit": commit,
    }
    with open(os.path.join(out, NAME + ".json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(info, f, indent=2)
        f.write("\n")
    return info, path


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--out", help="the folder to write the package and vanastore.json to")
    ap.add_argument("--name", default="vanastore", choices=sorted(TITLES), help="the addon to build (default vanastore)")
    ap.add_argument("--version", action="store_true", help="print the addon's version and stop")
    ap.add_argument("--commit", default=os.environ.get("GITHUB_SHA", ""), help="the commit it's built from")
    ap.add_argument("--source", default=publish_r2.SOURCE, help="addons/vanacore (default: this repository's)")
    args = ap.parse_args(argv)
    global NAME
    NAME = args.name
    if args.version:
        print(header(os.path.join(args.source, NAME)).get("version", ""))
        return 0
    if not args.out:
        ap.error("--out or --version")
    info, path = build(args.source, args.out, args.commit)
    print(f"{os.path.basename(path)}: {info['size']:,} bytes, sha256 {info['sha256']}")
    out = os.environ.get("GITHUB_OUTPUT")
    if out:
        with open(out, "a", encoding="utf-8") as f:
            f.write(f"version={info['version']}\ntag={tag_for(info['version'])}\npackage={path}\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
