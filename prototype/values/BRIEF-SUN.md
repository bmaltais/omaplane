# Brief: the sun as a tight fan (issue 21; owner 2026-12-28, after the first sun)

Owner: sun for short menus, list for long ones; words as close together as possible, not spread evenly round the sun; there
is a limit to what fits, past it the menu shows as a list; and menus have dividers and submenus: how does a sun show those?

1. **Tight fan.** The chosen word lies level at the right as now; the others follow directly above and below it in menu
   order, each at the smallest angle that keeps the words from touching at their inner ends (row height over the radius).
   So the nearest words are almost level and read like a slightly curved list. The fan still turns as one solid piece, one
   entry a notch; it has a first and a last entry, and stops there, unless the circle is full. The words' own direction is
   unchanged: along the ray, from the centre outward.
2. **The limit is calculated, not a fixed number:** from row height, size of the centre and the room on screen. Two limits:
   what fits the circle at all, and what stays readable (no word past upright, whichever is chosen). A larger centre fits more;
   find the size that gives the best trade. The form setting becomes: **automatic** (default: sun while it stays readable,
   else list), always list, always sun (list only when it does not fit at all).
3. **Dividers:** a wider gap in the fan with a short line on the ray between the groups; the wheel passes over it.
4. **Submenus** (agent's proposal, to judge): the entry carries a small arrow; taking it turns the sun into the submenu's
   sun in the same place: its name goes to the centre, its entries fan out, the pointer need not move. Back: Esc or Left, or
   a "Back" ray, so that it works by mouse alone. One level only; deeper belongs in a list. Each level picks its own form by
   the same rule. In the list a submenu opens beside its entry.
   Real cases to use: on the bare surface, "Look" holding the looks; dividers between a thing's actions and "Change its look".
5. One description of a menu serves both forms, with dividers and submenus in it; entries, order and keys are the same.

## Where it stands (2026-12-28) and the design for the rest, from the first builder
The fan is built: words start 96 px out, rows 24 px apart, 14.25 degrees between rays; 7 readable (6 with three dividers),
25 fit the circle.
1. `menu.form`: 0 list, 1 sun, add 2 automatic as the default (keeps old presets). Automatic: the span is at most 90
   degrees to either side whichever entry is chosen, and it fits the window; decided in `menu::open`. `W` flips what is shown,
   returning to 2 when that matches automatic.
2. Dividers: `Entry.divider`; `Fan::new` already takes breaks (`fan_of` passes false).
3. **One disk or arc under all words**: centre edge to one common outer radius just past the longest word; groups as tinted
   sections with fine engraved border lines; tints from accent and surface (grey too, never looking "on" or "chosen");
   words straight on it at 4.5 or more; strength a setting (0 = none); turns with the fan; one group = plain; cap the radius
   or shorten names; light tint in the list if it looks right. Needs an annular-sector mesh (`body.rs`) and, for its shadow, a
   new element kind in `common.wgsl`. Compare: gap and line, plain disk, coloured disk (`evidence/sun-slices-*.png`).
4. Submenu "Look": `Entry.sub`; Right enters, Left or Esc back; a "Back" ray in the sun; the list's child opens beside it
   on click. Rename "Change the look of everything" to "Change all looks".
5. The remaining checks, pictures and notes.
