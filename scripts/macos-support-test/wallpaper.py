#!/usr/bin/env python3
"""The wallpaper of the test PC, as SVG: mountains at dusk. Its colour and its fine lines show
whether the glass of a window blurs what is behind it."""
import math
import random

random.seed(27)
W, H = 1920, 1080
out = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}"><defs><linearGradient id="s" x1="0" y1="0" x2="0" y2="1">'
       '<stop offset="0" stop-color="#1b1147"/><stop offset=".45" stop-color="#7a2f8f"/><stop offset=".75" stop-color="#f0717a"/>'
       f'<stop offset="1" stop-color="#ffc56b"/></linearGradient></defs><rect width="{W}" height="{H}" fill="url(#s)"/>']
out += [f'<circle cx="{random.random() * W:.0f}" cy="{random.random() * 480:.0f}" r="{random.uniform(.8, 2.6):.1f}" fill="#fff"/>' for _ in range(260)]
out.append('<circle cx="1180" cy="520" r="120" fill="#ffe3a8"/>')
for base, height, colour, edge in ((600, 150, "#a8447f", "#ffb3a0"), (710, 130, "#6d2f78", "#e08aa0"),
                                   (830, 110, "#3f2163", "#a566a8"), (950, 80, "#1d123d", "#6a4a90")):
    phase = [random.uniform(0, 6.28) for _ in range(5)]
    points = [(x, base - height * sum(math.sin(x / 1920 * 6.28 * f + p) / f for f, p in zip((1.3, 2.9, 7, 17, 41), phase)) * .8)
              for x in range(0, W + 8, 8)]
    line = " ".join(f"{x},{y:.1f}" for x, y in points)
    out.append(f'<polygon points="0,{H} {line} {W},{H}" fill="{colour}"/><polyline points="{line}" fill="none" stroke="{edge}" stroke-width="3"/>')
print("\n".join(out) + "</svg>")
