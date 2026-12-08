"""Render the Apresentaqui identity assets and application proofs.

Dependencies: Pillow, fonttools, qrcode, and zxing-cpp.
"""

from functools import lru_cache
from io import BytesIO
from pathlib import Path
from struct import pack

import qrcode
import zxingcpp
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.ttLib import TTFont
from PIL import Image, ImageDraw, ImageFont


OUT = Path(__file__).resolve().parent
FONT = OUT.parents[1] / 'assets' / 'fonts' / 'Inter.ttf'
INDIGO = '#4438CF'
CYAN = '#57F1F4'
INK = '#1B203B'
DARK = '#0D1229'
DARK_SURFACE = '#1B2139'
MUTED = '#525B7B'
DARK_TEXT = '#AEBADD'
BASE = '#F4F5FF'
PALE = '#E8E7FF'
BORDER = '#DADDF0'
WHITE = '#FFFFFF'
URL = 'http://192.168.1.20:8080/'
NAME = 'Apresentaqui'
WORDMARK_SIZE = 49.5
WORDMARK_WEIGHT = 700
WORDMARK_TRACKING = .023


@lru_cache
def font(size, weight):
    face = ImageFont.truetype(str(FONT), size)
    face.set_variation_by_axes([14, weight])
    return face


@lru_cache
def wordmark_font():
    family = TTFont(FONT)
    return (family.getGlyphSet(location={'opsz': 14, 'wght': WORDMARK_WEIGHT}),
            family.getBestCmap(), family['head'].unitsPerEm)


class Canvas:
    def __init__(self, width, height, color, scale=2):
        self.scale = scale
        self.image = Image.new('RGBA', (width * scale, height * scale), color)
        self.draw = ImageDraw.Draw(self.image)

    def coords(self, values):
        return tuple(round(value * self.scale) for value in values)

    def rect(self, x, y, w, h, color, radius=0, outline=None, stroke=1):
        self.draw.rounded_rectangle(
            self.coords((x, y, x + w, y + h)), radius=round(radius * self.scale),
            fill=color, outline=outline, width=max(1, round(stroke * self.scale)),
        )

    def line(self, points, color, width=1):
        self.draw.line(self.coords(points), fill=color, width=round(width * self.scale))

    def dot(self, x, y, r, color):
        self.draw.ellipse(self.coords((x - r, y - r, x + r, y + r)), fill=color)

    def text(self, x, y, content, size, color=INK, weight=400, anchor='lt'):
        self.draw.text(
            self.coords((x, y)), content, fill=color,
            font=font(round(size * self.scale), weight), anchor=anchor,
        )

    def paste(self, img, x, y, w, h):
        size = self.coords((w, h))
        if img.size != size:
            img = img.resize(size, Image.Resampling.LANCZOS)
        self.image.alpha_composite(img.convert('RGBA'), self.coords((x, y)))

    def save(self, name):
        self.image.convert('RGB').save(OUT / name, optimize=True)


def mark(size, back=INDIGO, front=INDIGO, tile=None, compact=False):
    art = Canvas(64, 64, (0, 0, 0, 0), scale=12)
    if tile:
        art.rect(0, 0, 63.9, 63.9, tile, 14)
    if compact:
        art.rect(9, 12, 40, 27, back, 6)
        art.rect(15, 18, 28, 15, (0, 0, 0, 0) if tile is None else tile, 2)
        art.rect(18, 23, 34, 29, (0, 0, 0, 0) if tile is None else tile)
        art.rect(24, 29, 32, 22, front, 4)
    else:
        art.rect(8, 11, 43, 30, back, 8)
        art.rect(13.5, 16.5, 32, 19, (0, 0, 0, 0) if tile is None else tile, 2.5)
        art.rect(16.5, 20.5, 35, 32, (0, 0, 0, 0) if tile is None else tile)
        art.rect(22, 26, 35, 25, front, 6)
    return art.image.resize((size, size), Image.Resampling.LANCZOS)


def lockup(art, x, y, size, dark=False):
    color = CYAN if dark else INDIGO
    art.paste(mark(round(size * art.scale), color, color), x, y, size, size)
    glyphs, cmap, units = wordmark_font()
    font_size = size * WORDMARK_SIZE / 64
    pen_x = x + 71 * size / 64
    for char in NAME:
        art.text(pen_x, y + 44 * size / 64, char, font_size,
                 WHITE if dark else INK, WORDMARK_WEIGHT, 'ls')
        advance = glyphs[cmap[ord(char)]].width / units - WORDMARK_TRACKING
        pen_x += font_size * advance


def vector_assets():
    # Explicit outlines keep the wordmark portable across editors and renderers.
    glyphs, cmap, units = wordmark_font()
    position = 0
    lettering = []
    for char in NAME:
        glyph = glyphs[cmap[ord(char)]]
        pen = SVGPathPen(glyphs)
        glyph.draw(pen)
        lettering.append(f'<path transform="translate({position:.2f} 0)" d="{pen.getCommands()}"/>')
        position += glyph.width - WORDMARK_TRACKING * units
    scale = WORDMARK_SIZE / units
    width = round(74 + scale * (position + .055 * units))
    back = ('M43 11a8 8 0 0 1 8 8v1.5h-5.5V19a2.5 2.5 0 0 0-2.5-2.5H16'
            'a2.5 2.5 0 0 0-2.5 2.5v14a2.5 2.5 0 0 0 2.5 2.5h.5V41H16'
            'a8 8 0 0 1-8-8V19a8 8 0 0 1 8-8Z')
    compact = ('M43 12a6 6 0 0 1 6 6v5h-6v-3a2 2 0 0 0-2-2H17'
               'a2 2 0 0 0-2 2v11a2 2 0 0 0 2 2h1v6h-3a6 6 0 0 1-6-6V18'
               'a6 6 0 0 1 6-6Z')

    def write(name, w, content):
        (OUT / name).write_text(
            f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} 64" '
            f'role="img" aria-label="Apresentaqui">\n{content}\n</svg>\n', encoding='utf-8',
        )

    def shapes(color):
        return f'<path fill="{color}" d="{back}"/>\n<rect x="22" y="26" width="35" height="25" rx="6" fill="{color}"/>'

    for name, symbol, letters in [('claro', INDIGO, INK), ('escuro', CYAN, WHITE), ('mono', '#000000', '#000000')]:
        word = f'<g fill="{letters}" transform="translate(71 44) scale({scale} {-scale})">\n'
        write(f'logo-{name}.svg', width, shapes(symbol) + '\n' + word + '\n'.join(lettering) + '\n</g>')
    write('simbolo.svg', 64, shapes(INDIGO))
    write('simbolo-compacto.svg', 64,
          f'<path fill="{INDIGO}" d="{compact}"/>\n<rect x="24" y="29" width="32" height="22" rx="4" fill="{INDIGO}"/>')


def export_icons():
    sizes = (16, 20, 24, 32, 40, 48, 64, 96, 128, 256)
    frames = []
    for size in sizes:
        img = mark(size, CYAN, CYAN, INDIGO, compact=size <= 24)
        if size == 32:
            img.save(OUT / 'favicon.png')
        stream = BytesIO()
        img.save(stream, 'PNG')
        frames.append(stream.getvalue())
    header = pack('<HHH', 0, 1, len(sizes))
    offset = 6 + 16 * len(sizes)
    for size, frame in zip(sizes, frames, strict=True):
        header += pack('<BBBBHHII', size % 256, size % 256, 0, 0, 1, 32, len(frame), offset)
        offset += len(frame)
    (OUT / 'apresentaqui.ico').write_bytes(header + b''.join(frames))


def create_qr():
    qr = qrcode.QRCode(error_correction=qrcode.constants.ERROR_CORRECT_M, box_size=14, border=4)
    qr.add_data(URL)
    qr.make(fit=True)
    image = qr.make_image(fill_color='black', back_color='white').convert('RGBA')
    assert zxingcpp.read_barcode(image.convert('RGB')).text == URL
    return image


def projection(qr):
    art = Canvas(1600, 900, DARK, 1)
    lockup(art, 94, 66, 45, True)
    art.line((96, 151, 1504, 151), '#3A456A')
    art.text(96, 264, 'Acompanhe a', 75, WHITE, 700)
    art.text(96, 353, 'apresentação', 75, WHITE, 700)
    art.text(100, 514, 'Entre na mesma rede do apresentador.', 30, DARK_TEXT)
    art.text(100, 564, 'Escaneie o QR Code com a câmera.', 30, DARK_TEXT)
    art.line((100, 697, 703, 697), '#3A456A')
    art.text(100, 728, 'Ou digite no navegador', 23, DARK_TEXT)
    art.text(100, 774, URL, 33, CYAN, 600)
    art.rect(958, 216, 542, 542, WHITE, 26)
    art.paste(qr, 998, 256, 462, 462)
    art.text(1229, 793, 'Endereço de demonstração', 18, DARK_TEXT, anchor='mt')
    assert zxingcpp.read_barcode(art.image.convert('RGB')).text == URL
    return art


def slide():
    art = Canvas(880, 495, '#F0DFC2', 1)
    purple = '#26324E'
    art.text(42, 37, 'CIÊNCIAS   /   CICLO DA ÁGUA', 17, purple, 700)
    art.text(42, 108, 'Como a água', 61, purple, 700)
    art.text(42, 180, 'volta às nuvens?', 61, purple, 700)
    art.line((42, 293, 836, 293), '#9D8D7A', 1)
    for x, title, detail in [(42, 'Evaporação', 'A água sobe como vapor.'),
                             (313, 'Condensação', 'O vapor forma gotículas.'),
                             (584, 'Precipitação', 'A água volta à superfície.')]:
        art.text(x, 328, title, 26, purple, 700)
        art.text(x, 371, detail, 16, purple, 500)
    return art.image


def status(art, x, y, text, dark=False, width=96):
    art.rect(x, y, width, 30, DARK_SURFACE if dark else '#EAF1E7', 15)
    color = '#B1E1B9' if dark else '#245C43'
    art.dot(x + 14, y + 15, 3.5, color)
    art.text(x + 25, y + 15, text, 12, color, 650, 'lm')


def desktop(content):
    art = Canvas(1280, 800, BASE, 1)
    art.rect(0, 0, 1279, 71, WHITE)
    art.line((0, 72, 1280, 72), BORDER)
    lockup(art, 24, 17, 37)
    art.text(275, 34, 'Ciências · Ciclo da água', 14, MUTED)
    status(art, 1159, 21, 'Rede local')
    art.rect(0, 73, 168, 727, WHITE)
    art.line((168, 73, 168, 800), BORDER)
    art.text(22, 105, 'Slides', 13, MUTED, 650)
    for i, title in enumerate(('Abertura', 'O ciclo da água', 'A água volta', 'Na prática')):
        y = 137 + i * 133
        if i == 2:
            art.rect(12, y - 5, 144, 117, PALE, 10, INDIGO)
            art.paste(content, 21, y + 5, 126, 71)
        else:
            art.rect(21, y + 5, 126, 71, '#F0DFC2', 4)
            art.text(29, y + 25, title, 10, '#26324E', 700)
        art.text(21, y + 90, f'{i + 1:02d}  {title}', 11, INDIGO if i == 2 else MUTED, 600)
    status(art, 194, 94, 'Ao vivo', width=78)
    art.text(289, 105, 'Slide 3 de 12', 13, MUTED)
    art.paste(content, 194, 143, 790, 444)
    for x, w, label, primary in [(194, 125, '‹  Anterior', False), (520, 136, 'Tela preta', False),
                                  (845, 139, 'Próximo  ›', True)]:
        art.rect(x, 610, w, 46, INDIGO if primary else WHITE, 10, None if primary else BORDER)
        art.text(x + w / 2, 633, label, 14, WHITE if primary else INK, 650, 'mm')
    art.text(1015, 107, 'Compartilhamento', 15, INK, 650)
    art.rect(1015, 143, 240, 183, WHITE, 14, BORDER)
    art.text(1033, 168, '28 conectados', 20, INK, 700)
    art.text(1033, 207, 'Acompanhando pelo navegador', 11, MUTED)
    art.rect(1033, 251, 204, 48, INDIGO, 10)
    art.text(1135, 275, 'Mostrar QR Code', 14, WHITE, 650, 'mm')
    art.text(1015, 355, 'Endereço da apresentação', 12, MUTED, 600)
    art.text(1015, 382, '192.168.1.20:8080', 16, INK, 650)
    return art


def mobile(content):
    art = Canvas(360, 680, DARK, 2)
    art.rect(14, 15, 332, 39, DARK_SURFACE, 12)
    art.text(180, 35, '192.168.1.20:8080', 13, DARK_TEXT, anchor='mm')
    lockup(art, 20, 79, 31, True)
    status(art, 256, 80, 'Ao vivo', True, 84)
    art.line((20, 128, 340, 128), '#3A456A')
    art.text(20, 151, 'Ciclo da água', 26, WHITE, 700)
    art.text(20, 193, 'Slide 3 de 12', 13, DARK_TEXT, 600)
    art.paste(content, 14, 225, 332, 187)
    art.rect(20, 589, 320, 48, CYAN, 10)
    art.text(180, 613, 'Ver em tela cheia', 15, DARK, 650, 'mm')
    return art


def hero():
    art = Canvas(1472, 472, DARK, 2)
    # The large offset frames repeat the silhouette without repeating the signature.
    art.rect(899, 79, 398, 243, DARK, 37, INDIGO, 4)
    art.rect(962, 130, 398, 243, DARK, 37, '#7882AE', 4)
    art.rect(1025, 181, 398, 243, CYAN, 37)
    art.rect(1072, 230, 146, 12, INDIGO, 6)
    art.rect(1072, 259, 95, 8, INDIGO, 4)
    art.rect(1072, 331, 304, 1, INDIGO)
    art.rect(1072, 359, 172, 9, INDIGO, 4)
    art.rect(1072, 380, 106, 9, INDIGO, 4)
    lockup(art, 69, 103, 93, True)
    art.text(79, 262, 'Apresente no computador.', 33, WHITE, 550)
    art.text(79, 309, 'A turma acompanha pelo navegador.', 33, WHITE, 550)
    return art


def board(cover, panel, invite, viewer):
    art = Canvas(1560, 1394, BASE, 1)
    art.paste(cover.image, 44, 43, 1472, 472)
    art.text(44, 559, 'A marca em uso', 31, INK, 700)
    for x, y, label in [(44, 622, 'Painel do professor'), (590, 622, 'Convite no telão'), (1136, 622, 'Navegador da turma')]:
        art.text(x, y, label, 20, INK, 650)
    art.rect(44, 656, 526, 332, WHITE, 2, BORDER)
    art.paste(panel.image, 45, 657, 524, 328)
    art.paste(invite.image, 590, 656, 526, 296)
    art.rect(1136, 656, 380, 410, PALE)
    art.paste(viewer.image, 1218, 657, 216, 408)

    art.line((44, 1099, 1516, 1099), BORDER)
    art.text(44, 1126, 'Paleta', 23, INK, 700)
    colors = [('Índigo', INDIGO, WHITE), ('Ciano', CYAN, DARK), ('Escuro', DARK, WHITE), ('Claro', BASE, INK)]
    for i, (name, color, text) in enumerate(colors):
        x = 44 + i * 201
        art.rect(x, 1172, 183, 130, color, 12, BORDER if color == BASE else None)
        art.text(x + 17, 1192, name, 15, text, 650)
        art.text(x + 17, 1257, color, 15, text, 550)
    art.text(893, 1126, 'Símbolo e ícone', 23, INK, 700)
    art.rect(893, 1172, 276, 130, WHITE, 12, BORDER)
    for size, x in [(16, 918), (24, 961), (32, 1011), (48, 1072)]:
        art.paste(mark(size, CYAN, CYAN, INDIGO, size <= 24), x, 1233 - size / 2, size, size)
        art.text(x + size / 2, 1273, f'{size} px', 10, MUTED, anchor='mt')
    art.rect(1191, 1172, 325, 130, WHITE, 12, BORDER)
    art.paste(mark(64, '#000000', '#000000'), 1210, 1205, 64, 64)
    art.text(1285, 1220, 'Monocromático', 15, INK, 650)
    art.text(1285, 1245, 'Uma tinta', 13, MUTED)
    return art


def luminance(color):
    channels = (int(color[i:i + 2], 16) / 255 for i in (1, 3, 5))
    linear = (c / 12.92 if c <= .04045 else ((c + .055) / 1.055) ** 2.4 for c in channels)
    return sum(c * weight for c, weight in zip(linear, (.2126, .7152, .0722), strict=True))


def verify():
    pairs = [(WHITE, INDIGO), (CYAN, DARK), (INK, BASE), (MUTED, BASE),
             (DARK_TEXT, DARK), (CYAN, INDIGO), (INDIGO, BASE),
             (INDIGO, PALE), (CYAN, DARK_SURFACE)]
    for first, second in pairs:
        low, high = sorted((luminance(first), luminance(second)))
        contrast = (high + .05) / (low + .05)
        assert contrast >= 4.5
        print(f'{first} / {second}: {contrast:.2f}:1')
    with Image.open(OUT / 'apresentaqui.ico') as icon:
        assert icon.ico.sizes() == {(n, n) for n in (16, 20, 24, 32, 40, 48, 64, 96, 128, 256)}
    with Image.open(OUT / 'convite-telao.png') as invite:
        assert zxingcpp.read_barcode(invite).text == URL


if __name__ == '__main__':
    vector_assets()
    export_icons()
    content = slide()
    cover = hero()
    panel = desktop(content)
    invite = projection(create_qr())
    viewer = mobile(content)
    panel.save('painel-professor.png')
    invite.save('convite-telao.png')
    viewer.save('navegador-turma.png')
    board(cover, panel, invite, viewer).save('identidade-visual.png')
    verify()
