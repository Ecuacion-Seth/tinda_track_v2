"""Draw the TindaTrack icon (awning over a barcode T) in a 120-unit design grid.

Usage: python make_icons.py <assets_dir>
Writes icon.png, icon_foreground.png, icon_monochrome.png and logo.svg.
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw

TEAL, AMBER, CORAL, WHITE, MINT = "#0F6E56", "#FAC775", "#D85A30", "#FFFFFF", "#9FE1CB"

# Artwork in design units (120 x 120 grid). Each entry: (kind, color, geometry).
ART = [
    ("poly", AMBER, [(20, 20), (100, 20), (107, 42), (13, 42)]),
    ("poly", CORAL, [(31, 20), (42, 20), (39, 42), (26, 42)]),
    ("poly", CORAL, [(54, 20), (66, 20), (66, 42), (54, 42)]),
    ("poly", CORAL, [(78, 20), (89, 20), (94, 42), (81, 42)]),
] + [
    ("circle", CORAL if x in (32.5, 60, 87.5) else AMBER, (x, 42, 6))
    for x in (19, 32.5, 46, 60, 74, 87.5, 101)
] + [
    ("rrect", WHITE, (28, 58, 92, 69, 3)),
    ("rrect", WHITE, (48, 73, 53, 103, 1)),
    ("rrect", WHITE, (56, 73, 59, 103, 1)),
    ("rrect", WHITE, (62, 73, 69, 103, 1)),
    ("rrect", MINT, (72, 73, 74, 103, 1)),
]


def render(size, scale, offset, background=True, mono=None, ss=4):
    """scale = px per design unit at final size; offset = (dx, dy) in final px."""
    S = size * ss
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    k = scale * ss
    ox, oy = offset[0] * ss, offset[1] * ss
    P = lambda x, y: (ox + x * k, oy + y * k)
    if background:
        d.rounded_rectangle([P(0, 0), P(120, 120)], radius=27 * k, fill=TEAL)
    for kind, color, g in ART:
        c = mono or color
        if kind == "poly":
            d.polygon([P(*p) for p in g], fill=c)
        elif kind == "circle":
            x, y, r = g
            d.ellipse([P(x - r, y - r), P(x + r, y + r)], fill=c)
        else:
            x0, y0, x1, y1, r = g
            d.rounded_rectangle([P(x0, y0), P(x1, y1)], radius=r * k, fill=c)
    return img.resize((size, size), Image.LANCZOS)


def svg():
    out = ['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 120 120">',
           f'  <rect width="120" height="120" rx="27" fill="{TEAL}"/>']
    for kind, color, g in ART:
        if kind == "poly":
            pts = " ".join(f"{x},{y}" for x, y in g)
            out.append(f'  <polygon points="{pts}" fill="{color}"/>')
        elif kind == "circle":
            out.append(f'  <circle cx="{g[0]}" cy="{g[1]}" r="{g[2]}" fill="{color}"/>')
        else:
            x0, y0, x1, y1, r = g
            out.append(f'  <rect x="{x0}" y="{y0}" width="{x1 - x0}" height="{y1 - y0}" rx="{r}" fill="{color}"/>')
    out.append("</svg>\n")
    return "\n".join(out)


def main(dest):
    dest = Path(dest)
    N = 1024
    # Full icon (legacy launchers, README, store listing).
    render(N, N / 120, (0, 0)).save(dest / "icon.png")
    # Adaptive foreground: artwork only, centred, sized to sit inside the
    # visible area after the inset, so round/squircle/teardrop masks never clip it.
    bx0, by0, bx1, by1 = 13, 20, 107, 103  # artwork bounding box
    scale = 8.6  # flutter_launcher_icons wraps this layer in a 16% inset, so fill the canvas; farthest point (awning top corner, 57.6 units from centre) stays inside the inscribed circle
    cx, cy = (bx0 + bx1) / 2, (by0 + by1) / 2
    off = (N / 2 - cx * scale, N / 2 - cy * scale)
    render(N, scale, off, background=False).save(dest / "icon_foreground.png")
    # Monochrome layer for Android 13+ themed icons (system tints it).
    render(N, scale, off, background=False, mono="#FFFFFF").save(dest / "icon_monochrome.png")
    (dest / "logo.svg").write_text(svg(), encoding="utf-8")
    print("wrote", *sorted(p.name for p in dest.glob("icon*.png")), "logo.svg")


if __name__ == "__main__":
    main(sys.argv[1])
