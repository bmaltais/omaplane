#!/usr/bin/env python3
# aim.py SLABX W H U V TILT YAW ZOOM : the screen pixel where the host draws point (U,V) of a hosted window.
# The same pinhole camera as Main.qml: vertical field of view 40, orbiting the middle of the plane.
import math, sys
slabx, w, h, u, v, tilt, yaw, zoom = map(float, sys.argv[1:9])
W, H = 1920, 1080
f = (H / 2) / math.tan(math.radians(20))
X, Y, Z = slabx - w // 2 + u, h // 2 - v, 0.0
# Undo the camera node's rotation (Qt applies yaw after pitch: R = Ry(yaw) * Rx(-tilt)).
a = math.radians(-yaw)
X, Z = X * math.cos(a) + Z * math.sin(a), -X * math.sin(a) + Z * math.cos(a)
a = math.radians(tilt)
Y, Z = Y * math.cos(a) - Z * math.sin(a), Y * math.sin(a) + Z * math.cos(a)
depth = f * zoom - Z
print(round(W / 2 + f * X / depth - 0.5), round(H / 2 - f * Y / depth - 0.5))
