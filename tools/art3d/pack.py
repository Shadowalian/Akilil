"""Compresses the renders into the core package:  python pack.py <renders> <assets>"""
import pathlib, sys
from PIL import Image
src, dst = map(pathlib.Path, sys.argv[1:3]); dst.mkdir(parents=True, exist_ok=True)
for f in sorted(src.glob('*.png')):
    im = Image.open(f).convert('RGBA')
    if f.stem == 'lantern': im = im.crop(im.getbbox()); im.thumbnail((120, 140))
    im.save(dst / f'{f.stem}.webp', quality=84, method=6)
print(f'{sum(f.stat().st_size for f in dst.iterdir()) / 1e6:.2f} MB')
