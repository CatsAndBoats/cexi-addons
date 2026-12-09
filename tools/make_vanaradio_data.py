"""Writes VanaRadio's songs.lua and zones.lua.

    python tools/make_vanaradio_data.py --names <music.json> --game "<FINAL FANTASY XI>" --zones <zone_settings.sql>

songs.lua: every song file (sound*/win/music/data/musicNNN.bgw) of the game's folder (and of --overlay folders), its
title (xi-tools' mv/lists/music.json), the part of the game it came with, and its length, read from the file's header.
zones.lua: what kind of place each zone is and the songs the server gives it (LandSandBoat's sql/zone_settings.sql).
Nothing of the songs themselves is copied: titles, numbers and lengths only.
"""
import argparse, json, os, re, struct

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, 'addons', 'vanacore', 'vanaradio')
ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
ap.add_argument('--names', required=True)
ap.add_argument('--game', required=True)
ap.add_argument('--overlay', action='append', default=[], help='a DAT overlay folder, whose songs count too')
ap.add_argument('--zones', required=True)
args = ap.parse_args()

# (the game searches the folders in this order; the first file with the number is the one that plays)
FOLDERS = ['sound'] + ['sound%d' % n for n in range(2, 10)]
GROUP = {'sound2': 'zilart', 'sound3': 'promathia', 'sound4': 'urhgan', 'sound5': 'goddess', 'sound6': 'addons', 'sound9': 'adoulin'}


def seconds(path):
    """A .bgw's length from its header (xi-tools docs/audio/format.md), 0 when it isn't one"""
    with open(path, 'rb') as f:
        head = f.read(0x30)
    if len(head) < 0x30 or not head.startswith(b'BGMStream'):
        return 0
    fmt, size, _id, blocks, _loop, high, low = struct.unpack_from('<iiiiiii', head, 12)
    channels, block = head[0x2E], head[0x2F]
    rate = high + low
    if rate <= 0 or channels <= 0:
        return 0
    if fmt == 3:  # ATRAC3: 0xC0 bytes a channel for each 1024 samples
        return round((os.path.getsize(path) - 0x30) // (0xC0 * channels) * 1024 / rate)
    return round(blocks * block / rate)


names = {}
for key, title in json.load(open(args.names, encoding='utf-8'))['names'].items():
    names.setdefault(int(key.split('_')[1]), title.strip('"').strip())

songs = {}
for base in [args.game] + args.overlay:
    for folder in FOLDERS:
        where = os.path.join(base, folder, 'win', 'music', 'data')
        if not os.path.isdir(where):
            continue
        for file in os.listdir(where):
            m = re.match(r'music(\d+)\.bgw$', file, re.I)
            if not m or int(m[1]) in songs:
                continue
            n = int(m[1])
            title = names.get(n, '')
            if not title or title.startswith('NEW - '):
                title = 'Song %d' % n
            title = title.replace('Groto', 'Grotto').replace(' -Besieged-', ' (Besieged)').replace(' -Assault-', ' (Assault)')
            group = GROUP.get(folder) or ('original' if 101 <= n <= 254 else 'later')
            songs[n] = (title, group, seconds(os.path.join(where, file)))


def q(s):
    return "'" + s.replace('\\', '\\\\').replace("'", "\\'") + "'"


with open(os.path.join(OUT, 'songs.lua'), 'w', encoding='utf-8', newline='\n') as f:
    f.write("-- The game's songs: number -> { title, the part of the game it came with, seconds }. Written by\n"
            "-- tools/make_vanaradio_data.py; edit there.\nreturn {\n")
    for n in sorted(songs):
        title, group, length = songs[n]
        f.write('    [%d] = { %s, %s, %d },\n' % (n, q(title), q(group), length))
    f.write('}\n')

KIND = {0: 'other', 1: 'town', 2: 'field', 4: 'dungeon', 128: 'other', 256: 'other'}
text = open(args.zones, encoding='utf-8', errors='replace').read()
rows = re.findall(r"\((\d+),(\d+),'[^']*',\d+,'([^']*)',(\d+),(\d+),(\d+),(\d+),", text)
kept = 0
with open(os.path.join(OUT, 'zones.lua'), 'w', encoding='utf-8', newline='\n') as f:
    f.write("-- The zones: id -> { kind, name, day song, night song, battle alone, battle in a party } as the server's own table\n"
            "-- (sql/zone_settings.sql) has them, 0 for none. Written by tools/make_vanaradio_data.py; edit there.\nreturn {\n")
    for zone, kind, name, day, night, solo, party in rows:
        if name in ('unknown', 'none', 'GM_Home', 'Residential_Area') or name.isdigit():
            continue
        kept += 1
        f.write('    [%s] = { %s, %s, %s, %s, %s, %s },\n' % (zone, q(KIND.get(int(kind), 'other')), q(name.replace('_', ' ')), day, night, solo, party))
    f.write('}\n')
print(len(songs), 'songs;', kept, 'zones')
