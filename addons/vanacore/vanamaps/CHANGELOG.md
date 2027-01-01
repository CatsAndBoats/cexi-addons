# VanaMaps changes

## 1.6.7 (2027-01-01)

- **The minimap's dots have a size and opacity of their own.** Settings > Minimap > Near Me sets them, down to a quarter of
  the size, and the dark edge round a small dot is thinner. The Main Viewer's dots have an opacity too.
- **Monsters, NPCs and other players can be turned on or off from the minimap's page.** They were on the Main Viewer's
  alone. The switches are for both maps.

## 1.6.6 (2026-12-31)

- **A ride can bring its own map.** Put its two files in the `rides` folder and the map shows while you are on that ride,
  with your arrow following the line drawn on it.

## 1.6.5 (2026-12-31)

- **The minimap's status bar goes on any side.** Settings > Minimap > Status Bar Side puts it at the bottom, top, left or
  right.
- **The minimap reaches the screen's edge.** A status bar shown on hover no longer keeps an empty space under the map. With
  no room past the map, it comes up over the map's edge.

## 1.6.4 (2026-12-29)

- **Zone names show on a Japanese client.** They were question marks in the zone list, the window's title and everywhere
  else the map writes one. If the PC has no Japanese font, the names are in English.
- **Japanese zone names work in chat and commands:** `/vmap zone` finds a zone by its Japanese name, and the map's own chat
  lines show it. A shared pin's token has the zone's English name.

## 1.6.3 (2026-12-19)

- **The Bestiary Card's side tab has the card's background:** the same panel and colours, and the Opacity and Background
  sliders work on it too.
- **Side tab when closed** (the card's settings) shows or hides it. With it off, `/bes open` brings a closed card back.
- **The tab's level range is stacked like a % sign**, the lowest up on the left and the highest down on the right, and
  its icon (now without the HP ring), level and arrow are evenly spaced.
- **The tab says what a `/check` would** (EP, DC, EM, T...) over the level, where it said LV.

## 1.6.2 (2026-12-19)

- **The map works on boats.** On the ferries, the Phanauet Channel barge, the Manaclipper and the airships your arrow now
  moves along the route drawn on the map and faces the way you do, with your party and what's near you around you. It
  used to sit in the map's corner for the whole ride. The minimap and its grid square follow too.

## 1.6.1 (2026-12-17)

- **The minimap stays on the screen once its settings close.** The Minimap tab of the settings showed it even when it
  wasn't open, so Enable On-Screen Minimap looked on, and the minimap went as the window closed. The tab now opens it
  for real, and turning Enable On-Screen Minimap on opens it too. The Main Viewer tab shows it only if it's open.

## 1.6.0 (2026-12-16)

### Minimap

- **Layer buttons, on the map:** a zone's maps are small number pills centred on the minimap's top, under N (black at
  90%, no border, 3 px round the number, 2 px corners, 2 px apart). The map you stand on has a dot on the middle of its
  pill's bottom edge. They no longer take room over the minimap, so it can be dragged right up to the top of the screen.
  Past six maps it's still a drop-down.
- **A layer keeps its zoom and its place:** picking another layer no longer zooms back out to the whole map; each layer
  comes back where it was last looked at (while the game runs).
- **Right-click > Center Player** (minimap and Main Viewer): back on you, on your map and layer, following you again.
- **The lock is gone** (Center Player does its job); a minimap that was locked is let go once as it loads.
- **Your position's anchor offset:** a slider beside Where moves your square from where it was (0%) out to the very
  corner or side of the map's square (100%).
- **Shown while the settings are up**, on either tab, when it's enabled (Hide Minimap when viewing Main Map Viewer no
  longer puts it away while they are).

### Minimap settings

- **Enable On-Screen Minimap** (was Use the Minimap), with Shift + drag / Shift + wheel beside it; the two lines of help
  under it are gone.
- **THE MAP** now reads: Zone Layer Buttons, Status Bar (off, on hover or always, no help text), Rotation, Open on Game
  Start, Hide Minimap when viewing Main Map Viewer (was Hide it while the main viewer is open), Fade while moving (was
  Fade it while I move, moved here from its own section), Minimap Keybind (was The minimap, moved here, no help text).
- The AROUND THE MAP, WHILE YOU MOVE and KEY AND CONTROLLER sections are gone; a key row's buttons start after a long name.

### Bestiary card

- **Its settings window can be dragged** (it opens in the middle; it was held there).
- **Its title is Bestiary Settings**: no version, no "data from catseyexi.com".
- **Card size** changes the card alone (the settings window keeps the map's size), live as the slider moves, in 5% steps
  (`/bestiary scale` too).
- **Background**: a new slider for the card's background alone (0 to 100%), its title's gradient with it; Opacity, in 5%
  steps, still fades the whole card.
- Renamed: Enable Bestiary Card (Show it when you target a monster / A card for the monster you target), Hide during combat
  (Put it away while you fight), Drops shown (Drops at first, with a tip), Show Spawn Points (the map pin's tip),
  Minimize / Expand (Just the essentials / Show the drops).
- The Monsters pane's pull points out while it's folded and in while it's open.

### Shared with other addons

- **Dialogs can be dragged** (`dialog` in the drawing kit): centred as they open, then moved by their background and kept on
  the screen. Changed at its source, Party Finder (`partyfinder-vanacore.lua`, which `tools/make_ui.py` copies), and in
  the copies in VanaMaps and AuctionHouse (its buy, sell and cancel confirmation).
- **`G.glow` takes a strength** (`tools/gfx.lua`, copied to VanaMaps, VanaRadio, VanaCam and VanaSort); without one it's
  as before.
