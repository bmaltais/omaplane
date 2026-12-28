#!/usr/bin/env python3
"""Screen pixel of a point of a slab's window, mirroring View::matrix in main.rs.
usage: aim.py SLAB U V TILT TURN ZOOM   (U,V: window pixels; 1920x1080 host window)"""
import math, sys

W, H, FOV = 1920, 1080, 0.7
even = lambda n: n & ~1
RECTS = [(-W // 2 + W // 40, -H // 2 + H // 14), (W // 2 - W // 40 - even(W * 36 // 100), -H // 2 + H // 14)]

def rot(p, pitch, yaw):
    x, y, z = p
    y, z = y * math.cos(pitch) - z * math.sin(pitch), y * math.sin(pitch) + z * math.cos(pitch)
    x, z = x * math.cos(yaw) + z * math.sin(yaw), -x * math.sin(yaw) + z * math.cos(yaw)
    return (x, y, z)

def screen(x, y, z, tilt, turn, zoom):
    pitch, yaw = math.radians(30) if tilt else 0.0, 0.35 if turn else 0.0
    dist = H / 2 / math.tan(FOV / 2) * zoom * (1.1 if tilt else 1.0)
    eye, up = rot((0, 0, dist), pitch, yaw), rot((0, 1, 0), pitch, yaw)
    dot = lambda a, b: sum(i * j for i, j in zip(a, b))
    cross = lambda a, b: (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])
    f = tuple(-c / dist for c in eye)
    s = cross(f, up)
    u = cross(s, f)
    r = (x - eye[0], -y - eye[1], z - eye[2])
    k = 1 / math.tan(FOV / 2) / dot(f, r)
    return ((dot(s, r) * k / (W / H) + 1) / 2 * W, (1 - dot(u, r) * k) / 2 * H)

if __name__ == "__main__":
    slab, u, v, tilt, turn, zoom = int(sys.argv[1]), *map(float, sys.argv[2:7])
    rx, ry = RECTS[slab]
    print(*(round(c) for c in screen(rx + u, ry + v, 0, tilt, turn, zoom)))
