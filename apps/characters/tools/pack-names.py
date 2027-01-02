#!/usr/bin/env python3
"""Writes src/names.blood: the signs of each group with their names from the Unicode Character Database, as Python
ships it (`unicodedata`). Run from anywhere: python3 -I apps/characters/tools/pack-names.py
"""
import os
import sys
import unicodedata

# (id, title, ranges and single code points); a sign stands in the first group that names it
GROUPS = [
    ("arrows", "Arrows", [(0x2190, 0x21FF), (0x27F0, 0x27FF), (0x2B00, 0x2B11), (0x2900, 0x297F)]),
    ("maths", "Maths", [0x2B, 0x3C, 0x3D, 0x3E, 0x7C, 0x7E, 0xAC, 0xB1, 0xD7, 0xF7, 0x2044, (0x2200, 0x22FF), (0x27C0, 0x27EF), (0x2A00, 0x2AFF)]),
    ("currency", "Currency", [0x24, (0xA2, 0xA5), 0x58F, 0x60B, 0x9F2, 0x9F3, 0xE3F, 0x17DB, (0x20A0, 0x20C0), 0xFDFC]),
    ("punctuation", "Punctuation", [(0x21, 0x23), (0x25, 0x2A), (0x2C, 0x2F), 0x3A, 0x3B, 0x3F, 0x40, (0x5B, 0x60), 0x7B, 0x7D, (0xA1, 0xBF), (0x2010, 0x2027), (0x2030, 0x205E), (0x2E00, 0x2E2F)]),
    ("letters", "Letters and numbers", [(0x2070, 0x209C), (0x2100, 0x214F), (0x2150, 0x218B), (0x2460, 0x24FF)]),
    ("greek", "Greek", [(0x370, 0x3FF)]),
    ("latin", "Latin with accents", [(0xC0, 0x24F), (0x1E00, 0x1EFF)]),
    ("cyrillic", "Cyrillic", [(0x400, 0x45F), (0x490, 0x4FF)]),
    ("boxes", "Boxes and blocks", [(0x2500, 0x259F)]),
    ("shapes", "Shapes", [(0x25A0, 0x25FF), (0x2B12, 0x2B2F), (0x2B50, 0x2B55)]),
    ("keys", "Keys and technical", [(0x2300, 0x23FF)]),
    ("symbols", "Symbols", [(0x2600, 0x26FF), (0x2700, 0x27BF)]),
    ("faces", "Faces and hands", [(0x1F600, 0x1F64F), (0x1F910, 0x1F92F), (0x1F970, 0x1F97A), (0x1FAE0, 0x1FAF8), (0x1F440, 0x1F450)]),
    ("emoji", "Emoji", [(0x1F300, 0x1F5FF), (0x1F680, 0x1F6FF), (0x1F900, 0x1F9FF), (0x1FA70, 0x1FADF)]),
]


def signs(ranges, taken):
    for item in ranges:
        lo, hi = item if isinstance(item, tuple) else (item, item)
        for code in range(lo, hi + 1):
            c = chr(code)
            name = unicodedata.name(c, "")
            # a mark, a space or a control shows nothing of its own in a key
            if not name or code in taken or unicodedata.category(c)[0] in "MZC" or 0x1F3FB <= code <= 0x1F3FF:
                continue
            taken.add(code)
            yield "%X %s" % (code, name.lower())


def main():
    taken = set()
    out = [
        "/// Made by tools/pack-names.py from the Unicode Character Database %s; do not edit." % unicodedata.unidata_version,
        "/// Names and code points: Unicode, Inc. (licenses/Unicode-3.0.txt). A line is the code point in hex and the name.",
        "namespace characters",
        "",
        "/// `(id, title)` of each group, in the order of `NAMES`.",
        "const GROUPS: [(str, str); %d] = [%s]" % (len(GROUPS), ", ".join('("%s", "%s")' % (g[0], g[1]) for g in GROUPS)),
        "",
    ]
    packed = []
    for gid, _, ranges in GROUPS:
        lines = list(signs(ranges, taken))
        assert all(set(x) <= set("abcdefghijklmnopqrstuvwxyz0123456789ABCDEF -") for x in lines)
        packed.append("\\n".join(lines))
        print("%-12s %5d" % (gid, len(lines)), file=sys.stderr)
    out.append("const NAMES: [str; %d] = [" % len(GROUPS))
    out += ['    "%s",' % p for p in packed]
    out.append("]")
    here = os.path.dirname(os.path.abspath(__file__))
    with open(os.path.join(here, "..", "src", "names.blood"), "w") as f:
        f.write("\n".join(out) + "\n")
    print("%d signs" % len(taken), file=sys.stderr)


main()
