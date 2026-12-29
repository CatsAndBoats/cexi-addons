#!/usr/bin/env python3
"""Tells ffxiprivateservers.com that addons were released, so their listings there are updated at once.

    notify_ffxips.py vanacam-v1.1.1 vanaradio-v1.3.2

Each argument is a release's tag, <addon folder>-v<version>. The site is sent the listing's slug and the API key
(FFXIPS_API_KEY), and fetches the release from GitHub itself: https://ffxiprivateservers.com/docs/webhook

The site must be set up for each listing, on its edit page there: the GitHub URL of this repository, and the tag prefix
<addon folder>-v. Without the prefix it takes the repository's "latest" release, which isn't the addon's.

GitHub's list of releases can be a minute old (it's cached for 60 seconds), so the site is told after SETTLE seconds, and
told again if it still sees nothing new.

The releases are out by the time this runs, so nothing here fails the run: whatever goes wrong is a warning on it.
"""

from __future__ import annotations

import http.client
import json
import os
import sys
import time
import urllib.error
import urllib.request

URL = "https://ffxiprivateservers.com/api/addons/github-trigger"
TRIES = 3  # of one call, while the site is down
SETTLE = 75  # seconds before the site is told, and before it's told again
ASKS = 3  # times a listing is asked to update while it's "unchanged"

# addon folder -> its listing, ffxiprivateservers.com/addons/<slug>. One that isn't here has no listing.
SLUGS = {
    "auctionhouse-vanacore": "auction-house",
    "clawmark-vanacore": "clawmarks",
    "vanacam": "vanacam",
    "vanaglow": "vanaglow",
    "vanamaps": "vanamaps",
    "vanaradio": "vanaradio",
    "vanasort": "vanasort",
}


def one_line(text: object) -> str:
    """The site's words, safe to print: on one line, so none of it can be read as a workflow command."""
    return " ".join(str(text).split())[:300]


def warn(text: str) -> None:
    print(f"::warning title=ffxiprivateservers.com::{text}")


def send(slug: str, key: str, url: str = URL, wait: float = 10) -> tuple[int, dict]:
    """(HTTP status, the answer). Tried again when the site can't be reached or has an error of its own (5xx)."""
    body = json.dumps({"slug": slug, "token": key}).encode()
    headers = {"Content-Type": "application/json", "Accept": "application/json", "User-Agent": "github-actions"}
    status, text = 0, ""
    for attempt in range(TRIES):
        if attempt:
            time.sleep(wait * attempt)
        try:
            with urllib.request.urlopen(urllib.request.Request(url, body, headers), timeout=120) as r:
                status, text = r.status, r.read().decode("utf-8", "replace")
        except urllib.error.HTTPError as e:
            status, text = e.code, e.read().decode("utf-8", "replace")
        except (OSError, http.client.HTTPException) as e:
            status, text = 0, json.dumps({"error": f"couldn't reach the site: {e}"})
        if 0 < status < 500:
            break
    try:
        answer = json.loads(text)
    except ValueError:
        answer = None
    return status, answer if isinstance(answer, dict) else {"error": text or "no answer"}


def notify(tag: str, key: str, url: str = URL, wait: float = 10) -> str:
    """"done", "unchanged" (the site saw nothing new) or "failed" (warned about)."""
    name = tag.rpartition("-v")[0]
    slug = SLUGS.get(name)
    if not slug:
        print(f"{name}: no listing on ffxiprivateservers.com (SLUGS in notify_ffxips.py), passed over")
        return "done"
    status, answer = send(slug, key, url, wait)
    if not 200 <= status < 300 or not answer.get("ok"):
        warn(f"{name}: listing {slug} not updated (HTTP {status}): {one_line(answer.get('error', answer))}")
        return "failed"
    state, note = one_line(answer.get("status")), one_line(answer.get("note") or "")
    if state == "unchanged":
        print(f"{name}: listing {slug} unchanged. {note}")
        return "done" if tag in note else "unchanged"
    if tag not in note:
        warn(f"{name}: listing {slug} may have taken another release than {tag}, check its tag prefix is {name}-v: "
             f"{state}. {note}")
        return "failed"
    print(f"{name}: listing {slug} {state}. {note}")
    return "done"


def notify_all(tags: list[str], key: str, url: str = URL, wait: float = 10, settle: float = SETTLE) -> list[str]:
    """Tells the site of each release, again for those it sees nothing new for. Returns the ones it never took."""
    left = list(tags)
    for _ in range(ASKS):
        if not left:
            break
        time.sleep(settle)
        left = [tag for tag in left if notify(tag, key, url, wait) == "unchanged"]
    for tag in left:
        name = tag.rpartition("-v")[0]
        warn(f"{name}: the site saw no new release after {ASKS} asks. Check listing {SLUGS[name]} has {tag}, "
             f"and that its tag prefix is {name}-v")
    return left


def main() -> int:
    key = os.environ.get("FFXIPS_API_KEY", "").strip()
    if not key:
        warn("FFXIPS_API_KEY isn't set, so no listing was updated")
        return 0
    notify_all(sys.argv[1:], key)
    return 0


if __name__ == "__main__":
    sys.exit(main())
