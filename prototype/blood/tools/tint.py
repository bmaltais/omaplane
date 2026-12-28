#!/usr/bin/env python3
"""tint.py < picture.ppm: how much of a screenshot is green and how much blue, lit or in shadow. A test tool.
Prints "GREEN SHADED BLUE": pixels of one of the two hues at any brightness, and the green ones below full."""
import sys

data = sys.stdin.buffer.read()
# P6, width height, 255: three lines
head = data.split(b"\n", 3)
pixels = head[3]
green = shaded = blue = 0
for r, g, b in zip(pixels[0::3], pixels[1::3], pixels[2::3]):
    if g > 60 and r * 3 < g and b * 3 < g:
        green += 1
        shaded += g < 250
    elif b > 60 and r * 3 < b and g * 3 < b:
        blue += 1
print(green, shaded, blue)
