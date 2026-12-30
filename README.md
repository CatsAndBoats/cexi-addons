<p align="center">
  <img src="logo.png" alt="CatsEyeXI addons">
</p>

# CatsEyeXI addons

The client addons made for the CatsEyeXI server, for Ashita and for VanaCore, each in its own folder laid out the way
the clients keep them, so a folder copies straight into place.

| Addon | For | Folder | Download | What it is |
|---|---|---|---|---|
| Party Finder 2.14 | Ashita | [`addons/ashita/partyfinder`](addons/ashita/partyfinder) | | LFG/LFM listings, Duty Roulette, Mission Help and Venture parties |
| Party Finder 2.2 | VanaCore | [`addons/vanacore/partyfinder-vanacore`](addons/vanacore/partyfinder-vanacore) | [releases](https://github.com/CatsAndBoats/cexi-addons/releases?q=partyfinder-vanacore&expanded=true) | The same finder rewritten for VanaCore's native API: glass cards, slots, themes, sound packs |
| Auction House 1.3 | VanaCore | [`addons/vanacore/auctionhouse-vanacore`](addons/vanacore/auctionhouse-vanacore) | [releases](https://github.com/CatsAndBoats/cexi-addons/releases?q=auctionhouse-vanacore&expanded=true) | The auction house as its own window: stock, sale history and graphs, watch list, selling, sold notices |
| Clawmark 1.1 | VanaCore | [`addons/vanacore/clawmark-vanacore`](addons/vanacore/clawmark-vanacore) | [releases](https://github.com/CatsAndBoats/cexi-addons/releases?q=clawmark-vanacore&expanded=true) | Raid-style marks over targets, shared with your party and alliance; folds into an assist bar |
| VanaMaps 1.3 | VanaCore | [`addons/vanacore/vanamaps`](addons/vanacore/vanamaps) | [releases](https://github.com/CatsAndBoats/cexi-addons/releases?q=%22releases%2Fdownload%2Fvanamaps%22&expanded=true) | Every zone's map as a window: pan and zoom, you and your party on it, zone lines into neighbouring zones, teleport crystals, pins with notes shared in chat, and a minimap you can shape, turn and fade; on CatsEyeXI, every zone's monsters with their spawn points and drops, who drops an item, and a card for the monster you target |
| VanaRadio 1.4 | VanaCore | [`addons/vanacore/vanaradio`](addons/vanacore/vanaradio) | [releases](https://github.com/CatsAndBoats/cexi-addons/releases?q=%22releases%2Fdownload%2Fvanaradio%22&expanded=true) | The game's music as you like it: any song, swaps for towns, fields, dungeons, battle and the rest, and music for the zones that have none |
| VanaCam 1.2 | VanaCore | [`addons/vanacore/vanacam`](addons/vanacore/vanacam) | [releases](https://github.com/CatsAndBoats/cexi-addons/releases?q=%22releases%2Fdownload%2Fvanacam%22&expanded=true) | The free camera as a photo studio (`/photo`, `/freecam`): lens, orbit, framing guides, weather, time and cloud speed, looks and depth of field, poses, a clean-shot shutter, and a sequencer for camera paths with the lens, sun, weather, time, focus and animation changing along them |
| VanaGlow 1.2 | VanaCore | [`addons/vanacore/vanaglow`](addons/vanacore/vanaglow) | [releases](https://github.com/CatsAndBoats/cexi-addons/releases?q=%22releases%2Fdownload%2Fvanaglow%22&expanded=true) | A glow on your weapons and armour (`/vanaglow`, `/glow`), fire, ice and other elements on them, weapon trails, light sabers, footprints and sparks when you hit, as presets to save, share and switch by what you're doing |
| VanaSort 1.1 | VanaCore | [`addons/vanacore/vanasort`](addons/vanacore/vanasort) | [releases](https://github.com/CatsAndBoats/cexi-addons/releases?q=%22releases%2Fdownload%2Fvanasort%22&expanded=true) | The game's own lists in your order (`/vanasort`, `/sort`): bags by type, slot, rarity or level with categories of your own, magic, trusts and abilities, and the main menu with the buttons you don't use hidden |
| VanaTemplates 0.1 | VanaCore | [`addons/vanacore/vanatemplates`](addons/vanacore/vanatemplates) | [releases](https://github.com/CatsAndBoats/cexi-addons/releases?q=%22releases%2Fdownload%2Fvanatemplates%22&expanded=true) | For addon makers: starting points for a UI of your own (`/vanatemplates`), with a main menu, macro bar and inventory, small examples to copy and a guide |

Each folder has its own README with what it does, its commands and how it talks to the server.

## Installing

- **Ashita:** copy `addons/ashita/partyfinder` to `Ashita\addons\` and `/addon load partyfinder`.
- **VanaCore:** copy a folder from `addons/vanacore/` to `Vanacore\addons\vanacore\` and `/addon load <folder name>`, for
  example `/addon load auctionhouse-vanacore`. Add the same line to `Vanacore\scripts\boot.txt` to load it at start.

Party Finder needs the server's Party Finder module (`party_finder` in the CatsEyeXI modules repo) and Clawmark
its `target_marks` module; the Auction House, VanaMaps, VanaRadio, VanaCam, VanaGlow and VanaSort run on any LandSandBoat server and need nothing server-side (VanaMaps' Monsters tab and card are CatsEyeXI's only: they read catseyexi.com, which lists the venture and manaburn camps once the modules' `dynamic_mob_spawns` is in).
VanaSort needs a VanaCore newer than 0.9.55 to sort the game's lists.
VanaGlow needs a VanaCore newer than 0.9.103; from 0.9.90 it has the glow on weapons alone.
VanaTemplates needs VanaCore 0.9.109 or newer. It's made to be changed, so the launcher doesn't offer or update it: get it from its release.
VanaMaps shows the XICombinedMaps pack's HD maps when the launcher's Combined Maps is installed, else the game's own.

## Addon packages (.vcaddon)

Each VanaCore addon is also released on its own as a `.vcaddon`, one file a player double-clicks (Windows), installs
with /vana > Addons > **Install from file**, or opens from a web page as `vanacore://install/<the file's address>`.

- **Releasing (by hand only):** bump `addon.version` in the addon's Lua, push, then **Actions → Release
  .vcaddon → Run workflow** and pick the addon (or *every new addon*). It's released as `<folder>-v<version>` (for
  example `vanamaps-v1.0.2`), with its `.vcaddon` and the `vanacore://` link in the notes; an addon whose version is
  released already is passed over. *force* replaces the package on a version that's out, *dry run* only says what it
  would do. A push never releases anything by itself. A new addon goes in the workflow's list too.
- **Download links:** one release per version and no "latest" one. The Download column above links each addon's releases,
  the newest at the top.
- **Nothing else is kept:** packages are built in the runner's temp folder and deleted once uploaded, no workflow
  artifact is uploaded, and the run's last step deletes every workflow artifact in the repo, from any workflow (a
  dry run only lists them). The releases are the only output.
- **Locally:** `python3 tools/vcaddon/pack.py addons/vanacore/<folder> -o <dir>` makes one; `--check <file>` says
  whether VanaCore would install it. `pack.py`, `test_pack.py` and the format's README are copies of the launcher's
  `conflux/tools/vcaddon/` (CatsAndBoats/launcher): change them there and copy them here.

## Publishing to the launcher

**Actions → Publish to R2 → Run workflow** puts the VanaCore addons into the launcher's VanaCore build, at
`Vanacore\addons\vanacore\<folder>`, so players get them with the build and the launcher keeps them current. Only the
files that changed go up. Tick *dry run* to see what would change first; *addons* narrows it to some folders, *tags*
picks the builds (only `vanacore` for now). The Ashita Party Finder isn't published from here.

- A file taken out of an addon is deleted from players' installs at the launcher's next check. A whole folder taken out
  of this repository stays in the build until it's removed from the Manager.
- A new addon folder also goes in the launcher's `DEPLOY_IGNORE` (`.github/scripts/push_build.py`, and the Manager's
  `deploy_ignore`), so a VanaCore release pushed with deletes leaves it alone.
- The workflow needs the launcher repository's R2 secrets: `R2_S3_ENDPOINT`, `R2_ACCESS_KEY_ID`,
  `R2_SECRET_ACCESS_KEY`, `R2_BUCKET`, and optionally `CLOUDFLARE_ZONE_ID` and `CLOUDFLARE_API_TOKEN` for the cache
  purge. The script is [`.github/scripts/publish_r2.py`](.github/scripts/publish_r2.py).

## Addon Updater

**Actions → Addon Updater** publishes the addons pinned in [`addons.json`](addons.json) (Ashita addons and plugins
from their authors' repositories, and the VanaCore native ones) to R2 from exactly the commit pinned. It runs on a push
to `main` that changes `addons.json`, or by hand (*force*, *only*, *dry run*). A new pin goes live only when a code
owner of `addons.json` (`.github/CODEOWNERS`) other than the pull request's author approved it. Moved here from
CatsAndBoats/launcher; how it works is in [`.github/scripts/addon_updater/README.md`](.github/scripts/addon_updater/README.md).

## The launcher's addon list

[`addons.json`](addons.json) lists every addon and plugin the launcher can install, and is where the launcher gets
them from: its launcher row (`launcher`), where its files come from (`source`: this repository or the author's own,
followed by release, branch or a pinned commit), its folder name (`install`), which client it's for (`targets`:
`ashita` or `vanacore`), its `flags` (plugin, auto-enabled on Windows / Steam Deck, locked, hidden on VanaCore, and
`no_retail`, below),
`exclude` and `allow` (files left out, and files the updater's rules would refuse that are shipped anyway),
`updated`, and `inc`: true (the default) for an addon the launcher offers, installs and updates; false for one it only
knows about, so a player who adds it by hand sees its name, author and description, but it is never installed or updated.
`retired` (top level) names Ashita addon folders that R2's build still carries but are gone from the launcher (`HXUI`, `cam`, which `xicamera` replaced): the launcher no longer downloads them. The Ashita addons and plugins kept here are in `legacy/ashita/` (Ashita 4.16; 4.30 isn't supported).

`"no_retail": true` in an addon's `flags` marks one that can't work on retail, because it needs a private server's own
packets, search server or content. It can still be installed: VanaStore and the VanaCore App show a player on retail
"This addon won't work on retail. Retail development is still a work in progress." Left out, it's false. It takes effect
once it's on `main`, with no new version of the addon.

[`manifests/<id>.json`](manifests) lists the files of each addon with a hash and size each (the launcher's file hash,
the first 6 hex digits of the SHA-1) and the URL folder they are fetched from, so the launcher compares them with
the player's copy and downloads only what differs. An author's addon is fetched at its pinned commit; this
repository's own from `main`.

**Changing an addon here, or a pin in `addons.json`, needs its manifest and `updated` moved too.** `git add` the
change, then:

```
python tools/addons_catalog.py build
```

and commit what it writes (`addons.json`, `manifests/`). An author's addon is fetched at its pinned commit and takes
that commit's date as `updated`; one of ours takes the time its files changed. The *Check the addon catalogue*
workflow fails a pull request that leaves a manifest behind, or changes an addon's files without a later `updated`
(`python tools/addons_catalog.py check --base origin/main` runs the same check). `source.sha` of an author's addon
is always a full 40-character commit: moving it is how an update reaches players.

The `updater` block on a few entries is only for the Addon Updater, which still publishes those to R2 for launchers
that haven't moved to GitHub: its `pin` is the commit R2 follows, apart from `source.sha`.

## Vetting an addon

Addons are checked against the [addon policy](https://catseyexi.com/addon-policy):

- `python tools/addon_vet/scan.py <addon folder>` prints the static scan.
- In Claude Code opened on this repository, ask it to vet an addon: it proposes a tier with the
  [`addon-policy`](.claude/skills/addon-policy) skill. `needs_staff` means a person has to look.
- `python tools/addon_vet/sync_policy.py` refreshes `tools/addon_vet/known_addons.json` from the policy page.

## Layout rules

- **A folder's name is its addon's name.** Clients load `addons\<folder>\<folder>.lua`, and the name is also what
  `/addon load` takes and where each character's settings are kept (`config\addons\<name>\`). Renaming a folder
  renames the addon, so players' settings and load lines would no longer find it.
- **Each addon folder stands alone.** Players install one folder at a time, so its fonts and images live inside it,
  even where two addons carry the same files.
- **Shared source lives in `tools/`.** [`tools/make_ui.py`](tools/make_ui.py) builds the drawing kit and themes of the
  Auction House and Clawmark (`<addon>/ui.lua`) from Party Finder's helpers (VanaMaps too), so they all look the same: change Party
  Finder, then run `python tools/make_ui.py` from anywhere. [`tools/gfx.lua`](tools/gfx.lua) is the standard for a
  Vana&lt;Addon&gt; window on top of it: the header and background, icons on their true middle, the dropdown with its search
  box, switches, pills, sliders, tabs, hints. VanaRadio, VanaCam, VanaMaps, VanaGlow and VanaSort have it as `gfx.lua`; change it in
  `tools/`, never in an addon, and run `make_ui.py`. What only one addon has goes in its own `controls.lua`. A new addon
  is added to the list in `make_ui.py`. VanaMaps' `regions.lua`, `exits.lua` and `crystals.lua` are
  written from the server's source by `tools/make_vanamaps_regions.py`, `tools/make_vanamaps_exits.py` and
  `tools/make_vanamaps_crystals.py`.

## History

The three addons came from separate lines, each kept here with its full history under its folder: the Ashita Party
Finder from PartyFinder's `main`, the VanaCore one from its `vanacore` branch, and the Auction House from its own
repository. `git log -- addons/<client>/<addon>` shows an addon's history.
