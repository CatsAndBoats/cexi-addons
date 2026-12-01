# VanaRadio

The game's music as you like it, in a window opened with `/radio`.

- **Play any song.** All 220 of the game's songs, by the part of the game they came with, with a search box and
  favourites. A song plays wherever you go until it is stopped, over battles, mounts and zone changes (both can be left
  out in the settings). Next and previous, and after a song: the same again, the next, or any other.
- **Swap songs.** A song of your own for towns, fields, dungeons and everywhere else, for battles alone and in a party,
  and for your Mog House, fishing, chocobos, other mounts and defeat.
- **Music for silent zones.** About half the game's zones have none. Choose a song for all the silent towns, fields or
  dungeons at once, or zone by zone (with another for the night and for battles there).
- **A choice** can also be *Silence*, or *Surprise me*: one of your favourites, another at each zone. The picker's play
  buttons let you listen first.
- **Now playing.** What is heard, for what (the zone by day, a battle, a mount...) and why: the server's, your choice,
  the radio.
- **The server's special songs come through.** A battlefield's or an event's song is heard in place of your swaps until
  it ends (a switch in the settings). Cutscenes keep their own music.
- **Mouse, keys and controller**, the family's themes, sizes and opacity, kept per character.

Only you hear it, and nothing is sent to the server. How loud it is, is the game's own Music Volume.

## Commands

`/vanaradio` works as well as `/radio`.

| | |
|---|---|
| `/radio` | The window on or off |
| `/radio play <name or number>` | A song wherever you go |
| `/radio stop` | Back to the music of the place, and your swaps |
| `/radio next`, `/radio prev` | The next song, the one before |
| `/radio repeat`, `order`, `shuffle` | After a song: the same, the next, any other |
| `/radio mute` | No music, until `/radio stop` |
| `/radio on`, `/radio off` | Your choices, or the server's own music everywhere |
| `/radio zone <name or number>` | A song for the zone you are in; `/radio zone clear` takes it back |
| `/radio now` | What is playing, and why |
| `/radio scale <pct\|auto>` | The window's size, 60 to 250 |
| `/radio settings` | The settings |

## Which song wins

1. The radio, where it is heard.
2. The server's special song, unless the settings say otherwise.
3. The zone's own choice (at night its night song, if it has one).
4. The choice for that kind of place: one for zones with music, one for zones without.
5. The server's.

## How it works

The game keeps eight songs (the zone by day and by night, battle alone and in a party, mount, defeat, Mog House, fishing)
and plays the one for what is going on. The server names five as you zone in (packet `0x00A`, words from `0x56`) and
changes one at a time with `0x05F` (slot, song). VanaRadio puts your choices into both as they reach the game.

A choice made in between is written where the game's own `0x05F` handler writes it, found by its code; the game compares
the song playing with that every frame and changes over by itself. Where that code isn't found (another FFXiMain.dll), a
`0x05F` is handed to the game instead, which waits for the server's next packet: up to a minute in a quiet place.

A cutscene sets songs with no packet. Those are seen by reading the eight back: left alone during it, then taken as the
server's word.

Two limits: the game doesn't say when a song ends, so *the next* and *any other* go by its length; and a song set while
the game is between zones is heard once you are in.

## Files

| | |
|---|---|
| `engine.lua` | The rules, with no game in them: `luajit tools/vanaradio_test.lua` runs them alone |
| `songs.lua`, `zones.lua` | Titles, lengths, and the server's own songs by zone: `tools/make_vanaradio_data.py` |
| `ui.lua`, `pad.lua` | The family's drawing kit and controller: `tools/make_ui.py` |
| `settings\addons\vanaradio\<Character>\settings.json` | Everything chosen |
| `settings\addons\vanaradio\session.json` | The server's songs as the addon was unloaded, for a reload in the middle of a zone |
