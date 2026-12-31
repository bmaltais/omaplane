#!/usr/bin/env python3
"""Writes the Glass look's own pictures (folders, bin, pages) as SVG beside this file.

    python3 -I looks/icons/glass/make.py

Drawn from nothing for omaplane, under the repository's licence (../../../LICENSE): no other system's artwork is
traced, copied or sampled. A canvas is 64 units square: a folder takes 59 x 47.5 of it, the bin 47.5 x 53, a page
44 x 56 (the dock's own three are drawn fuller, below). Light comes from above. The desk loads them at 32, 64 and 128 px, so nothing that matters is under 2 units.
"""
from pathlib import Path

HERE = Path(__file__).resolve().parent


def gradient(name, stops, across=False):
    to = 'x2="1" y2="0"' if across else 'x2="0" y2="1"'
    inner = "".join(f'<stop offset="{at}" stop-color="{colour}" stop-opacity="{alpha}"/>' for at, colour, alpha in stops)
    return f'<linearGradient id="{name}" x1="0" y1="0" {to}>{inner}</linearGradient>'


def shadow(shape, blur=1.3, alpha=0.28):
    """`shape` (without fill) as a soft shadow."""
    return (f'<filter id="soft" x="-20%" y="-20%" width="140%" height="140%">'
            f'<feGaussianBlur stdDeviation="{blur}"/></filter>'
            f'<g filter="url(#soft)" fill="#10243a" opacity="{alpha}">{shape}</g>')


def path(d, fill="none", stroke=None, width=1.0, alpha=1.0, extra=""):
    line = f' stroke="{stroke}" stroke-width="{width}" stroke-linecap="round" stroke-linejoin="round"' if stroke else ""
    faint = f' opacity="{alpha}"' if alpha != 1.0 else ""
    return f'<path d="{d}" fill="{fill}"{line}{faint}{extra}/>'


def rect(x, y, w, h, fill, r=0.0, alpha=1.0, extra=""):
    faint = f' opacity="{alpha}"' if alpha != 1.0 else ""
    return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="{fill}"{faint}{extra}/>'


def picture(name, body, view="0 0 64 64"):
    (HERE / f"{name}.svg").write_text(
        f'<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="{view}">\n'
        "<!-- omaplane's own drawing, made by make.py -->\n" + "\n".join(body) + "\n</svg>\n")


# Folders: a darker back with a low tab, the edge of a sheet, and a lighter flap.

BACK = ("M2.5 13 Q2.5 8.25 7.25 8.25 H21.5 C26.5 8.25 26.8 13 31.8 13 H56.75 Q61.5 13 61.5 17.75 "
        "V51 Q61.5 55.75 56.75 55.75 H7.25 Q2.5 55.75 2.5 51 Z")


def folder(name, sign="", view="0 0 64 64"):
    picture(name, [
        "<defs>",
        gradient("back", [(0, "#4aa3dc", 1), (1, "#2673b4", 1)]),
        gradient("flap", [(0, "#8ad2f6", 1), (0.55, "#66bdf0", 1), (1, "#449fe0", 1)]),
        "</defs>",
        shadow(rect(3, 14, 58, 43.5, "#10243a", 5), 1.4, 0.34),
        path(BACK, "url(#back)"),
        path("M7.6 9.2 H21.4 C26.2 9.2 26.6 14 31.8 14 H56.6", stroke="#bfe6fb", width=0.9, alpha=0.55),
        rect(6, 17, 52, 8, "#f6fbff", 2),
        rect(2.5, 20, 59, 35.75, "url(#flap)", 4.75),
        path("M4.5 21.8 Q5.4 20.7 7.25 20.7 H56.75 Q58.6 20.7 59.5 21.8", stroke="#dff4ff", width=1.0, alpha=0.75),
        path("M6 54.9 H58", stroke="#2a78b8", width=1.2, alpha=0.55),
        sign,
    ], view)


def pressed(d):
    """A sign pressed into the flap: a light edge under a darker line."""
    return (path(d, stroke="#d8f1ff", width=2.8, alpha=0.7, extra=' transform="translate(0 1.1)"')
            + path(d, stroke="#2474b4", width=2.8, alpha=0.7))


# The dock draws a picture on 52 px of a 64 px tile (room that an app's rounded square does not fill), so the three
# pictures only the dock shows take more of their canvas: they stand there nearly as large as a folder on the desktop.
DOCK_FOLDER = "1.5 2 61 61"
DOCK_BIN = "3.25 2.75 57.5 57.5"


# An arrow that drops into a tray.
folder("folder", "")
folder("folder-download", pressed("M32 27.5 V40.5 M26 35 L32 41 L38 35 M21 42 V47.5 H43 V42"), DOCK_FOLDER)


# The bin: a pail of fluted, see-through glass with a metal lip.

PAIL = "M9 11 L14.2 53.2 Q14.6 56.4 18 57.2 Q24.5 58.7 32 58.7 Q39.5 58.7 46 57.2 Q49.4 56.4 49.8 53.2 L55 11"


def sheet(points, fill, folds=""):
    return (path(f"M{points} Z", fill, "#7d8a98", 0.8, extra=' stroke-opacity="0.8"')
            + (path(folds, stroke="#8f9cab", width=0.8, alpha=0.75) if folds else ""))


RUBBISH = '<g transform="translate(0 1.4)">' + "".join([
    sheet("11 18 L11.5 7 L19 1.8 L27.5 6 L28 18 L19 23", "#ffffff", "M11.5 7 L20 11.5 L27.5 6 M20 11.5 L19 23"),
    sheet("34 6 L47 2.2 L53.5 10 L49 23 L36 21", "#7fbbe8", "M47 2.2 L44 13 L53.5 10 M44 13 L36 21"),
    sheet("22.5 11 L32 3.2 L42 7.5 L44 19 L34 27 L24 23", "#f3c95c", "M32 3.2 L33.5 14.5 L44 19 M33.5 14.5 L24 23"),
    sheet("15 26 L27 19 L37 27 L33 40 L19 39", "#e98d78", "M27 19 L26 30 L19 39 M26 30 L37 27"),
    sheet("31 29 L42 20 L50 28 L46 43 L34 42", "#eef1f4", "M42 20 L40 32 L50 28 M40 32 L34 42"),
    sheet("18 40 L30 35 L45 41 L46 53 L32 56 L19 52", "#f7f8fa", "M30 35 L31 46 L19 52 M31 46 L46 53"),
]) + "</g>"


def ribs(share=1.0):
    out = []
    for top, bottom in [(14.5, 18.6), (21, 23.8), (28, 29.2), (36, 34.8), (43, 40.2), (49.5, 45.4)]:
        out.append(path(f"M{top} 18.5 L{bottom} 52.5", stroke="#6f8193", width=1.5, alpha=0.42 * share))
        out.append(path(f"M{top + 1.6} 18.5 L{bottom + 1.5} 52.5", stroke="#ffffff", width=1.2, alpha=0.75 * share))
    return "".join(out)


def bin_picture(name, inside=""):
    glass = 0.62 if inside else 1.0
    picture(name, [
        "<defs>",
        gradient("glass", [(0, "#aebdca", 0.92), (0.17, "#f4f8fb", 0.66), (0.5, "#cfdae4", 0.50),
                           (0.82, "#eef4f8", 0.66), (1, "#9aabba", 0.92)], across=True),
        gradient("lip", [(0, "#ffffff", 1), (1, "#b4c0cb", 1)]),
        gradient("foot", [(0, "#eef2f5", 0.9), (1, "#a5b3c0", 0.95)]),
        "</defs>",
        shadow('<ellipse cx="32" cy="56.5" rx="20" ry="4"/>', 1.5, 0.4),
        # the far side of the mouth, dark inside
        '<ellipse cx="32" cy="11" rx="23" ry="5.4" fill="#62717f" opacity="0.62"/>',
        inside,
        path(PAIL + " Q50 16.4 32 16.4 Q14 16.4 9 11 Z", "url(#glass)", alpha=glass),
        ribs(glass),
        path("M14 51.5 Q32 55.6 50 51.5 L49.8 53.2 Q49.4 56.4 46 57.2 Q39.5 58.7 32 58.7 Q24.5 58.7 18 57.2 "
             "Q14.6 56.4 14.2 53.2 Z", "url(#foot)"),
        path(PAIL, stroke="#566676", width=1.2, alpha=0.75),
        # the lip: the far half, then the near half over what is inside
        path("M9 11 C9 3.9 55 3.9 55 11", stroke="#657584", width=1.2, alpha=0.0 if inside else 0.9),
        path("M9 11 C9 18.2 55 18.2 55 11", stroke="#5f6f7f", width=3.8, alpha=0.85),
        path("M9 11 C9 18.2 55 18.2 55 11", stroke="url(#lip)", width=2.2),
    ], DOCK_BIN)


bin_picture("bin-empty")
bin_picture("bin-full", RUBBISH)


# Pages: white with a turned corner; what is on one says its kind.

PAGE = "M13.5 4 H40 L54 18 V56.5 Q54 60 50.5 60 H13.5 Q10 60 10 56.5 V7.5 Q10 4 13.5 4 Z"


def page(name, content="", paper=("#ffffff", "#e9edf2")):
    picture(name, [
        "<defs>",
        gradient("paper", [(0, paper[0], 1), (1, paper[1], 1)]),
        gradient("fold", [(0, "#c3ccd6", 1), (1, "#f4f6f9", 1)]),
        "</defs>",
        shadow(path(PAGE, "#10243a", extra=' transform="translate(0 1.2)"'), 1.3, 0.34),
        path(PAGE, "url(#paper)", "#4a5a6e", 0.9, extra=' stroke-opacity="0.38"'),
        content,
        path("M40 4 L54 18 H43.5 Q40 18 40 14.5 Z", "url(#fold)", "#4a5a6e", 0.9, extra=' stroke-opacity="0.34"'),
    ])


def lines(rows, x=16, colour="#98a3b0"):
    return "".join(rect(x, y, w, 2.6, colour, 1.3) for y, w in rows)


page("page")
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
     + rect(27.3, 36.5, 9.4, 15, "#8d7038", 3.2) + rect(29.8, 43, 4.4, 6, "#f4ead2", 2),
     paper=("#fbf5e6", "#ecdfbd"))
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
