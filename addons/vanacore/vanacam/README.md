# VanaCam

VanaCore's free camera as a photo studio, opened with `/photo` (or `/freecam`, or `/vanacam`). The camera leaves your
character and flies; a small window beside it has everything for the picture. It takes the place of VanaCore's own
`freecam` addon, and takes its sequences and keys over the first time it runs.

The window has four tabs, Scene & Pose and Camera with tabs of their own, and its settings behind the gear by the X. The
power button goes back to your character and leaves the window open; the X closes both:

- **Sequencer.** Fly somewhere, press the Camera row's red **•KF** (or R), fly on, add another, *Play* (P). A timeline to
  drag keys and the playhead along, smooth curves or straight lines, ease in and out, loop, playback speed, and any number of named sequences.
  - **Scene tracks.** Under the camera's path on the timeline, a track each for the **lock-on**'s position, the
    **field of view**, the **shadows** (the sun placed by hand), the **weather** (with *Falling snow* and *Rain*), the **time** of day, **depth of field** and your
    character's **animation**. Set it on its own page, put the playhead where it should happen and press the row's **•KF**
    (or `/photo key weather` and so on): the key holds what is set now. The lock-on's position, the field of view, the sun,
    the hour and depth of field's strength and distance ease from key to key (the hour the short way round the clock); the
    weather, depth of field's focus and on/off are held until the next key. An animation key starts its clip at its time,
    so a key after it strings the next one on (an animation other than the one before loads its files first); a key
    set after *Stop* ends them. The last clip plays through once before the path ends, and a looping one runs on after it.
    Dragging the playhead shows the scene there, the clip posed at that frame. Click a key to select it (*Put it on now*,
    *Set to now*, *Delete*, and *Undo*, which puts deleted keys back one by one), drag it to retime it, double-click it to put it on; a track's name at the timeline's left
    switches it off without losing its keys. A sequence of scene keys alone leaves the camera to fly. An older sequence's
    *Zoom keys* become its field of view track.
  - **Commands.** The last row sends commands through chat. Press its **•KF** at the playhead, click the key and type a
    command (`/jump`, `!command`, anything you could type in chat). It is sent once each time the path plays past the key,
    and never as the playhead is dragged. Unlike the other tracks it isn't on your screen only: it's what you typed, sent.
  - **Zoom.** Ctrl or Alt and the wheel zooms the timeline about the pointer, and the bar under it scrolls it. The toolbar
    has *Zoom out*, *Zoom in* and *Reset zoom*, and *Only rows with keys*, which hides the empty rows (the Camera row stays).
  - **Sequence.** Pick one from the list, rename it, copy it (to change without losing the first), start a new one or
    delete it. Under it, how fast it plays. A sequence belongs to the zone it was made in: the list
    shows only this zone's. One from an older VanaCam shows in every zone till a key is recorded into it.
  - **Save scene.** The disk by the sequence (or Ctrl+S) keeps the Scene & Pose and Camera settings with it: the picture
    (depth of field, colour and look, effects, the sun, snow, rain, nameplates, far scenery and effects), the weather and the
    hour, your character's animation, the World and NPCs pages' switches, and the camera's speed, Floaty, lag, field of view,
    Orbit, guides and shutter. Picking the sequence with the camera on, or the camera coming on with it picked, puts
    them all back. Recorded NPCs stay the zone's: the sequence keeps only whether they're shown.
- **Scene & Pose.** What the world, your character and the picture look like, on your screen only.
  - **Weather and time.** Any weather and any hour of the Vana'diel day, and a timelapse that runs the day through.
    What is picked here wins over anything in /vana (its Weather preview, snow, rain, clouds and Time of Day), and shows as
    it's named in any zone; /vana's own come back when it ends.
    *Falling snow* makes snow fall whatever the weather, over /vana's snow settings (outdoors; it settles too with Direct3D
    12; a VanaCore up to 0.9.68 has none in rain, thunder, heat or dust). *Rain* makes it rain whatever the weather, or stops the rain in a rainy one. With either off, the game's own
    doesn't fall. *Cloud speed* holds the clouds still or sends them by up to ten times as fast; it shows VanaCore's own
    clouds (True Sky, DirectX 12), as the game's have no speed to set.
    *Sun* places by hand the sun the shadows are cast by: its direction and height, whatever the hour.
    *Save Current Weather & Time* keeps what's on your screen now, the zone's own weather and hour too, as a preset: with
    the falling snow, the rain, the sun placed by hand, and True Sky's clouds (how many, how big and how high; from the
    VanaCore after 0.9.69).
    Type a name first, or it's named for them ("Gloom, 18:40"). *Presets* shows one again in any zone, *None* goes back
    to the zone's own, and the bin deletes the one that's on. `/photo weather save [name]` saves one with the window shut.
  - **Character.** Any of your race's animations played on your character: play, pause, loop, the clip before or the next,
    a frame at a time, its speed, which way you face. Under *Clip*, a sequence is the whole animation with its effects
    and sounds (a weapon skill's is *main*, picked to begin with), a clip one motion of it. Star either to play it again with one click.
  - **World.** Nameplates, far scenery, far effects (fountains, lamps' flames and smoke played from ten times as far
    off), grass round the camera, and the interface hidden while a path plays.
  - **NPCs.** The server only sends the NPCs near your character, so a camera flown elsewhere finds the streets
    empty. Press *Record NPCs* and run past them: each NPC you pass is kept for that zone (its model, name, where it stood),
    the ones already round you too. With the camera on, it goes off while you record, so your character can run (the
    window, weather, hour and look stay); *Stop recording*, or `/photo`, brings it back where it was.
    While the camera is on, every NPC recorded for the zone is shown, with its name, as it was when you passed it, as far
    as the game draws characters (`/vana`, Graphics: the characters' draw distance), and taken off again when the camera
    goes off. Monsters, players, pets and trusts aren't recorded.
    *Drawn at once* is the most characters and NPCs drawn while the camera is on, nearest first: 50, where the game stops,
    to 500. More costs FPS. It needs the VanaCore after 0.9.71.
  - **Looks and colour.** Looks (Vivid, Warm, Cool, Dusk, Faded, Noir, Dream, and your own, saved from the
    grade, depth of field and effects as they are), and the colour grade. These three are for the camera only: your own
    settings come back when it goes off.
  - **Depth of field.** Focus on your character, the centre, or a distance of your own.
  - **Effects.** The strengths of ambient occlusion, shadows, sun, reflections, bloom and the height fog. With
    /vana's Effects off, what you turn on here shows by itself.
- **Camera.** The camera itself.
  - **Flight.** Where it is, how fast it flies, *Floaty* (it glides to a stop) and its lag, and the field of view (with
    Use true zoom).
  - **Orbit.** The camera circles your character or your target, looking at it: radius, height and turn, from where the
    camera is when it starts.
  - **Lock-on.** *Place* puts a marker where your character stands; *X*, *Y* and *Height* move it from there. While the
    sequence plays, or its playhead is dragged, the camera looks at the marker wherever the path's keys take it. Each key
    keeps its own rotation, for when Lock-on is off. A path that passes right over the marker swings round rather than
    snapping. The marker is seen through walls; with *Occlude* on, floors and walls hide the part of it behind them, so you
    can see when it's inside one. It isn't shown while a sequence plays or in a photo. It's saved with the sequence, so it
    belongs to its zone, and goes with an export or a copy.
    To have it move, record keys on the Sequencer's *Lock-on* row: put the playhead where you want one, move the marker,
    and press the row's **•KF**. It goes from key to key and the camera follows it. The camera needs a key of its own too.
  - **Guides.** A grid to frame by (thirds, golden, cross, diagonals) and a picture's shape (16:9, 21:9, 4:3, 1:1, 4:5,
    9:16) with the rest dimmed. They aren't in a clean shot.
  - **Spots.** Where the camera is, kept by zone under a name; a click goes back.
  - **Shutter.** The camera button, `/photo shot` or a key of your own takes VanaCore's screenshot with the interface out
    of the way (*Clean shot*), after a countdown if one is set. VanaCam's window is never in it.
- **Export / Import.** *Export Zone Sequences* (every sequence of this zone, in one file), *Export All Sequences*
  (every zone's) and *Import Sequences*; under them this zone's sequences, each with an *Export* button that writes it to
  a file of its own. Only sequences with keys are exported. Each export is a new file in
  `settings\addons\vanacam\exports` (named for the zone or the sequence, with (2), (3) and on rather than replacing one
  there), in `sequences.json`'s shape, each sequence with its zone's name. *Import Sequences* opens Windows' Open dialog
  in that folder for an exported file from anywhere (a `sequences.json` works too): each sequence goes to the zone it
  was made in, a name that zone has already gets a (2), and one that's here already, the same in every way, isn't added
  again. The first one for this zone is picked. The line at the bottom opens the exports folder.
- **Settings** (the gear).
  - **Window.** The family's themes, size and opacity, and *Fade when idle* (the window fades while the pointer is off it).
  - **Keys.** The keys that record, play and take a photo, and the ones that fly the camera.

Nothing is sent to the server but the commands you put on the Commands row: the weather, the hour, the animations and the camera itself are on your screen only.

## Commands

| Command | What it does |
|---|---|
| `/photo` | The camera and its window, on or off |
| `/photo on`, `off` | The camera |
| `/photo window`, `open`, `close` | The window alone |
| `/photo shot [seconds]` | Takes a photo, after a countdown if one is given |
| `/photo key` | Records a key of the path where the camera is |
| `/photo key <track>` | Records a key of a scene track from what is set now: `lock`, `fov`, `sun`, `weather`, `time`, `dof` or `anim`; `cmd` adds a Commands key |
| `/photo play`, `stop`, `rewind` | The path |
| `/photo seq <number or name>` | Picks a sequence |
| `/photo weather <name, 0 to 19, or off>` | A weather on your screen only; alone, which it is and the names |
| `/photo weather save [name]` | Keeps the weather and time on your screen now as a preset |
| `/photo time <hour, hh:mm, a word, or off>` | An hour held on your screen only |
| `/photo orbit [me, target, off]` | The camera circles |
| `/photo spot [name]` | Keeps where the camera is; `spot go <number or name>`, `spot list`, `spot delete <number>` |
| `/photo look <name or off>` | A look; alone, their names |
| `/photo npcs record`, `stop`, `clear`, `on`, `off` | Recorded NPCs: keeps the ones you pass, forgets this zone's, shows them with the camera or not |
| `/photo grid <name>`, `/photo frame <name>` | The guides |
| `/photo scale <pct or auto>` | The window's size, 60 to 250 |
| `/photo help` | The list |

## Keys, while the camera is on

| Key | |
|---|---|
| W A S D | Fly |
| E or Space, Q or C | Up, down |
| Shift | Four times as fast |
| Drag (either mouse button) or the arrow keys, wheel | Look, speed |
| Alt+Q, Alt+E | Roll left, right: it stops at level on its way past, let go and press again to go on (needs a VanaCore with the camera's roll). A path's keys and the spots keep it |
| V | First person: hides your character |
| R, P | Record a key, play or stop the path (other keys, and one for the shutter, are picked in the settings: click one and press the key) |
| Esc | The window again, once it is hidden |
| F11 | Hides the interface, the window too |

## Files

`vanacam.lua` the camera's lifecycle, the window and the commands; `views.lua` the pages; `gfx.lua` the Vana addons'
shared controls (`tools/gfx.lua`), `controls.lua` its own;
`seq.lua` the paths; `tracks.lua` their scene tracks; `cmdbox.lua` the box a command is typed in; `lockon.lua` the point a path looks at; `fx.lua` the picture's settings (the sun, the falling snow and the rain too)
and the looks; `tools.lua` Orbit, the spots, the weather presets, the guides, the shutter and the timelapse; `npcs.lua` the recorded NPCs; `scene.lua` a sequence's saved scene; `weather.lua`, `daytime.lua`, `anim.lua` and `animdata.lua` the weather, the hour and the animations
(VanaCore's, from its `freecam` addon); `ui.lua` the family's kit (`tools/make_ui.py`).

Settings: `settings\addons\vanacam\settings.json`, `sequences.json` (each sequence's scene tracks with it),
`npcs.json` (the recorded NPCs, by zone) and `exports\` (the Export / Import tab's files).

`luajit tools/vanacam_tracks_test.lua`, from the repository's root, runs the sequencer and its tracks with no game.

Needs a VanaCore with `vana.camera`. A VanaCore that still has its own `freecam` addon loads that at `/freecam`:
VanaCam unloads it and takes its place.
