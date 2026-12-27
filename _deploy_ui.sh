#!/bin/bash
set -e
CFG=/opt/akilil/jitsi/.jitsi-meet-cfg/web
cp /tmp/akilil-brand/akilil-meet.css "$CFG/akilil-meet.css"
cp /tmp/akilil-brand/plugin.head.html "$CFG/plugin.head.html"
cp /tmp/akilil-brand/title.html "$CFG/title.html"
cp /tmp/akilil-brand/images/akilil-logo.svg "$CFG/images/akilil-logo.svg"
# bump index cache buster so plugin.head / css reload
python3 - <<'PY'
from pathlib import Path
import re
p = Path('/opt/akilil/jitsi/.jitsi-meet-cfg/web/index.html')
text = p.read_text(encoding='utf-8')
text2, n = re.subn(r'\?v=akilil\d+', '?v=akilil4', text)
if n == 0:
    text2, n = re.subn(r'\?v=[^\s\"\']+', '?v=akilil4', text)
print('bumped', n)
p.write_text(text2, encoding='utf-8')
PY
# no container recreate needed for /config mounts that are bind-mounted files — but css/title/plugin are bind mounts into container
# touch nginx reload if needed; bind mounts update live
ls -la "$CFG/akilil-meet.css" "$CFG/plugin.head.html" "$CFG/title.html"
docker exec jitsi-web-1 sh -c 'head -5 /usr/share/jitsi-meet/css/akilil-meet.css; head -3 /usr/share/jitsi-meet/plugin.head.html; grep theme-color /usr/share/jitsi-meet/title.html'
echo DONE