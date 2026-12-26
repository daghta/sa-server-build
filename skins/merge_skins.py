#!/usr/bin/env python3
"""Merge the revo skin sections (WEAPONS_ADD.txt) into the client WEAPONS.TXT.

Rules, all decided by the project owner:
  - every skin weapon takes the ammo of its base weapon (no new [Ammo] section)
  - the section counter goes 29 -> 75, the ammo counter stays 29
  - a skin sits in the same weapon class as its base, so its inventory slot works
    (the class comes from the position in [WeaponOrder], so the skins are
    interleaved right after their base and the EndOfClass boundaries are
    recomputed from the result)
"""
import argparse, csv, re, sys

SEC = re.compile(r'(?m)^\[([A-Za-z_]+)(\d+)\]\s*$')

def sections(text):
    out = {}
    ms = list(SEC.finditer(text))
    for i, m in enumerate(ms):
        end = ms[i + 1].start() if i + 1 < len(ms) else len(text)
        out[(m.group(1).lower(), int(m.group(2)))] = (m.start(), end, text[m.start():end])
    return out

def field(block, key):
    m = re.search(r'(?mi)^\s*' + key + r'\s*=\s*"([^"]*)"', block)
    return m.group(1) if m else None

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--weapons', required=True)
    ap.add_argument('--add', required=True)
    ap.add_argument('--manifest', required=True)
    ap.add_argument('--out', required=True)
    a = ap.parse_args()

    text = open(a.weapons, encoding='latin-1').read()
    add = open(a.add, encoding='utf-8', errors='replace').read()

    base = sections(text)
    weapon_secs = {k[1]: v for k, v in base.items() if k[0] == 'weapon'}
    ammo_secs = {k[1]: v for k, v in base.items() if k[0] == 'ammo'}
    ammo_names = {field(v[2], 'Name') for v in ammo_secs.values()}
    name_of = {n: field(v[2], 'Name') for n, v in weapon_secs.items()}
    ammo_of = {n: field(v[2], 'AmmoName0') for n, v in weapon_secs.items()}
    ammo_by_name = {name_of[n]: ammo_of[n] for n in weapon_secs}

    if len(weapon_secs) != 29 or len(ammo_secs) != 29:
        sys.exit('expected 29 weapon and 29 ammo sections, found %d and %d' % (len(weapon_secs), len(ammo_secs)))

    # ---- skin -> base weapon, from the handoff manifest
    skin_base = {}
    for row in csv.DictReader(open(a.manifest, encoding='utf-8')):
        if row['role'] == 'SKIN' and row['skin_name'] not in skin_base:
            skin_base[row['skin_name']] = row['weapon']

    add_secs = {k[1]: v[2] for k, v in sections(add).items() if k[0].startswith('weapadd')}
    if len(add_secs) != 46:
        sys.exit('expected 46 skin sections, found %d' % len(add_secs))

    # ---- the order as it is now
    order = []
    for n in sorted(weapon_secs):
        if n <= 25:
            order.append(name_of[n])
    end_of_class = {}
    for k in range(1, 6):
        m = re.search(r'(?mi)^EndOfClass%d\s*=\s*(\d+)' % k, text)
        if not m:
            sys.exit('EndOfClass%d is missing' % k)
        end_of_class[k] = int(m.group(1))

    class_of = {}
    for name in order:
        pos = order.index(name)
        for k in range(1, 6):
            if pos <= end_of_class[k]:
                class_of[name] = k
                break

    # ---- renumber and repoint the skins
    first_new = max(weapon_secs) + 1
    new_blocks = []
    skins_by_base = {}
    for i, n in enumerate(sorted(add_secs), start=0):
        block = add_secs[n]
        name = field(block, 'Name')
        if not name:
            sys.exit('skin section %d has no Name' % n)
        basename = skin_base.get(name)
        if not basename:
            sys.exit('skin %s is not in the manifest' % name)
        if basename not in ammo_by_name:
            sys.exit('skin %s: base weapon %s is not in WEAPONS.TXT' % (name, basename))
        ammo = ammo_by_name[basename]
        if ammo not in ammo_names:
            sys.exit('base weapon %s has no valid ammo (%s)' % (basename, ammo))
        # one ammo only: the base weapon's. Extra AmmoName1..N entries would
        # point at ammo that does not exist in this file.
        block = '\n'.join(l for l in block.split('\n')
                          if not re.match(r'(?i)^\s*AmmoName[1-9]\d*\s*=', l))
        block = re.sub(r'(?mi)^(\s*AmmoName0\s*=\s*")[^"]*(")',
                       lambda m: m.group(1) + ammo + m.group(2), block, count=1)
        new_id = first_new + i
        block = re.sub(r'(?m)^\[WeapADD_\d+\]\s*$', '[Weapon%d]' % new_id, block, count=1)
        block = '\n'.join(l for l in block.split('\n') if not l.strip().startswith(';'))
        new_blocks.append(block.rstrip() + '\n')
        skins_by_base.setdefault(basename, []).append((name, new_id))
        if field(block, 'AmmoName0') != ammo:
            sys.exit('skin %s: AmmoName0 was not repointed' % name)

    # ---- the new order: every skin right after its base, classes recomputed
    new_order = []
    for name in order:
        new_order.append(name)
        for skin, _ in skins_by_base.get(name, []):
            new_order.append(skin)
    unknown = set(skins_by_base) - set(order)
    if unknown:
        sys.exit('skins whose base is not a player weapon: %s' % sorted(unknown))

    new_class = {}
    for i, name in enumerate(new_order):
        new_class[name] = class_of.get(name) if name in class_of else class_of[skin_base[name]]
    for name, k in class_of.items():
        if new_class[name] != k:
            sys.exit('class changed for %s: %d -> %d' % (name, k, new_class[name]))

    bounds = {}
    for k in range(1, 6):
        idx = [i for i, nm in enumerate(new_order) if new_class[nm] <= k]
        bounds[k] = max(idx) if idx else -1
    last_player = max(i for i, nm in enumerate(new_order) if new_class[nm] <= 5)

    # ---- write the order block
    lines = ['[WeaponOrder]', '', '// Player Weapons (must be consecutive order 0 to ?)', '',
             'FirstPlayerWeapon\t= 0', '']
    for i, name in enumerate(new_order):
        lines.append('Weapon%d\t\t= "%s"' % (i, name))
        for k in range(1, 6):
            if bounds[k] == i:
                lines.append('EndOfClass%d\t\t= %d' % (k, i))
                lines.append('')
    for extra in ('PILE', 'VAMPIREKNIFE', 'SILVER_PILE'):
        if extra in name_of.values():
            lines.append('Weapon%d\t\t= "%s"' % (len(new_order) + ['PILE', 'VAMPIREKNIFE', 'SILVER_PILE'].index(extra), extra))
    lines.append('EndOfClass5\t\t= %d' % bounds[5])
    lines.append('')
    lines.append('LastPlayerWeapon\t= %d' % last_player)

    start = text.index('[WeaponOrder]')
    endm = re.search(r'(?m)^\[Ammo0\]', text)
    if not endm or endm.start() < start:
        sys.exit('[Ammo0] not found after [WeaponOrder]')
    old_block = text[start:endm.start()]
    tail_keep = ''
    m_auto = re.search(r'(?mi)^AutoSwitchWeapon0', old_block)
    if m_auto:
        tail_keep = '\n' + old_block[m_auto.start():].rstrip() + '\n\n'

    text = text[:start] + '\n'.join(lines) + '\n' + tail_keep + text[endm.start():]
    text = text.rstrip() + '\n\n' + '\n'.join(new_blocks)
    open(a.out, 'w', encoding='latin-1', newline='').write(text)

    print('skin sections: %d' % len(new_blocks))
    print('weapon sections: %d' % (len(weapon_secs) + len(new_blocks)))
    print('ammo sections: %d' % len(ammo_secs))
    print('order entries: %d, last player weapon: %d' % (len(new_order) + 3, last_player))
    print('classes: ' + ', '.join('EndOfClass%d=%d' % (k, bounds[k]) for k in range(1, 6)))

if __name__ == '__main__':
    main()
