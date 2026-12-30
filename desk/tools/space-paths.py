#!/usr/bin/env python3
"""The one change of paths of step 4.3 (a `Space` inside `Plane`), to run again on a branch made before it, once:
`p.plane.object(` -> `p.plane.space.object(`. Kept in the history only. Running it again changes nothing."""
import pathlib, re

FIELDS = 'objects cards studs floor slant belong current names using uses last_id moved bound turn span stamp passing following'
# the methods that are Space's alone; `Plane` keeps its own park, drop, level, forget, add_group, written, recall
METHODS = '''object put console_open corner raise move_to take put_back place set_floats settle card named be_as size_stander
is_group group_of join renumber forget_strays members goes_with tray_at not_of shut_to place_in holding grow_for rooms
follow side_tray keep_in off_tray rest against fit_group size_tray dropped keep_off stays_out take_in gather_in
clear_under place_group free_number name_at titled rename open_group remove_group group_called group_said unpark
uncover_tiles used_before folding stamps'''
NAMES = '|'.join(sorted(set(FIELDS.split() + METHODS.split()), key=len, reverse=True))

for f in sorted((pathlib.Path(__file__).parent.parent / 'src').glob('*.blood')):
    was = f.read_text()
    now = re.sub(rf'\b(pl|plane|again|with|without|other)\.({NAMES})\b', r'\1.space.\2', was)
    now = re.sub(r'\bp\.past\.(history|glides)\b', r'p.plane.space.\1', now)
    now = re.sub(r'\bp\.looked\b', 'p.plane.space.looked', now)
    if now != was:
        f.write_text(now)
