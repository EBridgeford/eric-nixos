# Draws the three desktop wallpapers from the stylix palette.
# Gradients are computed in float and dithered by about one 8-bit step, so the
# dark sky doesn't band. Usage: wallpapers.py COLORS.json OUTDIR

import json
import os
import sys

import numpy as np
from PIL import Image

W, H = 3840, 2160
HORIZON = 0.60  # where the sky meets the farthest ridge, as a fraction of the height


def mix(a, b, t):
    return a * (1.0 - t) + b * t


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def skyline(rng, base, amp):
    """Smooth ridge top as a pixel row per column, built from a few slow sines."""
    u = np.linspace(0.0, 1.0, W)
    s = np.zeros(W)
    for k in range(4):
        f = rng.uniform(0.5, 1.2) * (k + 1) ** 0.85
        a = rng.uniform(0.6, 1.0) / (k + 1) ** 1.2
        p = rng.uniform(0.0, 2 * np.pi)
        s += a * np.sin(2 * np.pi * f * u + p)
    s /= np.abs(s).max()
    # A power gives narrow summits and broad valleys, which reads as mountains rather than dunes.
    v = ((s + 1.0) / 2.0) ** 2.2
    return (base + amp * (0.5 - v)) * H


def draw(p):
    rng = np.random.default_rng(p["seed"])
    yy = (np.arange(H, dtype=np.float32) + 0.5)[:, None]
    xx = (np.arange(W, dtype=np.float32) + 0.5)[None, :]

    t = np.clip(yy / (HORIZON * H), 0.0, 1.0)
    sky = mix(p["top"], p["hor"], smoothstep(0.0, 1.0, t)[..., None])
    img = np.repeat(sky.astype(np.float32), W, axis=1)

    if p.get("glow_amt"):
        g = p["glow_amt"] * np.exp(-(((yy / H) - p["glow_y"]) / p["glow_w"]) ** 2)
        img += g[..., None] * p["glow"]

    if p.get("moon") is not None:
        mx, my, mr = 0.78 * W, 0.24 * H, 0.030 * H
        d2 = (xx - mx) ** 2 + (yy - my) ** 2
        halo = np.exp(-d2 / (2 * (0.16 * H) ** 2))
        img += (0.10 * halo)[..., None] * p["halo"]
        disc = 1.0 - smoothstep(mr - 1.5, mr + 1.5, np.sqrt(d2))
        img = mix(img, p["moon"], disc[..., None])

    for _ in range(p.get("stars", 0)):
        sx = rng.uniform(0, W)
        sy = rng.uniform(0, 0.5 * H)
        amp = rng.uniform(0.15, 0.45)
        sigma = rng.uniform(0.7, 1.3)
        r = int(4 * sigma) + 1
        x0, x1 = max(0, int(sx) - r), min(W, int(sx) + r + 1)
        y0, y1 = max(0, int(sy) - r), min(H, int(sy) + r + 1)
        gx = np.exp(-((np.arange(x0, x1) + 0.5 - sx) ** 2) / (2 * sigma**2))
        gy = np.exp(-((np.arange(y0, y1) + 0.5 - sy) ** 2) / (2 * sigma**2))
        img[y0:y1, x0:x1] += (amp * np.outer(gy, gx))[..., None] * p["star"]

    n = p["layers"]
    for i in range(n):
        f = i / (n - 1)  # 0 is the farthest ridge, 1 the nearest
        h = skyline(rng, 0.42 + 0.44 * f, 0.13 + 0.04 * f)[None, :]
        # Haze hugging the top of each ridge, thinning upward.
        above = np.maximum(h - yy, 0.0)
        haze = p["haze"] * (1.0 - 0.5 * f) * np.exp(-above / (0.08 * H))
        img = mix(img, p["fog"], haze[..., None])
        edge = smoothstep(-1.5, 1.5, yy - h)
        img = mix(img, mix(p["far"], p["near"], f), edge[..., None])

    dither = rng.random((H, W, 3), dtype=np.float32) - rng.random((H, W, 3), dtype=np.float32)
    return np.clip(np.rint(img * 255.0 + dither), 0, 255).astype(np.uint8)


def themes(c):
    def m(a, b, t):
        return mix(c[a], c[b], t)

    return {
        "dusk": dict(
            seed=11, layers=6,
            top=m("base00", "base0D", 0.10),
            hor=m("base00", "base0D", 0.20),
            glow=c["base09"], glow_amt=0.12, glow_y=0.46, glow_w=0.10,
            fog=m("base0D", "base05", 0.08), haze=0.24,
            far=m("base00", "base0D", 0.30), near=m("base00", "base01", 0.5),
        ),
        "mist": dict(
            seed=12, layers=6,
            top=m("base02", "base03", 0.15),
            hor=m("base02", "base03", 0.30),
            fog=m("base03", "base05", 0.12), haze=0.45,
            far=m("base02", "base03", 0.40), near=m("base00", "base02", 0.25),
        ),
        "night": dict(
            seed=13, layers=6,
            top=c["base01"],
            hor=m("base00", "base02", 0.35),
            moon=m("base05", "base00", 0.12), halo=m("base0D", "base05", 0.5),
            stars=120, star=c["base05"],
            fog=m("base02", "base03", 0.3), haze=0.35,
            far=m("base01", "base03", 0.35), near=m("base00", "base01", 0.5),
        ),
    }


def main():
    colors_path, outdir = sys.argv[1], sys.argv[2]
    with open(colors_path) as fh:
        raw = json.load(fh)
    c = {k: np.array([int(v[i:i + 2], 16) for i in (1, 3, 5)], np.float32) / 255.0
         for k, v in raw.items() if k.startswith("base")}
    os.makedirs(outdir, exist_ok=True)
    for name, params in themes(c).items():
        out = draw(params)
        Image.fromarray(out).save(os.path.join(outdir, name + ".png"), compress_level=9)
        luma = (0.2126 * out[..., 0] + 0.7152 * out[..., 1] + 0.0722 * out[..., 2]) / 255.0
        print(f"{name}: mean luma {luma.mean():.3f}", file=sys.stderr)


if __name__ == "__main__":
    main()