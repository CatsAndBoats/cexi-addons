#!/usr/bin/env python3
"""Tells ffxiprivateservers.com that addons were released, so their listings there are updated at once.

    notify_ffxips.py vanacam-v1.1.1 vanaradio-v1.3.2

Each argument is a release's tag, <addon folder>-v<version>. The site is sent the listing's slug and the API key
(FFXIPS_API_KEY), and fetches the release from GitHub itself: https://ffxiprivateservers.com/docs/webhook

The site must be set up for each listing, on its edit page there: the GitHub URL of this repository, and the tag prefix
<addon folder>-v. Without the prefix it takes the repository's "latest" release, which isn't the addon's.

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
TRIES = 3

# addon folder -> its listing, ffxiprivateservers.com/addons/<slug>. One that isn't here has no listing.
SLUGS = {
    "auctionhouse-vanacore": "auction-house",
    "clawmark-vanacore": "clawmarks",
    "vanacam": "vanacam",
    "vanamaps": "vanamaps",
    "vanaradio": "vanaradio",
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


def notify(tag: str, key: str, url: str = URL, wait: float = 10) -> bool:
    name = tag.rpartition("-v")[0]
    slug = SLUGS.get(name)
    if not slug:
        print(f"{name}: no listing on ffxiprivateservers.com (SLUGS in notify_ffxips.py), passed over")
        return True
    status, answer = send(slug, key, url, wait)
    if not 200 <= status < 300 or not answer.get("ok"):
        warn(f"{name}: listing {slug} not updated (HTTP {status}): {one_line(answer.get('error', answer))}")
        return False
    state, note = one_line(answer.get("status")), one_line(answer.get("note") or "")
    if state != "unchanged" and tag not in note:
        warn(f"{name}: listing {slug} may have taken another release than {tag}, check its tag prefix is {name}-v: "
             f"{state}. {note}")
        return False
    if state == "unchanged":
        # Right if the site's own check got there first; wrong if its tag prefix isn't this addon's
        print(f"{name}: listing {slug} unchanged, the site says it has the latest release already. {note}")
        return True
    print(f"{name}: listing {slug} {state}. {note}")
    return True


def main() -> int:
    key = os.environ.get("FFXIPS_API_KEY", "").strip()
    if not key:
        warn("FFXIPS_API_KEY isn't set, so no listing was updated")
        return 0
    for tag in sys.argv[1:]:
        notify(tag, key)
    return 0


if __name__ == "__main__":
    sys.exit(main())
