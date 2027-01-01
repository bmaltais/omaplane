# Calculator

An omaplane app: one file, `Calculator.omaplane`, holding Blood compiled to WebAssembly. The program knows nothing of
looks. What differs between looks is data: the **values** listed in `app.toml` and the theme files in `looks/`.

    desk/tools/pack-app.sh apps/calculator [OUT_DIR]   # from the repo's root: OUT_DIR/Calculator.omaplane
    python3 reckon/tools/known.py > reckon/src/known_tests.blood   # the reference values again

- `reckon/`: decimal reckoning (50 digits, 32 shown; no binary floats), with precedence or at once from left to
  right. Knows nothing of keys.
- `src/`: the app. `act.blood` what keys do, `view.blood` what shows, `state.blood` what is held.
- Tests: `blood test reckon`, `blood test calculator` (a few seconds).

## Values (`[app]` in a look file; `[values.*]` in `app.toml`)

| Name | Values (first is the app's own) | What it does |
|---|---|---|
| `basic_order`, `scientific_order` | `precedence`, `at-once` | how each mode reckons |
| `clear` | `two`, `one` | C and CE, or one key AC/C that takes the last number |
| `basic_digits`, `scientific_digits` | 16, 32 (6..32) | digits typed and shown |
| `decimals` | 32 (0..32) | most places after the point; 32: no limit |
| `memory` | `one`, `list` | mc m+ m- mr in Scientific, or a row MC MR M+ M− MS M▾ in every mode |
| `functions` | `written`, `at-once` | written into the expression, or applied to the number (then the display shows the number, the line above the rest) |
| `expression` | `tight`, `spaced` | `2+3×4`, or `2 + 3 × 4 =` with no marks in the numbers |
| `errors` | `sentences`, `short` | "Cannot divide by zero", or "Undefined"; `short` also lets a bad paste pass |
| `exponent` | `plain`, `signed` | `1e40`, or `1.e+40` |
| `angles` | `two`, `three` | degrees and radians, or grads too |
| `angle_key` | `now`, `next` | the key says the unit in use, or the one a press gives (then a mark shows it in the display) |
| `second` | `logs`, `powers` | what 2nd turns: yˣ 2ˣ logᵧ log₂, or x³ ³√ ʸ√ 2ˣ logᵧ eˣ |
| `trig` | `keys`, `menu` | angle functions as keys, or in a menu with the angle key above the keys |
| `basic_name` | `Basic`, `Standard` | the first mode's name |
| `history` | `over`, `beside` | asked for, it takes the keys' place, or a column of its own |
| `history_beside` | 600 (0: never) | from this width it stands beside, unasked |

## A look file

Values only. Besides `[app]`:

- `[window]` `resizable`, `width`, `height`, `min_width`, `min_height`, `radius`, `title` (`merged`: no bar, no name;
  `bar`). `[window.BOX]` `width`, `height`: the window's size while box BOX is shown; `add_width`: what it adds.
- `[box.BOX]` `gap`, `margin` `[left, top, right, bottom]`, `row_height`, `stretch`, `width`, `max_width`,
  `width_share` (of the window), `radius`.
- `[place.BOX]` `ID = [col, row, wide, high]`, `hide = [IDs]`. `root` is the window itself. What is not named keeps
  the app's place.
- `[type]` `family`. `[role.NAME]` `shape` (`capsule`, `round`, `rect`, `plain`), `radius`, `size`, `weight`,
  `align`, `inset`.
- `[day]`, `[night]` `ground`; `[day.role.NAME]` `fill`, `hover`, `pressed`, `on`, `chosen`, `words`, `border`,
  `border_bottom`, `border_top`. A look with one appearance says the same twice.

Boxes: `main`, `top`, `screen`, `basic`, `scientific`, `memory-row`, `angle-row`, `side`. Roles: `digit`,
`operator`, `equals`, `function`, `memory`, `edit` (clear, delete back, %), `tool`, `mark`, `display`, `expression`,
`history`.

## Not like the two calculators

No Programmer mode, Convert, RPN or graphs. No `Rand` (an app has no chance numbers); |x| stands there. No raised
powers or the pale closing bracket. Of Windows' menus only Trigonometry (no sec, csc, cot), no F-E key, no
compact always-on-top window. History is not grouped by day and has no menu of its own. Factorial is of whole
numbers only.
