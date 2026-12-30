"""Genera logo e icone da assets/logo_castrullo.png (richiede Pillow)."""
import os
from PIL import Image, ImageDraw

os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
src = Image.open('assets/logo_castrullo.png').convert('RGB')

# --- ritaglio sul bordo bianco esterno
S = 1024
w = src.convert('L').point(lambda v: 255 if v > 200 else 0)
x0, y0, x1, y1 = w.getbbox()
print('bordo', (x0, y0, x1, y1))
logo = src.crop((x0 + 1, y0 + 1, x1 - 1, y1 - 1)).resize((S, S), Image.LANCZOS).convert('RGBA')

m = Image.new('L', (S * 4, S * 4)); ImageDraw.Draw(m).ellipse([8, 8, S * 4 - 8, S * 4 - 8], fill=255)
logo.putalpha(m.resize((S, S), Image.LANCZOS))
logo.save('assets/logo.png', optimize=True)

# --- icone Android (classica + adattiva) e Windows
res = 'android/app/src/main/res'
for n, s in dict(mdpi=1, hdpi=1.5, xhdpi=2, xxhdpi=3, xxxhdpi=4).items():
    b = f'{res}/mipmap-{n}'; os.makedirs(b, exist_ok=True)
    logo.resize((round(48 * s),) * 2, Image.LANCZOS).save(f'{b}/ic_launcher.png')
    a = round(108 * s); e = round(70 * s)
    fg = Image.new('RGBA', (a, a)); fg.alpha_composite(logo.resize((e, e), Image.LANCZOS), ((a - e) // 2,) * 2)
    fg.save(f'{b}/ic_launcher_foreground.png')
os.makedirs(f'{res}/mipmap-anydpi-v26', exist_ok=True)
open(f'{res}/mipmap-anydpi-v26/ic_launcher.xml', 'w').write('''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>
</adaptive-icon>
''')
open(f'{res}/values/ic_launcher_background.xml', 'w').write('''<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ic_launcher_background">#00092B</color>
</resources>
''')
logo.save('windows/runner/resources/app_icon.ico', sizes=[(s, s) for s in (16, 32, 48, 256)])
