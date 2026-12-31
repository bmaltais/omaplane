#!/usr/bin/env python3
"""The film's sound:   mix.py OUT.wav MUSIC.wav SECONDS LIVE_TAKE.mp4 AT OVER
MUSIC lies under the whole film. LIVE_TAKE was recorded with its sound, the desk's music app playing MUSIC from a
stream; it begins at AT in the film and dissolves into the next part over OVER s. Where the app is heard the film's
own music gives way to it, at the same place in the piece, so that there is no seam and what the console does to
the app is heard; after it the film goes on from where the app got to. Needs numpy and ffmpeg."""
import subprocess
import sys
import wave

import numpy as np

R = 48000


def read(path):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-vn", "-ac", "2", "-ar", str(R), "-f", "f32le", "-"],
                         check=True, capture_output=True).stdout
    return np.frombuffer(raw, np.float32).reshape(-1, 2).astype(np.float64)


def places(take, music):
    """For each second of the take that is the music and little else: (its start, where in the music it is)."""
    m = music.mean(axis=1)
    energy = np.concatenate([[0.0], np.cumsum(m**2)])
    size = 1 << int(np.ceil(np.log2(len(m) + R)))
    spectrum = np.fft.rfft(m, size)
    found = []
    for at in range(0, len(take) - R, R):
        second = take[at:at + R].mean(axis=1)
        dot = np.fft.irfft(spectrum * np.conj(np.fft.rfft(second, size)), size)[:len(m) - R]
        under = np.sqrt(np.maximum(energy[R:R + len(dot)] - energy[:len(dot)], 0.0))
        likeness = np.where(under > 0.5, dot / (under * np.linalg.norm(second) + 1e-12), 0.0)
        best = int(np.argmax(likeness))
        if likeness[best] > 0.9:
            found.append((at, best))
    return found


def ramp(length, up_from, over):
    """0 before sample `up_from`, 1 from `over` samples later."""
    return np.clip((np.arange(length) - up_from) / max(over, 1), 0.0, 1.0)


def main():
    out, music_path, seconds, take_path, at, over = sys.argv[1:7]
    length, start, dissolve = int(float(seconds) * R), int(float(at) * R), int(float(over) * R)
    music, take = read(music_path), read(take_path)
    found = places(take, music)
    if not found:
        sys.exit("the music is nowhere in the take's sound")
    first, last = found[0][1] - found[0][0], found[-1][1] - found[-1][0]
    # where the app sets in: the first 20 ms of the take that are the music at that place
    onset = found[0][0]
    step = R // 50
    for i in range(max(found[0][0] - 2 * R, 0), found[0][0], step):
        piece = music[i + first:i + first + step]
        if np.linalg.norm(take[i:i + step] - piece) < 0.3 * np.linalg.norm(piece):
            onset = i
            break
    end = start + len(take)

    def under(shift):
        place = np.clip(np.arange(length) + shift - start, 0, len(music) - 1)
        return music[place]

    gives_way = ramp(length, start + onset, R // 10) - ramp(length, end - dissolve, dissolve)
    switch = ramp(length, (start + onset + end) // 2, 1)[:, None]
    sound = (under(first) * (1 - switch) + under(last) * switch) * (1 - gives_way)[:, None]
    live = np.zeros((length, 2))
    take = take[:max(length - start, 0)]
    live[start:start + len(take)] = take
    live *= (ramp(length, start, dissolve) - ramp(length, end - dissolve, dissolve))[:, None]
    sound += live
    sound *= (ramp(length, 0, R) - ramp(length, length - 2 * R, 2 * R))[:, None]
    print(f"app heard from {(start + onset) / R:.2f} s; music in the take {(first - start) / R:.3f} s ahead of the film's, "
          f"after it {(last - start) / R:.3f} s")
    with wave.open(out, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(R)
        w.writeframes((np.clip(sound, -1.0, 1.0) * 32767).astype("<i2").tobytes())


main()
