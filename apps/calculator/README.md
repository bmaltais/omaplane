# Calculator

An omaplane app: one file, `Calculator.omaplane`, holding Blood compiled to WebAssembly. The program knows nothing of
looks. What differs between looks is data: the **values** listed in `app.toml` and the theme files in `looks/`.

    desk/tools/pack-app.sh apps/calculator [OUT_DIR]   # from the repo's root: OUT_DIR/Calculator.omaplane
    python3 reckon/tools/known.py > reckon/src/known_tests.blood   # the reference values again

- `reckon/`: decimal reckoning (50 digits, 32 shown; no binary floats), with precedence or at once from left to
  right. Knows nothing of keys.
- `src/`: the app. `act.blood` what keys do, `view.blood` what shows, `state.blood` what is held, `convert.blood` the
  units and converters, `date.blood` the date calculation.
- Tests: `blood test reckon`, `blood test calculator` (a few seconds). `src/facts_tests.blood` holds what the two
  real calculators show, one line per case (`keys | line above | number`); a difference found goes there first.

## Keys of the keyboard

Besides digits and signs: Enter, Backspace, Delete, Esc (first shuts the history or memory), Ctrl+C,
Ctrl+1/2/3/5, Ctrl+Alt+C (converter), Ctrl+H.

In the converter: Tab types in the other side, Up and Down take the unit before or after in the list, PageUp and
PageDown the category. In Date calculation: f and t open the calendar of From and To (arrows move the day, PageUp and
PageDown the month, Enter or Esc shut it), a turns difference into adding and back, Tab goes from years to months to
days, Up and Down count, + and - say which way. Windows' own also work: F9
sign, r q @ y p s o t l n x e, Ctrl+M/P/R/L (memory), Ctrl+Shift+D (empty the history), F3 F4 F5 (angle, in
Scientific), and in Programmer F5 to F8 (HEX, DEC, OCT, BIN) and F12 F2 F3 F4 (QWORD to BYTE).

## What follows from `functions`

`at-once` is the Windows face, and with it: a number typed over a result takes the same operation again at `=`;
Standard and Scientific do not pass a number to each other; Backspace takes only typed digits; an angle function says
its unit (`sin₀(`); the line above an error ends at the operator.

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
| `convert` | `one`, `pages` | one Convert mode with the category chosen in the unit list, or a page for each converter in a list of all modes (the mode's key opens it in the window) |
| `date` | `on`, `off` | Date calculation: the time between two dates, or a date moved by years, months and days |
| `convert_digits` | 16 (4..32) | significant digits of a converted number, with `convert_rounding = "digits"` |
| `convert_rounding` | `digits`, `by-size` | `by-size`: seven digits or as many as typed (15 at most), fewer after the point the larger the number, `e` form past 15 digits; "About equal to" names the two units nearest to one |

## A look file

Values only; what a file may say is in `desk/README.md` ("Apps in one file"). Besides those in the table:
`programmer` (`rows`: signed words of 8 to 64 bits, four radices; `toggles`: 64 bits with no sign, one radix),
`header` (`words`; `signs`: a sign each for mode and history; `named`: menu sign, mode name, history sign) and
`history_days` (`off`, `on`: headed by day).

Boxes: `main`, `top`, `screen`, `basic`, `scientific`, `programmer`, `memory-row`, `angle-row`, `word-row`,
`radix-rows`, `radix-row`, `bits`, `side`, and `convert`, `convert-keys`, `unit-row`, `date`, `date-way`, `steps`,
`cal-top`, `cal-days`, `cal-foot`. Roles: `digit`, `operator`, `equals`, `function`, `memory`, `edit`, `tool`,
`item` (menu rows), `title`, `mark`, `display`, `expression`, `radix`, `bits`, `panel`, `tab`, `history`, `heading`,
`context`, `amount`, `amount-on`, `unit`, `swap`, `about`, `nav`, `result`, `step-name`, `month`, `weekday`,
`calendar`, `today`, `bit`.

## Not like the two calculators

No RPN or graphs; no currency among the converters (an app has no network). No `Rand` (an app has no chance
numbers); |x| stands there. No compact always-on-top window. Programmer: no ASCII or Unicode view, no hiding of the
bits, 1 bits are not lit. No →dms and →deg. A line of history is one line. Factorial is of whole numbers only. A
number of the memory's list has MC, M+, M− in its menu (right button), not as keys under the pointer. No menu for
the Mac's Decimal Places or to hide the thousands separator. A number too small to hold shows 0 where Windows says
Overflow. Converters: Force and Fuel (the Mac's) are listed in both looks; no whimsical units; factors are today's
exact ones where Microsoft's table holds older or shorter ones (knot, electronvolt, BTU).

## What is Microsoft's

Test cases and the choice of units and of rounding follow [Microsoft's
calculator](https://github.com/microsoft/calculator) (MIT, commit e6b8a4e): `src/facts_tests.blood` and
`reckon/src/ms_tests.blood` carry its notice, and so does `src/LICENSE-microsoft-calculator.txt`. No code of it is
here.
