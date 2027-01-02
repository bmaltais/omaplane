#!/usr/bin/env python3
"""Writes the signs of the Glass look's folders and pages as SVG into a folder; render.py prints them on card and paper.

    python3 -I looks/icons/glass/make.py SIGNS

Drawn from nothing for omaplane, under the repository's licence (../../../LICENSE): no other system's artwork is
traced, copied or sampled. A canvas is 64 units square, the page on it 44 x 56 (render.py). The desk loads the
pictures at 32, 64 and 128 px, so nothing that matters is under 2 units.
"""
import sys
from pathlib import Path

HERE = Path(sys.argv[1])


def gradient(name, stops, across=False):
    to = 'x2="1" y2="0"' if across else 'x2="0" y2="1"'
    inner = "".join(f'<stop offset="{at}" stop-color="{colour}" stop-opacity="{alpha}"/>' for at, colour, alpha in stops)
    return f'<linearGradient id="{name}" x1="0" y1="0" {to}>{inner}</linearGradient>'


def path(d, fill="none", stroke=None, width=1.0, alpha=1.0, extra=""):
    line = f' stroke="{stroke}" stroke-width="{width}" stroke-linecap="round" stroke-linejoin="round"' if stroke else ""
    faint = f' opacity="{alpha}"' if alpha != 1.0 else ""
    return f'<path d="{d}" fill="{fill}"{line}{faint}{extra}/>'


def rect(x, y, w, h, fill, r=0.0, alpha=1.0, extra=""):
    faint = f' opacity="{alpha}"' if alpha != 1.0 else ""
    return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="{fill}"{faint}{extra}/>'


def picture(name, body, view="0 0 64 64"):
    (HERE / f"{name}.svg").write_text(
        f'<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="{view}">\n'
        + "\n".join(body) + "\n</svg>\n")


# What is pressed into a folder's flap: an arrow that drops into a tray.

picture("folder-download", [path("M32 27.5 V40.5 M26 35 L32 41 L38 35 M21 42 V47.5 H43 V42", stroke="#1f6aa8", width=2.8)])

# The folders with a meaning: a screen, a page, a picture, a note, a film.
for _name, _d in (("user-desktop", "M20 28.5 H44 V43 H20 Z M32 43 V47.5 M26 47.5 H38"),
                  ("folder-documents", "M24 27 H35 L40 32 V48 H24 Z M35 27 V32 H40 M28 37.5 H36 M28 42.5 H36"),
                  ("folder-pictures", "M20 28.5 H44 V47 H20 Z M22 45 L29 37 L34 42 L37 39.5 L42 45 M37 33 h.2"),
                  ("folder-music", "M29 45 V30 L41 28 V43 M29 45 a3.2 2.6 0 1 1 -.1 -.1 M41 43 a3.2 2.6 0 1 1 -.1 -.1"),
                  ("folder-videos", "M20 29.5 H44 V46.5 H20 Z M29.5 33.5 L37 38 L29.5 42.5 Z")):
    picture(_name, [path(_d, stroke="#1f6aa8", width=2.8)])

# Pages: what is printed on one says its kind.


def page(name, content):
    picture(name, [content])


def lines(rows, x=16, colour="#98a3b0"):
    return "".join(rect(x, y, w, 2.6, colour, 1.3) for y, w in rows)


page("page-text", lines([(15, 18), (23, 28), (29, 32), (35, 24), (41, 32), (47, 29), (53, 18)]))
page("page-document", rect(16, 13, 19, 4.6, "#3f7fd4", 1.2) + lines([(23, 32), (29, 32), (35, 27)])
     + rect(16, 41, 14, 12, "#b7cdee", 1.5) + lines([(42, 15), (48, 15)], x=33))
page("page-pdf", lines([(15, 18), (23, 32), (29, 26)]) + rect(13.5, 37, 37, 16.5, "#cf4f49", 3)
     + path("M18.5 50 V40.5 H21.6 Q25 40.5 25 43.3 Q25 46 21.6 46 H18.5 "
            "M28.5 40.5 V50 H31 Q35.8 50 35.8 45.2 Q35.8 40.5 31 40.5 Z "
            "M40 50 V40.5 H46 M40 45.3 H44.8", stroke="#ffffff", width=2.3))
page("page-picture", "<defs>" + gradient("sky", [(0, "#8ec6f2", 1), (1, "#dcf0fd", 1)]) + "</defs>"
     + rect(15, 23, 34, 28, "url(#sky)", 2.5)
     + '<circle cx="40.5" cy="30.5" r="4" fill="#f2b93e"/>'
     + path("M15 46 L27 33.5 L40 49 L20 51 H17.5 Q15 51 15 48.5 Z", "#67ab78")
     + path("M24 51 L39.5 38.5 L49 46 V48.5 Q49 51 46.5 51 Z", "#468a61"))
page("page-sound", path("M26.5 45 V27.5 L43.5 23.5 V42", stroke="#9d55b4", width=3)
     + path("M26.5 27.5 L43.5 23.5 V28.5 L26.5 32.5 Z", "#9d55b4")
     + '<ellipse cx="22.6" cy="45.6" rx="5.4" ry="4.2" fill="#9d55b4"/>'
     + '<ellipse cx="39.6" cy="42.6" rx="5.4" ry="4.2" fill="#9d55b4"/>')
page("page-film", rect(14.5, 23, 35, 28, "#4a5668", 3)
     + "".join(rect(x, y, 3.4, 2.8, "#eef1f5", 0.6) for x in (17.3, 24, 30.6, 37.2, 43.6) for y in (25.4, 45.8))
     + path("M27.5 31.5 L39.5 37 L27.5 42.5 Z", "#ffffff", "#ffffff", 1.6))
page("page-archive",
     rect(27, 4.5, 10, 32, "#c9a86a", 0, 0.45)
     + "".join(rect(28.2 if i % 2 else 31.8, 6 + i * 3.1, 4.2, 2.4, "#7a5f2e", 0.5) for i in range(10))
     + rect(27.3, 36.5, 9.4, 15, "#8d7038", 3.2) + rect(29.8, 43, 4.4, 6, "#f4ead2", 2))
page("page-code", path("M23 29 L15.5 37.5 L23 46 M41 29 L48.5 37.5 L41 46", stroke="#2c8c80", width=3.6)
     + path("M35.5 27 L28.5 48", stroke="#5a6676", width=3.2))
page("page-web", '<circle cx="32" cy="38" r="14" fill="#d4e8fb" stroke="#3577c4" stroke-width="2.4"/>'
     + '<ellipse cx="32" cy="38" rx="6.4" ry="14" fill="none" stroke="#3577c4" stroke-width="2"/>'
     + path("M18.5 38 H45.5 M21 30.5 H43 M21 45.5 H43", stroke="#3577c4", width=2))
page("page-table", rect(15, 23, 34, 29, "#ffffff", 2.5) + rect(15, 23, 34, 8, "#3f9c65", 2.5)
     + rect(15, 31, 11, 21, "#d9efe1")
     + path("M15 31 H49 M15 38 H49 M15 45 H49 M26 31 V52 M37.5 31 V52", stroke="#3f9c65", width=1.4)
     + path("M17.5 23 H46.5 Q49 23 49 25.5 V49.5 Q49 52 46.5 52 H17.5 Q15 52 15 49.5 V25.5 Q15 23 17.5 23 Z",
            stroke="#3f9c65", width=1.6))
page("page-slides", rect(14.5, 23, 35, 23, "#fdf0e2", 2.5, extra=' stroke="#d67f33" stroke-width="2.2"')
     + rect(20, 35, 5.5, 7.5, "#d67f33") + rect(29.2, 29, 5.5, 13.5, "#d67f33") + rect(38.4, 32, 5.5, 10.5, "#d67f33")
     + path("M32 46.5 V50 M25.5 54 L32 49.5 L38.5 54", stroke="#d67f33", width=2.2))
page("page-font", path("M15.5 47 L23.5 26 L31.5 47 M18.8 39.5 H28.2", stroke="#35414f", width=3.6)
     + path("M37 34.5 Q47.5 30.5 47.5 39 V47 M47.5 39.5 Q36 38.5 36.3 43.3 Q36.8 47.8 42 46.8 Q46 45.8 47.5 42.5",
            stroke="#35414f", width=3.2))
