#!/usr/bin/env python3
"""Generates addons\\vanacore\\vanacam\\animdata.lua: every race's animations by category, as the game's file ids.

The list is XI Model Viewer's (D:\\xi-model-viewer\\ui\\public\\lists\\characters.json: races[].actions, each a category, a
name and its DATs), turned into what VanaCam's Animation rows need to load them in game: the file id of each DAT (the
game loads by id: FTABLE.DAT's u16 at an id is dir * 128 + file, VTABLE.DAT's byte the ROM it is on) and, for each, the two
files that hold the clips' waist parts. A character's clip is three parts on three layers: lower body (name ending 0) and
upper body (1) in the file itself, the waist (2) in a companion file, one for each kind of body gear (the look's waist
type 1 or 2; with type 0 the game plays no waist part). Where the companions are follows the model viewer's rules
(ui\\js\\pclists.js):

- a weapon skill: the file id + the bank's slots, and + 2 * slots (two banks, 256 and 16 slots a race);
- a battle stance: the file number + the race's count of stances, and + 2 * the count;
- the rest (emotes, fishing, mining...): a run of N files is followed by its N type-1 companions and N type-2 ones, which
  the viewer lists as the action's motionPaths.

Each pairing is checked against the DATs themselves: a companion is kept only if it holds a waist clip (xxx2) of a clip the
file has (xxx0 or xxx1). A file with no clip but a sequence (type 0x07: the
animation in full, played with the race's own motions) is kept too. An action none of whose files holds either is left out.

    python tools\\make_vanacam_anims.py [--viewer D:\\xi-model-viewer] [--game "<FINAL FANTASY XI folder>"]
"""

import argparse
import json
import os
import re
import struct
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, '..', 'addons', 'vanacore', 'vanacam', 'animdata.lua')

# the viewer's race ids, in the game's race order (race id - 1); Tarutaru is races 5 and 6
RACES = ['HumeM', 'HumeF', 'ElvaanM', 'ElvaanF', 'Tarutaru', 'Tarutaru', 'Mithra', 'Galka']

# pclists.js: the battle stances' first file number (dir * 1000 + file) a race, and how many before their companions
MOTION_B_BASE = [32013, 36117, 41084, 46057, 51019, 51019, 56014, 60112]
MOTION_B_NUM = [9, 8, 10, 6, 6, 6, 9, 8]
MOTION_B2_BASE = [98055, 98086, 98117, 99020, 99055, 99055, 99086, 99117]
MOTION_B2_NUM = [1, 1, 1, 2, 1, 1, 1, 2]
# pclists.js: the weapon skill banks' first file id a race
WS_BANKS = [
    (256, [33227, 33995, 34763, 35531, 36299, 36299, 37067, 37835]),
    (16, [61451, 61499, 61547, 61595, 61643, 61643, 61691, 61739]),
]

# CharacterList.jsx BATTLE_STANCE_NAMES: a stance's weapons, by the race's own weapon animation type
STANCES = {
    'HumeM': {0: 'Axe / Club', 1: 'Sword', 2: 'Hand-to-Hand', 3: 'Dagger', 4: 'Great Sword', 5: 'Great Axe / Scythe / Staff',
              6: 'Great Katana', 7: 'Katana', 8: 'Polearm', 10: 'Unarmed'},
    'HumeF': {0: 'Sword / Club', 1: 'Axe / Club', 2: 'Dagger', 3: 'Hand-to-Hand', 4: 'Great Sword / Great Katana',
              5: 'Great Axe / Scythe / Staff', 6: 'Katana', 7: 'Polearm', 10: 'Unarmed'},
    'ElvaanM': {0: 'Hand-to-Hand', 1: 'Axe / Club', 2: 'Sword', 3: 'Katana', 4: 'Great Sword', 5: 'Scythe', 6: 'Great Katana',
                7: 'Great Axe / Staff', 8: 'Polearm', 9: 'Dagger', 10: 'Unarmed'},
    'ElvaanF': {0: 'Dagger / Sword / Axe / Club', 1: 'Hand-to-Hand', 2: 'Great Sword', 3: 'Polearm', 5: 'Katana',
                6: 'Great Axe / Scythe / Staff', 7: 'Great Katana', 10: 'Unarmed'},
    'Tarutaru': {0: 'Hand-to-Hand', 1: 'Dagger / Sword / Club', 2: 'Great Sword / Great Axe / Scythe / Great Katana', 3: 'Katana',
                 4: 'Axe / Club', 5: 'Polearm / Staff', 10: 'Unarmed'},
    'Mithra': {0: 'Sword', 1: 'Hand-to-Hand', 2: 'Axe / Club', 3: 'Katana', 4: 'Great Sword / Great Katana', 5: 'Great Axe',
               6: 'Polearm / Staff', 7: 'Scythe', 8: 'Dagger / Sword', 10: 'Unarmed'},
    'Galka': {0: 'Hand-to-Hand', 1: 'Dagger / Sword / Club', 2: 'Axe / Club', 3: 'Great Sword', 4: 'Katana', 5: 'Polearm / Staff',
              6: 'Great Axe', 7: 'Scythe', 8: 'Great Katana', 10: 'Unarmed'},
}

# the categories as the window lists them: these first, the rest A to Z, the unreleased weapon skills last
FIRST = ['General', 'Battle', 'Emote']
LAST = ['WS (Unreleased)']


class Files:
    """The game's file table: a DAT's path from its id and back."""

    def __init__(self, game):
        self.game = game
        self.path_of = {}  # id -> (rom, dir, file)
        self.ids_of = {}  # (rom, dir, file) -> [id]
        for rom in range(1, 10):
            folder = game if rom == 1 else os.path.join(game, 'ROM%d' % rom)
            suffix = '' if rom == 1 else str(rom)
            vt, ft = os.path.join(folder, 'VTABLE%s.DAT' % suffix), os.path.join(folder, 'FTABLE%s.DAT' % suffix)
            if not (os.path.isfile(vt) and os.path.isfile(ft)):
                continue
            v, f = open(vt, 'rb').read(), open(ft, 'rb').read()
            for i in range(min(len(v), len(f) // 2)):
                if v[i] == rom:
                    word = struct.unpack_from('<H', f, i * 2)[0]
                    key = (rom, word >> 7, word & 0x7F)
                    self.path_of[i] = key
                    self.ids_of.setdefault(key, []).append(i)
        self.clip_cache = {}
        self.sequence_cache = {}

    def disk(self, key):
        rom, d, f = key
        return os.path.join(self.game, 'ROM' if rom == 1 else 'ROM%d' % rom, str(d), '%d.DAT' % f)

    def clips(self, key):
        """The names of the motion clips (type 0x2B) in a DAT."""
        self.read(key)
        return self.clip_cache[key]

    def sequences(self, key):
        """The names of the sequences (type 0x07) in a DAT that do something."""
        self.read(key)
        return self.sequence_cache[key]

    def read(self, key):
        if key in self.clip_cache:
            return
        names, sequences = [], []
        try:
            data = open(self.disk(key), 'rb').read()
        except OSError:
            data = b''
        at = 0
        while at + 16 <= len(data):
            meta = struct.unpack_from('<I', data, at + 4)[0]
            size = ((meta >> 7) & 0x7FFFF) * 16
            if size == 0:
                break
            if meta & 0x7F == 0x2B:
                names.append(data[at:at + 4].decode('latin-1'))
            elif meta & 0x7F == 7 and size > 40 and data[at:at + 4] != b'dumm':  # (dumm: a placeholder)
                tag = at + struct.unpack_from('<I', data, at + 36)[0]
                while tag + 4 <= at + size:
                    word = struct.unpack_from('<I', data, tag)[0]
                    if word & 0xFF == 0 or word >> 8 & 0x1F == 0:
                        break
                    if word & 0xFF != 1:  # (1: where it starts)
                        sequences.append(data[at:at + 4].decode('latin-1'))
                        break
                    tag += (word >> 8 & 0x1F) * 4
            at += size
        self.clip_cache[key] = names
        self.sequence_cache[key] = sequences


def key_of(path):
    m = re.match(r'^ROM(\d*)[\\/](\d+)[\\/](\d+)\.DAT$', path, re.I)
    return (int(m.group(1) or 1), int(m.group(2)), int(m.group(3))) if m else None


def number(key):  # the model viewer's file number
    return key[1] * 1000 + key[2]


def from_number(rom, n):
    d, f = n // 1000, n % 1000
    if f > 127:
        d, f = d + 1, f - 128
    return (rom, d, f)


def linear(key):
    return key[1] * 128 + key[2]


def from_linear(rom, n):
    return (rom, n // 128, n % 128)


def stems(names, parts):
    return {n[:3] for n in names if len(n) == 4 and n[3] in parts}


def race_entries(race_index, viewer_race, files, log):
    rid = viewer_race['id']
    base = key_of(viewer_race['base'])
    loaded = {base, from_linear(base[0], linear(base) + 1), from_linear(base[0], linear(base) + 3),
              from_linear(base[0], linear(base) + 4)}

    actions = [dict(a) for a in viewer_race.get('actions', [])]
    # the battle stances by their own names, and the empty-hand one the viewer adds
    names = STANCES.get(rid, {})
    by_type = viewer_race.get('battleByType') or []
    for a in actions:
        m = re.match(r'^syn:btl(\d+)$', a['id'])
        if m and int(m.group(1)) in names:
            a['label'] = names[int(m.group(1))]
        elif a.get('label', '').startswith('Battle: '):
            a['label'] = a['label'][len('Battle: '):]
    if len(by_type) > 10 and by_type[10] and by_type[10] != by_type[0] and not any(a['id'] == 'syn:btl10' for a in actions):
        actions.append({'id': 'syn:btl10', 'label': names.get(10, 'Unarmed'), 'group': 'Battle', 'paths': [by_type[10]],
                        'motionPaths': []})

    # the companions the viewer lists: a run of N files, then N for waist type 1 and N for type 2
    listed = {}
    for a in actions:
        motion = [key_of(p) for p in a.get('motionPaths') or []]
        motion = [k for k in motion if k]
        if len(motion) < 2 or len(motion) % 2:
            continue
        n = len(motion) // 2
        first = linear(motion[0])
        if [linear(k) for k in motion] != list(range(first, first + 2 * n)):
            continue
        for i in range(n):
            listed[from_linear(motion[0][0], first - n + i)] = (motion[i], motion[n + i])

    def companions(key, fid):
        for slots, bodies in WS_BANKS:
            body = bodies[race_index]
            if fid is not None and body <= fid < body + slots:
                return (files.path_of.get(fid + slots), files.path_of.get(fid + 2 * slots), fid + slots, fid + 2 * slots)
        n = number(key)
        for b, count, span in ((MOTION_B_BASE[race_index], MOTION_B_NUM[race_index], MOTION_B_NUM[race_index]),
                               (MOTION_B2_BASE[race_index], MOTION_B2_NUM[race_index], max(MOTION_B2_NUM[race_index], 2))):
            if b <= n < b + span:
                return (from_number(key[0], n + count), from_number(key[0], n + 2 * count), None, None)
        if key in listed:
            return (listed[key][0], listed[key][1], None, None)
        return (None, None, None, None)

    def file_id(key):
        ids = files.ids_of.get(key) or []
        for slots, bodies in WS_BANKS:
            body = bodies[race_index]
            for i in ids:
                if body <= i < body + slots:
                    return i
        return min(ids) if ids else None

    groups = {}
    found = []
    for a in actions:
        group = a.get('group') or 'Other'
        if group == 'Basic':
            continue  # the race's own file: the window's Standard, always loaded
        if a.get('label') == 'dumm':
            continue  # a placeholder
        triples = []
        for p in a.get('paths') or []:
            key = key_of(p)
            if key is None or key in loaded:
                continue
            fid = file_id(key)
            if fid is None:
                log.append('%s: %s has no file id' % (rid, p))
                continue
            mine = files.clips(key)
            if not stems(mine, '01234') and not files.sequences(key):
                continue  # nothing to play
            want = stems(mine, '01')
            ka, kb, ia, ib = companions(key, fid)
            out = [fid, 0, 0]
            for slot, k, i in ((1, ka, ia), (2, kb, ib)):
                if k is None:
                    continue
                if not (stems(files.clips(k), '2') & want):
                    continue
                i = i if i is not None else file_id(k)
                if i is not None:
                    out[slot] = i
            if not out[1] and not out[2] and want:
                # not where the viewer's rules say: the file table itself keeps a family's companions a fixed step on
                # (16 to 256 ids), so take the step at which both files hold this file's waist clips
                for step in (16, 32, 64, 128, 256):
                    k1, k2 = files.path_of.get(fid + step), files.path_of.get(fid + 2 * step)
                    if k1 and k2 and stems(files.clips(k1), '2') & want and stems(files.clips(k2), '2') & want:
                        out[1], out[2] = fid + step, fid + 2 * step
                        found.append(step)
                        break
            triples.append(out)
        if triples:
            groups.setdefault(group, []).append((a.get('label') or '?', triples))
    if found:
        log.append('%s: %d companions found by their step in the file table (%s)' % (
            rid, len(found), ', '.join('+%d x%d' % (s, found.count(s)) for s in sorted(set(found)))))
    return groups


def lua_string(s):
    return "'" + s.replace('\\', '\\\\').replace("'", "\\'") + "'"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--viewer', default=r'D:\xi-model-viewer')
    ap.add_argument('--game', default=os.environ.get('FFXI_DIR', r'D:\cexi\catseyexi-client\Game\FINAL FANTASY XI'))
    ap.add_argument('--out', default=OUT)
    args = ap.parse_args()

    viewer = json.load(open(os.path.join(args.viewer, 'ui', 'public', 'lists', 'characters.json'), encoding='utf-8'))
    by_id = {r['id']: r for r in viewer['races']}
    files = Files(args.game)
    log = []

    lines = [
        '-- vanacam\\animdata.lua: every race\'s animations by category, as the game\'s file ids. Generated by',
        '-- tools\\make_vanacam_anims.py from XI Model Viewer\'s list and the game\'s file table: don\'t edit, run it again.',
        '-- R[race]() gives { { category, { name, file, waist1, waist2[, file, waist1, waist2...] }... }... }: a file\'s clips',
        '-- have their waist parts in waist1 (the look\'s waist type 1) or waist2 (type 2), 0 where there is none. Some files have sequences alone.',
        'local R = {}',
    ]
    done = {}
    total = 0
    for race in range(1, 9):
        rid = RACES[race - 1]
        if rid in done:
            lines.append('R[%d] = R[%d]' % (race, done[rid]))
            continue
        done[rid] = race
        groups = race_entries(race - 1, by_id[rid], files, log)
        order = [g for g in FIRST if g in groups]
        order += sorted((g for g in groups if g not in FIRST and g not in LAST), key=str.lower)
        order += [g for g in LAST if g in groups]
        lines.append('R[%d] = function()' % race)
        lines.append('    return {')
        lines.append('        name = %s,' % lua_string(by_id[rid]['label']))
        count = pairs = 0
        for g in order:
            lines.append('        { %s,' % lua_string(g))
            for label, triples in groups[g]:
                flat = ', '.join(str(n) for t in triples for n in t)
                lines.append('            { %s, %s },' % (lua_string(label), flat))
                count += 1
                pairs += sum(1 for t in triples if t[1] or t[2])
            lines.append('        },')
        lines.append('    }')
        lines.append('end')
        total += count
        print('%-9s %3d categories, %4d animations, %4d files with a waist companion' % (rid, len(order), count, pairs))
    lines.append('return R')
    with open(args.out, 'w', encoding='utf-8', newline='\n') as f:
        f.write('\n'.join(lines) + '\n')
    print('%d animations -> %s (%d bytes)' % (total, os.path.normpath(args.out), os.path.getsize(args.out)))
    for line in log[:20]:
        print('  note: ' + line)
    return 0


if __name__ == '__main__':
    sys.exit(main())
