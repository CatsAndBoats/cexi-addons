# VanaCam

VanaCore's free camera as a photo studio, opened with `/photo` (or `/freecam`, or `/vanacam`). The camera leaves your
character and flies; a small window beside it has everything for the picture. It takes the place of VanaCore's own
`freecam` addon, and takes its sequences and keys over the first time it runs.

- **Camera.** Where it is, how fast it flies, *Floaty* (it glides to a stop) and its lag, and the field of view (with
  Use true zoom).
- **Orbit.** The camera circles your character or your target, looking at it: radius, height and turn, from where the
  camera is when it starts.
- **Guides.** A grid to frame by (thirds, golden, cross, diagonals) and a picture's shape (16:9, 21:9, 4:3, 1:1, 4:5,
  9:16) with the rest dimmed. They aren't in a clean shot.
- **Spots.** Where the camera is, kept by zone under a name; a click goes back.
- **Shutter.** The camera button, `/photo shot` or a key of your own takes VanaCore's screenshot with the interface out
  of the way (*Clean shot*), after a countdown if one is set. VanaCam's window is never in it.
- **Scene.** Any weather and any hour of the Vana'diel day, on your screen only, and a timelapse that runs the day
  through. Nameplates, far scenery and grass round the camera.
- **Look.** Looks (Vivid, Warm, Cool, Dusk, Faded, Noir, Dream, and your own, saved from the page as it is), depth of
  field (focus on your character, the centre, or a distance of your own), the colour grade, and the strengths of
  ambient occlusion, shadows, sun, reflections and bloom. All for the camera only: your own settings come back when it
  goes off.
- **Pose.** Any of your race's animations played on your character, on your screen only: play, pause, loop, a frame
  at a time, its speed, which way you face. Star a clip to play it again with one click.
- **Path.** The keyframe sequencer: fly somewhere, *Add key* (R), fly on, add another, *Play* (P). A timeline to drag
  keys and the playhead along, smooth curves or straight lines, ease in and out, loop, playback speed, *Zoom keys* (each
  key records the field of view, and the path zooms between them), and any number of named sequences.
- **Setup.** The family's themes, size and opacity, *Fade when idle* (the window fades while the pointer is off it), the
  shutter's timer, and the keys.

Nothing is sent to the server: the weather, the hour, the animations and the camera itself are on your screen only.

## Commands

| Command | What it does |
|---|---|
| `/photo` | The camera and its window, on or off |
| `/photo on`, `off` | The camera |
| `/photo window`, `open`, `close` | The window alone |
| `/photo shot [seconds]` | Takes a photo, after a countdown if one is given |
| `/photo key` | Records a key of the path where the camera is |
| `/photo play`, `stop`, `rewind` | The path |
| `/photo seq <number or name>` | Picks a sequence |
| `/photo weather <name, 0 to 19, or off>` | A weather on your screen only; alone, which it is and the names |
| `/photo time <hour, hh:mm, a word, or off>` | An hour held on your screen only |
| `/photo orbit [me, target, off]` | The camera circles |
| `/photo spot [name]` | Keeps where the camera is; `spot go <number or name>`, `spot list`, `spot delete <number>` |
| `/photo look <name or off>` | A look; alone, their names |
| `/photo grid <name>`, `/photo frame <name>` | The guides |
| `/photo scale <pct or auto>` | The window's size, 60 to 250 |
| `/photo help` | The list |

## Keys, while the camera is on

| Key | |
|---|---|
| W A S D | Fly |
| E or Space, Q or C | Up, down |
| Shift | Four times as fast |
| Drag (either mouse button), wheel | Look, speed |
| V | First person: hides your character |
| R, P | Record a key, play or stop the path (Setup names other keys, and one for the shutter) |
| Esc | The window again, once it is hidden |
| F11 | Hides the interface, the window too |

## Files

`vanacam.lua` the camera's lifecycle, the window and the commands; `views.lua` the pages; `gfx.lua` the controls;
`seq.lua` the paths; `fx.lua` the picture's settings and the looks; `tools.lua` Orbit, the spots, the guides, the shutter
and the timelapse; `weather.lua`, `daytime.lua`, `anim.lua` and `animdata.lua` the weather, the hour and the animations
(VanaCore's, from its `freecam` addon); `ui.lua` the family's kit (`tools/make_ui.py`).

Settings: `settings\addons\vanacam\settings.json` and `sequences.json`.

Needs a VanaCore with `vana.camera`. A VanaCore that still has its own `freecam` addon loads that at `/freecam`:
VanaCam unloads it and takes its place.
