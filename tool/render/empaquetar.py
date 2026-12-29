"""Pasa los renders a assets: piezas en WebP con alfa y planes sobre su fondo.

    python tool/render/empaquetar.py <carpeta de renders>
"""
import pathlib
import sys

from PIL import Image, ImageFilter

SRC, ROOT = pathlib.Path(sys.argv[1]), pathlib.Path(__file__).resolve().parents[2] / "assets"
# El nombre de estos archivos está guardado en los grupos ya creados: no se cambia.
PLANS = {
    "disco": ("disco", (74, 12, 58), (12, 10, 34)), "montana": ("paisaje", (92, 48, 28), (14, 28, 52)),
    "cine": ("cine", (86, 18, 16), (20, 8, 10)), "cena": ("Cena", (92, 32, 28), (28, 8, 18)),
    "arte": ("pintura", (16, 66, 68), (52, 14, 34)), "deporte": ("deportes", (18, 62, 34), (8, 22, 44)),
}
(ROOT / "mercurio").mkdir(exist_ok=True)
for f in sorted(SRC.glob("*.png")):
    im = Image.open(f).convert("RGBA")
    if f.stem not in PLANS:
        im.resize((640, 640), Image.LANCZOS).save(ROOT / "mercurio" / f"{f.stem}.webp", quality=90, method=6)
        continue
    name, a, b = PLANS[f.stem]
    n = 720
    bg = Image.new("RGB", (2, 2))
    bg.putdata([a, tuple((x + y) // 2 for x, y in zip(a, b)), tuple((x * 2 + y * 3) // 6 for x, y in zip(a, b)), b])
    bg = bg.resize((n, n), Image.BICUBIC).convert("RGBA")
    piece = im.resize((620, 620), Image.LANCZOS)
    shadow = Image.new("RGBA", (n, n))
    shadow.paste((0, 0, 0, 150), (50, 96), piece.getchannel("A").point(lambda v: v * 150 // 255))
    bg.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(30)))
    bg.alpha_composite(piece, (50, 46))
    bg.convert("RGB").quantize(256, dither=Image.Dither.FLOYDSTEINBERG).save(ROOT / "images" / f"{name}.png", optimize=True)
