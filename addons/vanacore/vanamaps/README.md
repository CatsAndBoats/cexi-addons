# VanaMaps

The game's maps as a window you can use, for VanaCore. Drag the map, zoom with the wheel, open any zone's map from
anywhere, drop pins with notes, and share a pin in chat.

- **Every zone, every floor.** The zone browser lists each zone that has a map, grouped by region, with a search box.
  Floors have their own buttons; back and forward step through what you looked at; "Where am I?" comes back to you.
- **The map fills the window.** What is on the map sits on the picture: you, your party, your target, pins and
  zone lines. A zone's floors float down the map's right side, a button each; find me and zoom float at its bottom
  right, with the pointer's square and coordinates at its bottom left. On the minimap the floors hang over its top
  edge and the controls under its bottom edge, and both show only while the pointer is there. (Zoomed in, the grid's
  letters and numbers run along the edges, where the map's own have gone out of view.)
- **You are on it.** Your arrow with the way you face, your party and alliance members in the zone, and your target.
  The map follows you until you move it, and changes floor and zone with you.
- **On boats too.** On the ferries, the barge, the Manaclipper and the airships your arrow moves along the route drawn on
  the map as you travel, and faces the way you do. (The game itself has no place for you on those maps.)
- **Rides with a map of their own.** A zone file that is a ride can come with its map: a `.lua` and its picture in the
  `rides` folder. The map shows while that file is what the game has loaded, and your arrow follows the line drawn on it.
- **What's near you.** The monsters about you as dots, as the Minimap plugin draws them: red, orange once you or your
  party have claimed one, purple once someone else has; and, if you want them, NPCs (green) and other players (blue).
  Only what the game has about you and would let you target, nothing it hides. Point at a dot for its name. Settings >
  Main Viewer > On the Map turns each kind on or off and puts them on both maps or on one alone; Settings > Minimap >
  Near Me has the same switches. Each map's dots have a size and opacity of their own.
- **Mouse, keys and controller.** Drag to pan (a thrown map glides), wheel to zoom about the pointer, double-click to
  centre and zoom in, right-click for a menu. `M` opens and closes it while the chat line is closed (the key is a
  setting, and a controller button can open it too: press the button when the settings ask for a key; the game no
  longer gets that button). With a controller: left stick the pointer, right stick the map, triggers zoom, bumpers change floor,
  Confirm drops or opens a pin, Options goes to the lists, Cancel backs out.
- **Ways into the next zone.** A crystal over three lights marks each way out of a zone, where its doorway is. Click one and the
  neighbour's map opens, with a ring where you would come out; back takes you back. The crosshair button on the map
  finds you again from anywhere, and when you are off the edge of the view a small arrow at the edge points to you.
- **See-through while you move.** While your character moves, the map fades (to 40% unless you set otherwise) so the
  world shows through it, and your clicks and camera drags go through it to the game. It comes back as you stop. Your
  arrow, your party and your pins stay clear.
- **The minimap.** The map alone, with no window round it, following you. It comes up as your character enters the game
  (Settings > Minimap > Open on Game Start), and `Shift+M` (or `/vmap mini`) puts it away or brings it back. It stays up beside the window (Settings > Minimap can hide it while the window is open),
  each looking where it likes. The window's minimize button leaves just the minimap; the minimap's Maximize Map button
  opens the window on what it shows, as Open Main Viewer in its right-click menu does (Minimap Settings is under it).
  Its zoom is kept for each zone, and comes back as you zone or log in. Shift + drag moves it and Shift + wheel sizes it, and it stays where you put it. The
  controller is left to the game unless the window is open, so you can walk by it. Settings > Minimap has the rest, seen
  on the minimap itself as you set it: square, rounded or round; a line border, a glow and a drop
  shadow, each on its own switch (the line and the glow with their own colour, size and opacity);
  an edge that fades out, as far in as you like; a background in any colour, or none; your arrow's size and colour (the window's has its own);
  its size (100% is 614 pixels square, whatever your screen's) and opacity; north up, or turning with you or with the camera; N, or all of N, E, S and W, on its edge, in the font and size you pick (fonts in VanaCore's `fonts` folder are offered too), N in any colour;
  your position on it (off unless you want it): your square, in any of its four corners or the middle of an edge,
  in the font, size and colour you pick, on a background of any colour and opacity (its corners
  rounded, square or a pill, with as much room round the letters as you like) or none, kept clear of the compass letters and inside a round map, or moved out by its anchor offset as far as the very corner or side; its
  status bar and the zone's map buttons off, on hover or always, with the bar at its bottom, top, left or right; and a fade of its own while you move, off unless you
  want it.
- **No minimap, if you'd rather.** Settings > Minimap > Enable On-Screen Minimap off (or `/vmap mini disable`) and there is none:
  nothing opens it, the window has no minimize button, and its key and controller button are the game's again, free for
  another addon's minimap. The window is as it was. `/vmap mini enable` brings it back.
- **Teleport crystals.** Home Points and Telepoints, from CatsEyeXI's own server data, each named under the pointer.
  (Pso'Xja's isn't shown: it stands where the game has no map.)
- **The game's Map button.** With Settings > Override Map Menu Button on, Map in the game's main menu opens this window
  instead. Pick it again with the window open for the game's own map, where Wide Scan is.
- **A Home Point's teleport list.** With Settings > Override Home Point Map on, the list shows the Home Point under its
  cursor in a small window of the map alone, ringed and named, in place of the game's own. It has a place and a size of
  its own, the list keeps the keys and the controller, and it goes when the list closes.
- **Pins.** An icon (24), a colour (8), a title and a note, kept per character. They are listed and searchable, and
  each shows its grid square.
- **Sharing.** A pin goes to say, party, linkshell, shout or a tell as a line anyone can read:

      [Map: West Ronfaure G-10 "Orcish camp" #8S00EMTFGT5]

  A player with VanaMaps who sees it gets a card with **Open map**, and the pin is kept in their Shared list, where it
  can be saved as their own. It works on any server: it is chat text, not a packet.

## Commands

`/vmap` works as well as `/vanamaps`.

| | |
|---|---|
| `/vmap` | The map on or off |
| `/vmap mini` | The minimap on or off (`/vmap bare` works too) |
| `/vmap mini disable` | No minimap at all, its key free for the game; `/vmap mini enable` brings it back |
| `/vmap here` | The zone and floor you are in, centred on you |
| `/vmap zone <name or id>` | Any zone's map |
| `/vmap pin [title]` | A pin where you stand |
| `/vmap share [s\|p\|l\|l2\|sh\|t <name>]` | The selected pin, or where you stand, to that chat; with no channel the line is copied |
| `/vmap open <code or line>` | Opens a shared pin |
| `/vmap last` | Opens the pin shared with you most lately |
| `/vmap key <key>` | The key that opens the map, as `/bind` spells it: `m`, `^m` (Ctrl+M), `f9`; `none` for no key |
| `/vmap barekey <key>` | The same for the minimap (`+m` is Shift+M) |
| `/vmap scale <pct\|auto>` | The window's size |
| `/vmap settings` | Two tabs: Main Viewer (theme, size, opacity, map quality, what is drawn on the map, the key) and Minimap |
| `/vmap stats` | Maps known, textures held, and what a frame of the map costs |

## The maps

VanaMaps ships no maps. It reads them from your own game files:

1. the **XICombinedMaps** pack's 2048 pixel maps, then its 1024 pixel ones, when the launcher's Combined Maps is
   installed (`Ashita\polplugins\DATs\ffxi-maps`);
2. any other overlay the game itself reads its files through (VanaCore's `[pivot.order]`);
3. the game's own 512 pixel maps.

The map pack is the work of **RadialArcana** (FFXIAH), the **FFXI Remapster Project** (remapster.com) and **Moops'
Remapster Labeled**, gathered as XICombinedMaps. Thank them for how good the maps look.

Which map a zone and floor has, and where a position lands on it, come from the game's own map table, read from the
client as it runs, so the grid square VanaMaps names is the one `<pos>` gives. The table is found by the signature the
Ashita **Minimap** plugin by **atom0s** uses for it. The Ashita world map **UberMap** by **Seekey** was read for ideas
(nothing of it is used here).

The zone lines are at the middle of the box you walk into, from each zone's own file, as VanaCore's Zone Lines draws
them; the server's table says where each leads (`tools/make_vanamaps_exits.py` writes `exits.lua`). In a zone with
several maps, which map a doorway is on is the zone's collision's to say: `exits.lua` has it, and one that is missing is learnt the first time you
have the map open in that zone (`settings\addons\vanamaps\floors.json`). Nothing warps you: a zone line only
opens a map.

A large map gets a half-size and a quarter-size copy made in the background the first time it is shown small, so it
stays sharp at any window size; textures not shown lately are released.

## A keyboard that types straight into chat

On the game's full-keyboard layout any letter opens the chat line with that letter in it, and a bare `M` bind would
swallow the letter M. VanaMaps watches for that (four different letters each opening the chat line) and moves its keys
to `Ctrl+M` and `Ctrl+Shift+M`, once, telling you. A key you pick yourself in the settings is left alone.

## Links in chat addons

A chat addon that can make text clickable can open a pin by running `/vmap open` with the code or the whole bracketed
line: `/vmap open #8S00EMTFGT5`. VanaCore's own chat log has no clickable text, which is why a shared pin arrives as a
card and in the Shared list.

## Files

- Settings: `settings\addons\vanamaps\settings.json`
- Pins and the Shared list, per character: `settings\addons\vanamaps\<Character>\pins.json`
- `ui.lua`, `gfx.lua` and `pad.lua` are the shared kit, window and controls, and controller helper (`tools/make_ui.py` writes
  them); `controls.lua` is the map's own markers and buttons;
  `regions.lua` and `exits.lua` are written by `tools/make_vanamaps_regions.py` and `tools/make_vanamaps_exits.py` from
  the server's source.

## The code in a pin's line

Eleven characters of Crockford's base 32 (no I, L, O or U), 55 bits: version 2, zone 10, floor 8, x 11 and y 11 (the
map's own 512 units, in quarters), icon 5, colour 3, check 5. The words before it are for people; only the code is
read back.

## Monsters (on CatsEyeXI)

On CatsEyeXI the map has a **Monsters** tab beside Zones, Pins and Shared, and a card for the monster you target (it was
the Bestiary addon). Elsewhere neither is there: their data is CatsEyeXI's (catseyexi.com).

- **The zone's monsters.** Every monster of the zone the map shows: its sigil and level range in the `/check` colour at
  your level, its spawn points, and marks for aggressive, links, a camp (the venture and manaburn camps too) and how many
  drops. Filter by name, to the aggressive ones, the notorious monsters or those that drop something; sort by name or
  level. Pick one and its spawn areas are highlighted on the map, and its page opens in the pane at the window's right:
  its levels, how it behaves, the whole drop table with exact rates, what a thief can take, a notorious monster's pops.
  The pane's pull, on its left edge, folds it away (the window gives the room back) and opens it again.
- **Items.** The same box finds items too: from two letters on, the items with that in their name are listed under the
  monsters. Pick one and the pane shows every monster that drops it, where and how often; a dropper opens its zone's map
  at it, and a drop on a monster's page opens that item.
- **The card.** Target a monster and a card by the target window says what it is, its exact HP and drops; it goes while
  you fight, steps aside while the map is open, and can be docked into the screen's edge, where a small side tab opens it again
  (Side tab when closed, in its settings, hides the tab: `/bes open` opens the card then). Its map button opens the
  Monsters tab at it. `/bes` (or `/bestiary`) for its settings, `/bes help` for the rest; Settings > Monsters turns it
  off.

`/vmap monsters` opens the tab; `/bes book`, `/bes zone <name>` and `/bes item <name>` open it at a monster, a zone or an
item.
