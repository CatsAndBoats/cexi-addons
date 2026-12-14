# VanaRadio

The game's music as you like it, in a window opened with `/radio`.

- **Play any song.** All 220 of the game's songs, by the part of the game they came with, with a search box and
  favourites. A song plays wherever you go until it is stopped, over battles, mounts and zone changes (both can be left
  out in the settings). Next and previous, and after a song: loop it, go on in order, or randomise.
- **Last Played.** Under the favourites: the last 50 songs played, the latest first, each once. Songs the radio goes on to by
  itself count; the swaps' and the ones only listened to don't.
- **Playlists.** Your own, under those, to loop or shuffle (below).
- **Swaps.** A table: *Add swap* adds a row for the zone you are in. A click on its place changes it to another zone, a kind
  of place (towns, fields, dungeons, everywhere else), the silent ones of a kind, or every zone. Each row has a song for
  the day, the night, battle alone, battle in a party and mounts, *Server* where it's left alone. The Mog House, fishing
  and defeat are places too, with one song each, at the top of the table.
- **Music for silent zones.** About half the game's zones have none: a row for silent zones (or silent towns, fields...)
  gives them music without touching the zones that have their own.
- **The song dropdown** searches every song, and lists them by the part of the game they came with (and each Pivot
  folder's by its parts), with *Server*, *Silence* and *Surprise me* (a random favourite, another at each zone) at
  the top, then your *Playlists*: a playlist in a swap plays its songs shuffled, one at each zone-in and the next as
  each ends (never the same twice running). An empty one is the server's music; deleting a playlist sets the swaps
  that had it back to *Server*. Its play buttons let you listen first.
- **Now playing.** The song's name, its controls, and a bar to move along it. `/radio now` says why it is heard.
- **The server's special songs come through.** A battlefield's or an event's song is heard in place of your swaps until
  it ends (a switch in the settings). Cutscenes keep their own music.
- **Pivot folders.** Each folder in Pivot's root with music in it (`sound*\win\music\data\musicNNN.bgw`) is a group of its
  own, its songs under the part of the game they're of. They're played from where they are, switched on in Pivot or not, so
  the game's own song of the same number is still there to choose. They can be used in swaps as any other.
- **Your own music (the Custom page).** *Add Folder* (Windows' folder dialog; `/radio custom add <folder>` for a path) adds a folder of `.mp3`, `.ogg`, `.wav`,
  `.flac`, `.m4a`, `.wma` or the game's own `.bgw`, and the folders in it, listed as a tree. Its songs are songs like any
  other: played, listened to, starred, put in playlists, and chosen in the swaps (zones, battle, mounts...), each folder a
  group in the song dropdown and on the Songs page. *Rescan* looks at the folders again; *Remove* takes one out (its files
  stay where they are). Below.
- **Moving through a song.** The bar under the song's name has its time and length, and can be dragged. **Pause** stops
  the song where it is, leaving the game's music as it is; play goes on from there. **Stop** is back to the place's music.
- **Mini player.** Minimize, and only the song's name is left on the screen, with a small radio before it. A click opens the
  window again; Shift and a drag move it. Its icon, timer, shadow, alignment, font, size and colour are in the settings.
  It's remembered: the game starts with it again until you close the window.
- **Mouse, keys and controller**, the family's themes, sizes and opacity, kept per character.
- **Volume.** The slider at the top is the game's own Music Volume (Config > Gameplay), and the speaker mutes it. At 0 the
  window says so, as nothing would be heard. On a controller, the triggers.

Only you hear it, and nothing is sent to the server.

## Commands

`/vanaradio` works as well as `/radio`.

| | |
|---|---|
| `/radio` | The window on or off |
| `/radio play <name or number>` | A song wherever you go |
| `/radio pause` | Pauses the song, or goes on with it |
| `/radio stop` | Back to the music of the place, and your swaps |
| `/radio next`, `/radio prev` | The next song, the one before |
| `/radio repeat`, `order`, `shuffle` | After a song: loop, in order, randomise |
| `/radio mute` | No music, until `/radio stop` |
| `/radio on`, `/radio off` | Your choices, or the server's own music everywhere |
| `/radio zone <name or number>` | A swap row for the zone you are in, that song by day and night; `/radio zone clear` takes the row out |
| `/radio now` | What is playing, and why |
| `/radio volume` | Says every volume of Config > Gameplay |
| `/radio volume <0-100>` | The game's Music Volume |
| `/radio volume <slider> <0-100>` | Any of them: `music`, `effects`, `action`, `ambient`, `interface`, or `all` (Music and Sound Effects, which everything is under). `+5` and `-5` move it from where it is |
| `/radio volume mute` | Mutes the game, and the second time puts its volumes back as they were; `/radio volume music mute` for just the one |
| `/radio mini` | The mini player in place of the window, and back |
| `/radio scale <pct\|auto>` | The window's size, 60 to 250 |
| `/radio settings` | The settings |
| `/radio playlist [name]` | Plays a playlist; alone, lists them |
| `/radio custom add [folder]` | A folder of your own music (Windows' folder dialog with none given); `/radio custom rescan` looks at them again, `/radio custom` lists them |
| `/radio update` | Looks for a newer VanaRadio now; `off` / `on` switch the look at each start; `from <url>` / `from default` points it at a copy of `addons.json` (its `manifests` and `addons` folders beside it) for testing |

## Updating itself

A little after it loads, VanaRadio looks, in the background, for a newer VanaRadio in this repository (`addons.json`, then
`manifests/a_vanaradio.json`, plain files on raw.githubusercontent.com). The files a newer one changes come down, each is
checked against the manifest's size and hash, and once the window is shut VanaCore puts the new version in place and loads
it again. If it doesn't load, VanaCore puts the old one back and VanaRadio leaves that version alone until a newer one.
Settings > Updates has a *Check for updates* button and a switch for the look at each start; `/radio update off` is the
same. A VanaCore without `vana.addons.package_update_self` goes on with the VanaRadio it has.

A new version reaches players once it's on `main`: `addon.version` in `vanaradio.lua` and `launcher.v` in `addons.json`
raised (the same), and `python tools/addons_catalog.py build` run for the manifest.
`luajit tools/vanaradio_update_test.lua` runs the updater against stand-ins for GitHub.

## Playlists

Under *Favourites* and *Last Played* on the Songs page is *Playlists*. The + beside a song (and beside the star at the top) opens a dropdown
of your playlists: click one to put the song in it (or, when it's there already, take it out), or type a name and press
Enter, or click *New playlist*, to start one with that song. A playlist is a branch in the list on the left: the arrow
opens it on its songs (click one to play the playlist from there), the name shows it in the panel (*Play*, and *Delete*,
which asks *Sure?* with a second click), and the play button plays it. While a playlist is playing the loop and shuffle
button reads *Loop Song*, *Loop Playlist* and *Shuffle Playlist*; playing a song from anywhere else goes back to the
usual *Loop*, *In Order* and *Randomise*.

## Which song wins

1. The radio, where it is heard.
2. The server's special song, unless the settings say otherwise.
3. The closest swap row with a song in that column: the zone's, then its silent kind's (where the server has no music),
   its kind's, every silent zone's, every zone's.
4. The server's.

All of it only while VanaRadio is on (the power button).

## How it works

The game keeps eight songs (the zone by day and by night, battle alone and in a party, mount, defeat, Mog House, fishing)
and plays the one for what is going on. The server names five as you zone in (packet `0x00A`, words from `0x56`) and
changes one at a time with `0x05F` (slot, song). VanaRadio puts your choices into both as they reach the game.

A choice made in between is written where the game's own `0x05F` handler writes it, found by its code; the game compares
the song playing with that every frame and changes over by itself. Where that code isn't found (another FFXiMain.dll), a
`0x05F` is handed to the game instead, which waits for the server's next packet: up to a minute in a quiet place.

The volumes are the game's options 10 (Music) and 9 (Sound Effects), read and set with the two calls its Config menu uses,
and kept by the game. Action, Ambient and Interface Sounds are VanaCore's own sliders (`[client] sound.*` in `vanacore.ini`),
shares of Sound Effects: they need its extended game settings on (/vana, HUD > Main Menu: Config).
`luajit tools/vanaradio_volume_test.lua` runs the commands without the game.

A cutscene sets songs with no packet. Those are seen by reading the eight back: left alone during it, then taken as the
server's word.

The place in a song is the game's own (its music object: the position, the file's blocks and rate). Moving stops the song and
starts it again with the game's own calls, from the share of it the game keeps for that. A song that doesn't come round by
itself, of your choosing, is started again the same way.

A Pivot folder's song has a number of its own: the file's and 1024 for each folder before it. The game tells two songs apart
by the whole number and names the file by its low ten bits, so while it changes over to one, and only then, the first of the
folders it looks in is the pack's. Nothing is copied and Pivot's settings aren't touched. A `.bgw` with a `.wav` inside plays
too, as it does in the game.

Where one of those isn't found (another FFXiMain.dll), that part isn't offered: no Pivot groups, or a bar that doesn't move.
A song set while the game is between zones is heard once you are in.

## Your own music

The game plays only its own `.bgw` (or a `.wav` inside one), named `musicNNN.bgw`. So a folder of your own is numbered as a
Pivot folder is (from the same numbers: `packs.json`), and each of its songs, the first time it is used, is made into a
`musicNNN.bgw` in `settings\addons\vanaradio\tracks\<the folder's number>`, played from there as a Pivot folder's is:

- a `.bgw`, or a 16-bit stereo 44.1 kHz `.wav`, is copied;
- an `.mp3`, `.flac`, `.m4a`, `.wma` or any other `.wav` is made a 16-bit stereo 44.1 kHz `.wav` by Windows' own Media
  Foundation;
- an `.ogg` (Ogg Vorbis, which Windows doesn't read) by `vorbis.lua`, a Vorbis decoder in LuaJIT.

Only the songs used are made ready: played or listened to, and every one a swap, a playlist or the favourites has (as they're
chosen, and at each start). It's done a little each frame (4 ms), and kept. Until a swap's song is ready that swap is the
server's music, and a song played or listened to starts once it is ("Getting it ready" while it waits). A `.wav` is about ten
times an `.mp3`'s size: the Custom page says how much the made files take up, and *Clear Cache* deletes those of songs no
swap, playlist or favourite uses (each is made again when next played). A file changed since it was made is made again. A file Windows can't read says *Can't be played*.

A folder's songs keep their numbers (`custom.json`), so the swaps and playlists that have them still do after a rescan, and
after the folder is removed and added again. Up to 1023 songs a folder, eight folders deep.
`luajit tools/vanaradio_custom_test.lua` runs `custom.lua` and `vorbis.lua` against stand-ins for VanaCore (32-bit LuaJIT).

## Files

| | |
|---|---|
| `engine.lua` | The rules, with no game in them: `luajit tools/vanaradio_test.lua` runs them alone |
| `updater.lua`, `release.lua` | VanaRadio updating itself from this repository (above) |
| `player.lua`, `packs.lua` | The place in a song, where a song starts (files that share an id, too: `luajit tools/vanaradio_player_test.lua`), and the Pivot folders' songs |
| `custom.lua`, `vorbis.lua` | Your own folders of music, and Ogg Vorbis decoded (above) |
| `mini.lua` | The mini player |
| `songs.lua`, `zones.lua` | Titles, lengths, and the server's own songs by zone: `tools/make_vanaradio_data.py` |
| `ui.lua`, `gfx.lua`, `pad.lua` | The family's drawing kit, window and controls, and controller: `tools/make_ui.py` |
| `settings\addons\vanaradio\<Character>\settings.json` | Everything chosen |
| `settings\addons\vanaradio\update.json` | Updating itself: on or off, and a version not to try again, for every character |
| `settings\addons\vanaradio\packs.json` | Each Pivot folder's number, so a choice of its song stays that song |
| `settings\addons\vanaradio\custom.json` | Your own folders, their songs' numbers and lengths, and the folders open in the tree |
| `settings\addons\vanaradio\tracks\` | Your own songs made ready for the game |
| `settings\addons\vanaradio\session.json` | The server's songs as the addon was unloaded, for a reload in the middle of a zone |
