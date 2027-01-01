# VanaStore

The addons [ffxiprivateservers.com](https://ffxiprivateservers.com/addons) lists, in a window in the game.
Browse them, read about one, install it, update it, and switch it on or off without leaving the game.

- **Tabs.** Browse, Installed, Updates, Bundled and Downloads, as tabs under the header, with the search box on the
  header's line. Over a list, dropdowns pick the server (each one ffxiprivateservers.com lists: one shows the addons
  made for it and those for any server), the framework and the order, and two buttons beside them show the lists as
  cards or as a compact list. Each addon has a page of its own: its pictures as a banner (click for the next), its
  name and button on a bar under it, then its details beside its description. Lists and tables in the
  description are drawn as such.
- **Addons, Plugins, DAT Mods.** Four buttons over the lists pick what they show: All, Addons, Plugins or DAT Mods.
- **DAT mods.** Changed game files, such as a map, each with a page like an addon's: pictures, description and patch notes.
  Install puts one in `datmods\<id>\` in VanaCore's folder, never over the game's own files, and switches it on: you see it the
  next time you enter the area. Enable and Disable on it, or its switch in `/vana > Mods > DAT Mods`, turn it on and
  off. As the store loads, and every 15 minutes after, it
  reads the list (`datmods.json` in this repository) and compares the SHA-256 of what you have with the list's, on a thread
  of its own; a difference is an update, shown like an addon's. Nothing comes down until you press Update, and a
  download that doesn't match the list is deleted and leaves the file you had. With no answer there is no update.
- **Featured addon.** The top of Browse features one reviewed addon with a picture a day, picked from the newest, the latest
  updated, the most downloaded and the least downloaded (a daily job in this repository, `vanastore-featured.yaml`).
- **Downloads and order.** Every card shows how many times the addon has been downloaded from the site. The Sort
  dropdown at the top right orders a list: Recommended (reviewed addons first, then the ones made for your server, the
  store's front with its featured card), Most downloaded, Newest, Recently updated, or Name A–Z. Under a date order
  each card shows its date too. The choice is kept with the window's settings; Y steps through them on a controller.
- **Install and update.** One button. The file comes from the site, its SHA-256 is compared with the one the site's
  catalog gives before anything opens it, and VanaCore's own package installer does the rest. A file that doesn't
  match is deleted unopened, and the window says so. VanaCore works the checksum out itself where it can
  (`vana.fs.sha256`, on a thread of its own) and is handed the catalog's with the package, so the bytes it installs
  are the bytes that were checked (`vana.addons.package_sha256`). Without those the store
  has Windows work it out, five milliseconds of each frame: under a second for a 58 MB map, and the game stays smooth.
- **Reviewed, or not.** An addon ffxiprivateservers.com has reviewed carries a small shield by its name. One it
  hasn't is marked "Not reviewed" and can still be installed: the store asks first, in plain words, before anything is
  downloaded. Either way the file must be one the site hosts, with its checksum.
- **Every framework the site lists.** VanaCore, Ashita and Windower addons are all shown, each card saying which,
  and installed into VanaCore's own folder for each (`addons\vanacore`, `addons\ashita`, `addons\windower`) where this
  VanaCore takes their zips (`vana.addons.package_frameworks`); on one that doesn't, they have "View on FFXIPS" in
  place of Install. If a copy of an addon already sits under another framework's folder, the store says so and asks
  before it installs a second one. A package with an `addon.json` is a VanaCore addon whatever the site lists it as: it
  goes in `addons\vanacore`, and a copy the store had put in another folder moves out.
- **Plugins.** A plugin's package (a `plugin.json` at its root, VanaCore's format for an Ashita or Windower plugin)
  installs with one click once ffxiprivateservers.com has reviewed and approved that very file: VanaCore puts the DLL
  in `plugins\vanacore` (one whose `plugin.json` says `"kind": "vanacore"`), `plugins\ashita` or `plugins\windower` with
  its folder, and the store loads it now and at every start
  (`/plugin load <name> <host>`). Updates, the switch and taking over a copy put there by hand (VanaCore 0.9.55 and
  later) work as for addons. Any other native code, and any the site hasn't approved, is never installed from the
  store: its page on the site has the file.
- **Not for retail.** On retail, an addon that can't work there (Auction House, Clawmark) is marked "Not for retail" on its
  card, and its page says "This addon won't work on retail. Retail development is still a work in progress." It can still
  be installed, and a player on a private server sees none of this. Which ones: `no_retail` in the addon's `flags` in this
  repository's `addons.json`, asked for with the catalog and kept (`settings\addons\vanastore\no_retail.json`).
- **Taking over.** An addon the launcher installed, or one copied in by hand, can be handed to the store where
  VanaCore allows it: the store asks, replaces it with the site's package, and keeps it updated from then on.
- **On and off.** An installed addon has a switch: on loads it now and at every start, off unloads it and takes it
  out of `scripts\boot.txt`.
- **Bundled.** VanaCore's own addons (its window, key binds, the free camera, the loading screen, send key, the API
  explorer and its examples) have a list of their own, each with what it says of itself and a switch. They come and
  update with VanaCore and are never on the site: here they are only switched on and off. Key binds is always on.
- **Downloads.** Files VanaCore's own features use that aren't addons, such as Stone Relief's textures (/vana >
  Mods > Stone Relief), each with a Download button. They come from CatsEyeXI's R2 (a manifest naming each zip with
  its size and SHA-256) into VanaCore's folder (`textures\stone-relief`); each zip is checked against its SHA-256
  before it's kept, and only what changed comes down again. Turning Stone Relief on in /vana without its textures
  opens the store here (`/store downloads`). They show from the next game start.
- **Updating itself.** A while after it loads, the store looks for a newer VanaStore in this repository (`addons.json`,
  then `manifests/a_vanastore.json`, plain files on raw.githubusercontent.com). The files a newer one changes come down in
  the background, each is checked against the manifest's size and hash, and once the store's window is shut VanaCore puts
  the new version in place (the old folder kept in `backups\addons`) and loads it again: the chat log says `updated to
  <version>`. If the new one doesn't load, VanaCore puts the old one back and the store skips that version until a newer
  one. It needs a VanaCore with `vana.addons.package_update_self`; an older one goes on with the VanaStore it has.
  `/store update off` stops it.
- **What it leaves alone.** VanaCore's own addons; and it never lists itself, as it updates itself (above).
- **Mouse, keys and controller**, the same look, themes, window size and opacity settings as VanaMaps, VanaCam and the
  other Vana addons, kept per character.

## Commands

`/store` works as well as `/vanastore`.

| | |
|---|---|
| `/store` | The store on or off |
| `/store search <words>` | Opens it on a search |
| `/store sort <order>` | `recommended`, `downloads`, `newest`, `updated` or `name` |
| `/store scale <pct\|auto>` | The window's size, 60 to 250 |
| `/store list` / `/store cards` | Shows the lists as compact rows, or as cards |
| `/store settings` | Theme, size, opacity, controller, and the main menu's Addons button (under Config, opening the store) |
| `/store downloads` | The Downloads page (Stone Relief's textures) |
| `/store update` | Looks for a newer VanaStore now; `off` / `on` switch the look at each start; `from <url>` / `from default` points it at a copy of `addons.json` (its `manifests` and `addons` folders beside it) for testing |

## Files

| | |
|---|---|
| `settings\addons\vanastore\<Character>\settings.json` | The window's theme, size, opacity, place, order and list or cards |
| `settings\addons\vanastore\installed.json` | What the store installed, with each file's checksum |
| `settings\addons\vanastore\catalog.json` | The catalog as last fetched, for a start with no network |
| `settings\addons\vanastore\datmods.json` | The list of DAT mods as last fetched |
| `datmods\<id>\` | A DAT mod's files, laid out as in the game's folder, its picture, and `mod.json` with its name, author, version and checksums |
| `cache\vanastore\` | Pictures, and a download while it is checked |

## For developers

- `catalog.lua`'s header has the catalog's format, as the site serves it at `/api/addons`.
- `tools/vanastore_test_origin.py <folder>` stands in for the site's routes on 127.0.0.1; `/store origin
  http://127.0.0.1:8765` points the store at it and `/store origin default` puts it back. Only https origins, or http
  on this PC, are taken.
- `datmods.lua`'s header has the format of `datmods.json`. The files it names are on this repository's one "DAT Mods"
  release (tag `dat-mods`, never marked Latest). To update a mod: upload the new file there, then change its entry's
  `version`, `updated`, `notes`, and the file's `url`, `size` and `sha256`. A new file name for each version
  (`train-1.1.DAT`) means nobody gets a mismatch in between; take the old one down later. Its pictures are in
  `mods\` (`mods\moghouse\monorail\`); the first is the one in the list too, unless it has a `thumbnail`.
- `luajit tools/vanastore_test.lua` runs the store with no game.
- `ui.lua` and `pad.lua` are the family's, written by `tools/make_ui.py`: edit them there.
- Fonts: Inter and Rajdhani, each under the SIL Open Font License (`fonts\LICENSE-*.txt`).
