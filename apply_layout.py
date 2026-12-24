#!/usr/bin/env python3
"""apply_layout.py - swap one section of LAYOUT.TXT for a new one.

    python3 apply_layout.py LAYOUT.TXT ScreenMain new_section.txt

The new section replaces the old [ScreenMain] block (from its header up to
the next top-level [section] header).  Keys the old section had that the new
one does not are kept: they are appended after the new block, because the
screen code still asks the layout manager for them.

Prints what it did; exits 1 on any problem.
"""
import re
import sys


def split_sections(text):
    """[(header_line, body)] in file order; body keeps its trailing newline."""
    parts = re.split(r'(?m)^(?=\[[^\]]+\])', text)
    out = []
    for p in parts:
        if not p:
            continue
        m = re.match(r'\[([^\]]+)\]', p)
        if m:
            out.append((m.group(1), p))
        else:
            out.append((None, p))
    return out


def keys_of(body):
    ks = []
    for ln in body.split('\n'):
        s = ln.strip()
        if not s or s.startswith('//') or s.startswith('/*') or '=' not in s:
            continue
        ks.append(s.split('=', 1)[0].strip())
    return ks


def main():
    if len(sys.argv) != 4:
        print(__doc__)
        return 2
    path, section, newpath = sys.argv[1], sys.argv[2], sys.argv[3]

    text = open(path, 'r', encoding='latin-1').read()
    newsec = open(newpath, 'r', encoding='latin-1').read()
    if not newsec.lstrip().startswith('[' + section + ']'):
        print('new section file does not start with [%s]' % section)
        return 1

    parts = split_sections(text)
    old_body = None
    for name, body in parts:
        if name and name.lower() == section.lower():
            old_body = body
            break
    if old_body is None:
        print('section [%s] not found in %s' % (section, path))
        return 1

    old_keys = keys_of(old_body)
    new_keys = set(keys_of(newsec))
    missing = [k for k in old_keys if k not in new_keys]
    # keep the old value line for every key the new section dropped
    keep_lines = []
    seen = set()
    for ln in old_body.split('\n'):
        s = ln.strip()
        if '=' in s and not s.startswith('//'):
            k = s.split('=', 1)[0].strip()
            if k in missing and k not in seen:
                seen.add(k)
                keep_lines.append(ln)

    block = newsec.rstrip('\n') + '\n'
    if keep_lines:
        block += '\n// kept from the previous section (this client still asks for them)\n'
        block += '\n'.join(keep_lines) + '\n'

    out = []
    for name, body in parts:
        if name and name.lower() == section.lower():
            out.append(block)
        else:
            out.append(body)
    open(path, 'w', encoding='latin-1', newline='').write(''.join(out))

    print('section [%s] replaced' % section)
    print('keys: old=%d new=%d kept=%d' % (len(old_keys), len(new_keys), len(keep_lines)))
    for k in missing:
        print('  kept %s' % k)
    return 0


if __name__ == '__main__':
    sys.exit(main())
