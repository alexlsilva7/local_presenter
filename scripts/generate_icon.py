"""Regenerate the Apresentaqui Windows and browser icons with Pillow."""

from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
INDIGO = '#4438CF'
CYAN = '#57F1F4'


def icon(size, *, compact=False, maskable=False):
    scale = 12
    image = Image.new('RGBA', (64 * scale, 64 * scale))
    draw = ImageDraw.Draw(image)

    def rect(x, y, w, h, color, radius=0):
        points = tuple(round(v * scale) for v in (x, y, x + w, y + h))
        draw.rounded_rectangle(points, radius=round(radius * scale), fill=color)

    shape = (
        [(9, 12, 40, 27, CYAN, 6), (15, 18, 28, 15, INDIGO, 2),
         (18, 23, 34, 29, INDIGO, 0), (24, 29, 32, 22, CYAN, 4)]
        if compact else
        [(8, 11, 43, 30, CYAN, 8), (13.5, 16.5, 32, 19, INDIGO, 2.5),
         (16.5, 20.5, 35, 32, INDIGO, 0), (22, 26, 35, 25, CYAN, 6)]
    )
    rect(0, 0, 63.9, 63.9, INDIGO, 0 if maskable else 14)
    for x, y, w, h, fill, radius in shape:
        if maskable:
            x, y, w, h, radius = 8 + .75 * x, 8 + .75 * y, .75 * w, .75 * h, .75 * radius
        rect(x, y, w, h, fill, radius)
    return image.resize((size, size), Image.Resampling.LANCZOS)


for size in (192, 512):
    icon(size).save(ROOT / 'web' / 'icons' / f'Icon-{size}.png')
    icon(size, maskable=True).save(ROOT / 'web' / 'icons' / f'Icon-maskable-{size}.png')
icon(32).save(ROOT / 'web' / 'favicon.png')
sizes = (16, 20, 24, 32, 40, 48, 64, 96, 128, 256)
icon(256).save(
    ROOT / 'windows' / 'runner' / 'resources' / 'app_icon.ico',
    sizes=[(size, size) for size in sizes],
    append_images=[icon(size, compact=size <= 24) for size in sizes[:-1]],
)
