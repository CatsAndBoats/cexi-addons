"""Picks the day's featured addon for VanaStore and puts it on R2 as vanastore/featured.json.

Only addons the site has reviewed (trusted) and that have at least one picture are considered. Four lists of five
are made from them:

  new       the five most recently added
  updated   the five most recently updated
  popular   the five with the most downloads
  hidden    the five with the fewest downloads

One list is chosen by weight (new 30, updated 30, popular 20, hidden 20), and one addon from it at random. A list
that is empty is left out of the draw. The draw is seeded with the UTC date, so running again on the same day picks
the same addon.

VanaStore reads https://launcher.catseyexi.com/vanastore/featured.json and features the named addon on the front of
Browse; with no file, or one naming an addon that isn't in its catalog, isn't trusted or has no picture, it falls back to the site's
own featured addon.

  python vanastore_featured.py [--dry-run] [--date YYYY-MM-DD] [--catalog FILE]
"""

import argparse
import datetime
import json
import os
import random
import sys
import urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

CATALOG_URL = "https://ffxiprivateservers.com/api/addons"
KEY = "vanastore/featured.json"
TOP = 5
WEIGHTS = [("new", 30), ("updated", 30), ("popular", 20), ("hidden", 20)]


def fetch_catalog():
    req = urllib.request.Request(CATALOG_URL, headers={"User-Agent": "VanaStore-Featured/1.0", "Accept": "application/json"})
    with urllib.request.urlopen(req, timeout=60) as resp:
        return json.load(resp)


def has_picture(a):
    shots = a.get("screenshots")
    if not isinstance(shots, list):
        return False
    return any((isinstance(s, str) and s) or (isinstance(s, dict) and isinstance(s.get("url"), str) and s["url"]) for s in shots)


def lists_of(doc):
    addons = doc.get("addons") if isinstance(doc, dict) else None
    if not isinstance(addons, list):
        raise SystemExit("the catalog has no list of addons")
    trusted = [a for a in addons if isinstance(a, dict) and a.get("trusted") is True and a.get("slug") and has_picture(a)]

    def by(key, reverse):
        # (ties fall back to the slug, so the lists are the same however the site orders them)
        return sorted(trusted, key=lambda a: (key(a), a["slug"]), reverse=reverse)

    downloads = lambda a: a.get("downloads") if isinstance(a.get("downloads"), int) else 0
    return {
        "new": by(lambda a: a.get("createdAt") or "", True)[:TOP],
        "updated": by(lambda a: a.get("updatedAt") or "", True)[:TOP],
        "popular": by(downloads, True)[:TOP],
        "hidden": by(downloads, False)[:TOP],
    }, len(trusted)


def pick(lists, day):
    rng = random.Random("vanastore-featured-" + day)
    pool = [(name, weight) for name, weight in WEIGHTS if lists[name]]
    if not pool:
        return None, None
    category = rng.choices([n for n, _ in pool], weights=[w for _, w in pool], k=1)[0]
    return category, rng.choice(lists[category])


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--dry-run", action="store_true", help="print the pick and write nothing")
    ap.add_argument("--date", help="the UTC day to pick for (default today)")
    ap.add_argument("--catalog", help="a saved copy of the catalog instead of the site's")
    args = ap.parse_args(argv)

    day = args.date or datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d")
    if args.catalog:
        with open(args.catalog, encoding="utf-8") as f:
            doc = json.load(f)
    else:
        doc = fetch_catalog()
    lists, count = lists_of(doc)
    for name, _ in WEIGHTS:
        print(f"{name:8} " + ", ".join(a["slug"] for a in lists[name]))
    category, addon = pick(lists, day)
    if addon is None:
        print("no trusted addons: nothing featured")
        return 1
    out = {
        "schema": 1,
        "date": day,
        "slug": addon["slug"],
        "category": category,
        "generatedAt": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    }
    print(f"{day}: {addon['slug']} ({category}, from {count} trusted)")
    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary:
        with open(summary, "a", encoding="utf-8") as f:
            f.write(f"Featured on {day}: **{addon.get('name') or addon['slug']}** ({category})\n")
    if args.dry_run:
        print(json.dumps(out, indent=2))
        return 0

    import publish_r2 as P
    cfg = P.config_from_env()
    P.R2(cfg).put(KEY, data=json.dumps(out, indent=2).encode("utf-8"), content_type="application/json")
    print(f"put {KEY}")
    # (VanaStore asks for it with ?d=<the day>, an address Cloudflare caches on its own: both are cleared)
    P.purge(cfg, [KEY, f"{KEY}?d={day}"])
    return 0


if __name__ == "__main__":
    sys.exit(main())
