#!/usr/bin/env python3
"""WCAG contrast of labels in the resting view, from the rendered pixels, video light off against on.

Ink is the 3rd percentile of luminance in the label's box by day (97th by night), background the median.
Thin antialiased glyphs make this lower than the nominal colour pair; it is the same method for every picture.
Writes out/contrast.json.
"""
import json, subprocess
from pathlib import Path
import numpy as np

OUT = Path(__file__).resolve().parent.parent / "out"
W, H = 1920, 1080
BOXES = {  # x0, y0, x1, y1 in the 1920x1080 resting view; farthest from the screen first
    "SHOWN TO DECK 3 (helper)": (152, 806, 360, 830),
    "CALLSIGN (label)": (152, 366, 280, 390),
    "Midnight Drive (typed)": (190, 464, 392, 490),
    "NOW PLAYING (under the screen)": (1188, 853, 1348, 878),
}


def luminance(path):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(path), "-f", "rawvideo", "-pix_fmt", "rgb24", "-"],
                         capture_output=True, check=True).stdout
    c = np.frombuffer(raw, np.uint8).reshape(H, W, 3) / 255.0
    lin = np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
    return lin @ np.array([0.2126, 0.7152, 0.0722])


def ratios(path, night):
    lum = luminance(path)
    r = {}
    for name, (x0, y0, x1, y1) in BOXES.items():
        box = lum[y0:y1, x0:x1]
        ink = np.percentile(box, 97 if night else 3)
        bg = np.median(box)
        hi, lo = max(ink, bg), min(ink, bg)
        r[name] = (float((hi + 0.05) / (lo + 0.05)), float(bg))
    return r


def main():
    res = {}
    for t in ("day", "night"):
        night = t == "night"
        off = ratios(OUT / f"rt/rest-{t}-B-nolight.png", night)
        film_off = ratios(OUT / f"cycles/rest-{t}-nolight.png", night)
        film_on = ratios(OUT / f"cycles/rest-{t}.png", night)
        frames = [ratios(f, night) for f in sorted((OUT / f"frames/video-B-{t}").glob("*.png"))]
        res[t] = {n: {"film_off": round(film_off[n][0], 2), "film_on": round(film_on[n][0], 2),
                      "off": round(off[n][0], 2),
                      "on_min": round(min(f[n][0] for f in frames), 2), "on_max": round(max(f[n][0] for f in frames), 2),
                      "background_gain_max": round(max(f[n][1] for f in frames) / off[n][1], 3)} for n in BOXES}
    (OUT / "contrast.json").write_text(json.dumps(res, indent=1))
    print(json.dumps(res, indent=1))


if __name__ == "__main__":
    main()
