"""
Reads addons.json for the Addon Updater.

addons.json is the catalogue of every addon and plugin the launcher can install (schema 2:
{"schema": 2, "addons": {id: entry}}). The updater publishes only the entries that carry an
"updater" block, to R2 for launchers that still download from there, and sees each of
them in the shape it always read:

    name, github, install, lua, commit, branch, path, native, self_update, vanacore

An "updater" block holds what only the R2 publisher uses:
    name          the addon's name in R2's records (launcher/addons_published.json)
    lua           the entry-point lua when it isn't <name>.lua
    pin           the commit the R2 publisher is pinned to (its "commit"). It is kept apart from
                  source.sha, which the launcher installs, so that moving the launcher's addon
                  never moves what R2 publishes without a code owner's approval
    native, self_update, vanacore   as before

An array in the old shape is passed through unchanged, so older revisions of addons.json (the
approval check reads them from git) keep working.
"""

from collections import OrderedDict


def is_catalog(doc):
    return isinstance(doc, dict) and isinstance(doc.get("addons"), dict)


def legacy_entry(entry_id, entry):
    """The entry as the updater reads it, or None when it isn't published to R2."""
    block = entry.get("updater")
    source = entry.get("source") or {}
    if not isinstance(block, dict) or not source.get("repo"):
        return None
    name = block.get("name") or entry_id
    out = OrderedDict()
    out["name"] = name
    out["github"] = f"https://github.com/{source['repo']}"
    out["install"] = entry.get("install") or name
    if block.get("lua"):
        out["lua"] = block["lua"]
    if source.get("track") == "branch" and source.get("ref"):
        out["branch"] = source["ref"]
    if source.get("path"):
        out["path"] = source["path"]
    for key in ("native", "self_update", "vanacore"):
        if block.get(key):
            out[key] = True
    out["commit"] = (block.get("pin") or "").strip()
    return out


def entries(doc):
    """The updater's entries of a parsed addons.json (the old array, or the catalogue)."""
    if is_catalog(doc):
        found = (legacy_entry(entry_id, entry) for entry_id, entry in doc["addons"].items())
        return [e for e in found if e is not None]
    return doc if isinstance(doc, list) else []
