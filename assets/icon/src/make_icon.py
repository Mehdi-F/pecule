"""Génère l'icône de Pécule, style « Billet » : un « P » à l'encre sur un billet vert-de-gris,
avec la rosace guillochée et le fil de sécurité aux couleurs des billets en euros.

Usage : python3 make_icon.py <dossier de sortie> <police BigShoulders-ExtraBold.ttf>
Écrit icon, background, foreground, monochrome (.svg + .png 1024 px) et ic_stat_pecule.png (96 px).
"""
import math
import sys
from pathlib import Path

import cairosvg
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.ttLib import TTFont

OUT = Path(sys.argv[1])
FONT = sys.argv[2]
OUT.mkdir(parents=True, exist_ok=True)

PAPER = "#D8E2DA"
INK = "#1B2A33"
LINE = "#B9C4BB"
NOTES = ["#3A6EA8", "#D9822B", "#7E8A90", "#C2473D", "#B8932C", "#7A5A9E"]  # 20, 50, 5, 10, 200, 500 €
WEIGHTS = [34, 22, 10, 8, 7, 6]


def glyph_path(char, height, cx, cy):
    """Contour du caractère en chemin SVG, hauteur de capitale = height, centré en (cx, cy)."""
    font = TTFont(FONT)
    gs = font.getGlyphSet()
    name = font.getBestCmap()[ord(char)]
    cap = font["OS/2"].sCapHeight or font["head"].unitsPerEm * 0.7
    s = height / cap
    glyph = gs[name]
    # boîte englobante pour centrer
    from fontTools.pens.boundsPen import BoundsPen
    bp = BoundsPen(gs)
    glyph.draw(bp)
    x0, y0, x1, y1 = bp.bounds
    pen = SVGPathPen(gs)
    # repère SVG : y vers le bas
    tx = cx - (x0 + x1) / 2 * s
    ty = cy + (y0 + y1) / 2 * s
    glyph.draw(TransformPen(pen, (s, 0, 0, -s, tx, ty)))
    return pen.getCommands()


def hypo(big_r, r, d, cx, cy, radius, rot, steps):
    turns = r // math.gcd(big_r, r)
    n = steps * turns
    k = (big_r - r) + d
    pts = []
    for i in range(n + 1):
        t = 2 * math.pi * turns * i / n
        x = (big_r - r) * math.cos(t) + d * math.cos((big_r - r) / r * t)
        y = (big_r - r) * math.sin(t) - d * math.sin((big_r - r) / r * t)
        xr = x * math.cos(rot) - y * math.sin(rot)
        yr = x * math.sin(rot) + y * math.cos(rot)
        pts.append((cx + xr / k * radius, cy + yr / k * radius))
    return "M" + " L".join(f"{x:.1f} {y:.1f}" for x, y in pts)


def rosette(cx, cy, radius, width):
    # Anneaux guillochés : les courbes ne passent pas par le centre (d < R - r), ce qui laisse
    # des bandes ajourées lisibles même en petit.
    layers = [
        (96, 26, 34, 1.00, 0.00, "#3A6EA8", 0.75, 1.0),
        (96, 26, 44, 0.86, 0.21, "#3A6EA8", 0.45, 0.8),
        (60, 14, 20, 0.62, 0.40, "#D9822B", 0.80, 0.8),
        (60, 14, 26, 0.40, 0.90, "#3E8C5C", 0.85, 0.7),
    ]
    out = []
    for big_r, r, d, sc, rot, color, op, wf in layers:
        out.append(f'<path d="{hypo(big_r, r, d, cx, cy, radius * sc, rot, 90)}" fill="none" '
                   f'stroke="{color}" stroke-opacity="{op}" stroke-width="{width * wf:.1f}" stroke-linejoin="round"/>')
    return "\n".join(out)


def thread(x, w, y0, y1):
    total = sum(WEIGHTS)
    y = y0
    out = []
    for color, wt in zip(NOTES, WEIGHTS):
        h = (y1 - y0) * wt / total
        out.append(f'<rect x="{x}" y="{y:.1f}" width="{w}" height="{h + 0.5:.1f}" fill="{color}"/>')
        y += h
    return "\n".join(out)


def svg(body, size=1024):
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" viewBox="0 0 {size} {size}">{body}</svg>'


P_FULL = glyph_path("P", 520, 400, 520)
P_ADAPT = glyph_path("P", 390, 462, 512)


def ink_p(path):
    # liseré couleur papier autour du « P » pour le détacher de la rosace
    return (f'<path d="{path}" fill="none" stroke="{PAPER}" stroke-width="22" stroke-linejoin="round"/>'
            f'<path d="{path}" fill="{INK}"/>')


art_full = (
    f'<rect width="1024" height="1024" fill="{PAPER}"/>'
    + rosette(610, 512, 330, 5)
    + thread(770, 40, 0, 1024)
    + ink_p(P_FULL)
)
files = {
    # icône complète (anciens lanceurs, logo dans l'app) : billet aux coins arrondis
    "icon.svg": svg(
        '<defs><clipPath id="c"><rect width="1024" height="1024" rx="230"/></clipPath></defs>'
        f'<g clip-path="url(#c)">{art_full}</g>'
        f'<rect x="40" y="40" width="944" height="944" rx="196" fill="none" stroke="{LINE}" stroke-width="8"/>'
    ),
    # icône adaptative : fond (billet, rosace, fil) + premier plan (le « P » dans la zone sûre)
    "background.svg": svg(
        f'<rect width="1024" height="1024" fill="{PAPER}"/>' + rosette(590, 512, 245, 4.5) + thread(668, 30, 0, 1024)
    ),
    "foreground.svg": svg(ink_p(P_ADAPT)),
    # icône thématique Android 13+ : silhouette
    "monochrome.svg": svg(f'<path d="{P_ADAPT}" fill="#FFFFFF"/>'),
}
for name, data in files.items():
    (OUT / name).write_text(data)
    cairosvg.svg2png(bytestring=data.encode(), write_to=str(OUT / name.replace(".svg", ".png")),
                     output_width=1024, output_height=1024)

# Petite icône de notification (barre d'état) : un billet en silhouette blanche, rosace au centre-droit.
stat = svg(
    '<rect x="6" y="22" width="84" height="52" rx="6" fill="none" stroke="#FFFFFF" stroke-width="7"/>'
    '<circle cx="48" cy="48" r="13" fill="none" stroke="#FFFFFF" stroke-width="6"/>'
    '<circle cx="22" cy="48" r="5" fill="#FFFFFF"/>'
    '<circle cx="74" cy="48" r="5" fill="#FFFFFF"/>',
    size=96,
)
(OUT / "ic_stat_pecule.svg").write_text(stat)
cairosvg.svg2png(bytestring=stat.encode(), write_to=str(OUT / "ic_stat_pecule.png"), output_width=96, output_height=96)
print("ok", sorted(p.name for p in OUT.iterdir()))
