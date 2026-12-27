"""Makes a finished `flutter build web` quick to open on a slow line.

    python deploy/web/finish_web.py friend-flutter/apps/user_app/build/web friend-flutter/apps/professional_app/build/web

Every font has to arrive before the first page shows, so they are packed as
WOFF2 (2.1 MB becomes 0.6 MB) under the same names. Then each text file gets a
.gz beside it, which nginx hands out as it is (`gzip_static`).
Needs: pip install fonttools brotli
"""
import gzip
import io
import pathlib
import sys

from fontTools.ttLib import TTFont

TEXT = {'.js', '.css', '.json', '.wasm', '.html', '.svg', '.symbols'}


def finish(root: pathlib.Path) -> None:
    if not (root / 'main.dart.js').is_file():
        raise SystemExit(f'{root} is not a finished web build')
    for font in [*root.rglob('*.ttf'), *root.rglob('*.otf')]:
        if font.read_bytes()[:4] == b'wOF2':
            continue
        packed = TTFont(font)
        packed.flavor = 'woff2'
        out = io.BytesIO()
        packed.save(out)
        font.write_bytes(out.getvalue())
    for old in root.rglob('*.gz'):
        old.unlink()
    for file in list(root.rglob('*')):
        if file.is_file() and file.suffix in TEXT and file.stat().st_size > 1024:
            file.with_name(file.name + '.gz').write_bytes(gzip.compress(file.read_bytes(), 9))
    print(root, 'ready')


for arg in sys.argv[1:]:
    finish(pathlib.Path(arg))
