"""Genera assets/posizione.png da posizione_originale.png (richiede Pillow)."""
import os
from PIL import Image, ImageChops, ImageDraw, ImageFilter

os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
im = Image.open('assets/posizione_originale.png').convert('RGBA')
a = im.getchannel('A')
# Solo la testa: via i puntini sparsi attorno al bordo.
m = a.point(lambda v: 255 if v > 127 else 0)
ImageDraw.floodfill(m, (im.width // 2, im.height // 2), 100)
m = m.point(lambda v: 255 if v == 100 else 0)
box = m.getbbox()
im.putalpha(ImageChops.multiply(a, m.filter(ImageFilter.MaxFilter(3))))
head = im.crop(box)
B = 44                                    # bordo bianco aggiunto, in pixel dell'originale
S = max(head.size) + 2 * B + 8
out = Image.new('RGBA', (S, S))
out.paste(head, ((S - head.width) // 2, (S - head.height) // 2))
# Allargando la sagoma con un cerchio il bordo resta uniforme e arrotondato.
sag = out.getchannel('A').point(lambda v: 255 if v > 127 else 0)
wide = Image.new('L', (S, S))
for x in range(-B, B + 1, 2):
    h = int((B * B - x * x) ** .5)
    col = sag
    k = 0
    while k < h:                          # dilatazione verticale di h pixel
        step = min(h - k, max(k, 1))
        col = ImageChops.lighter(ImageChops.offset(col, 0, step), ImageChops.offset(col, 0, -step))
        k += step
    wide = ImageChops.lighter(wide, ImageChops.offset(col, x, 0))
wide = wide.filter(ImageFilter.MaxFilter(3))
white = Image.new('RGBA', (S, S), (255, 255, 255, 0))
white.putalpha(wide)
white.alpha_composite(out)
white.resize((256, 256), Image.LANCZOS).save('assets/posizione.png', optimize=True)
