"""Writes VanaSort's trusts.lua: each trust's main job, as CatsEyeXI's server has it.

    python tools/make_vanasort_trusts.py --spells <VanaCore's libs/gamedata/spells.lua> --pools <mob_pools.sql>

A trust's monster pool is its spell's id + 5000 (the server's trustutils.cpp), and the pool says its job.
"""
import argparse, os, re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, 'addons', 'vanacore', 'vanasort', 'trusts.lua')
ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
ap.add_argument('--spells', required=True)
ap.add_argument('--pools', required=True)
args = ap.parse_args()

jobs = {}
with open(args.pools, encoding='utf-8', errors='replace') as f:
    for line in f:
        m = re.match(r"INSERT INTO `mob_pools` VALUES \((\d+),'(?:[^'\\]|\\.|'')*','(?:[^'\\]|\\.|'')*',\d+,0x[0-9A-Fa-f]+,(\d+),", line)
        if m:
            jobs[int(m[1])] = int(m[2])
with open(args.spells, encoding='utf-8') as f:
    trusts = [(int(i), name) for i, name in re.findall(r'^\[(\d+)\]=\{id=\d+,name="((?:[^"\\]|\\.)*)".*?type="trust"', f.read(), re.M)]

missing = [name for i, name in trusts if i + 5000 not in jobs]
lines = ['-- Each trust\'s main job on CatsEyeXI, by its spell\'s id. Written by tools/make_vanasort_trusts.py from the server\'s',
         '-- mob_pools.sql: don\'t edit, run it again.', 'return {']
lines += ['    [%d] = %d, -- %s' % (i, jobs[i + 5000], name) for i, name in trusts if i + 5000 in jobs]
lines += ['}', '']
with open(OUT, 'w', encoding='utf-8', newline='\n') as f:
    f.write('\n'.join(lines))
print('%d trusts written; no job for: %s' % (len(trusts) - len(missing), ', '.join(missing) or 'none'))
