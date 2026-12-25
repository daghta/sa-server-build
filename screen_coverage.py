#!/usr/bin/env python3
"""screen_coverage.py - how many .dtx each revo screen section asks for, and how many the client tree has.

    python3 screen_coverage.py GameDir screens-revo.txt
"""
import os, re, sys

def base(p):
    return re.split(r'[\\/]', p)[-1].lower()

game, secfile = sys.argv[1], sys.argv[2]
have = set()
for root, dirs, files in os.walk(game):
    for f in files:
        have.add(f.lower())
text = open(secfile, 'rb').read().decode('latin-1')
blocks = re.split(r'(?m)^(?=\[[^\]]+\])', text)
print('| section | refs | present | missing |')
print('|---|---|---|---|')
total_missing = []
for b in blocks:
    m = re.match(r'\[([^\]]+)\]', b)
    if not m:
        continue
    name = m.group(1)
    refs = sorted(set(base(r) for r in re.findall(r'=\s*"([^"]*\.dtx)"', b, re.I)))
    miss = [r for r in refs if r not in have]
    print('| %s | %d | %d | %d |' % (name, len(refs), len(refs) - len(miss), len(miss)))
    total_missing += [(name, r) for r in miss]
print('')
print('missing total: %d' % len(total_missing))
for name, r in total_missing[:60]:
    print('  %s: %s' % (name, r))
