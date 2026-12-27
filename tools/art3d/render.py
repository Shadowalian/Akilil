"""Renders the 3D art to PNG with headless Chrome and three.js.

  npm i three@0.169.0            (in any folder; pass it as --three)
  python render.py --three <folder> --out <folder> <shots.json>

shots.json: [{"name", "js", "w", "h"}], js may use M (models.js), S (stage.js),
CITY (scene.js), THREE and r (the renderer).
"""
import argparse, base64, functools, http.server, json, pathlib, sys, threading, os
from playwright.sync_api import sync_playwright

a = argparse.ArgumentParser(); a.add_argument('--three'); a.add_argument('--out'); a.add_argument('shots'); a = a.parse_args()
here = pathlib.Path(__file__).parent

class Handler(http.server.SimpleHTTPRequestHandler):
    def translate_path(self, path):
        p = path.split('?')[0]
        return str(pathlib.Path(a.three, 'node_modules', p[3:]) if p.startswith('/n/') else here / p.lstrip('/'))
    extensions_map = {'.js': 'text/javascript', '': 'text/html'}
    def log_message(self, *x): pass
    def do_GET(self):
        if self.path != '/': return super().do_GET()
        self.send_response(200); self.send_header('Content-Type', 'text/html'); self.end_headers()
        self.wfile.write(b'''<script type=importmap>{"imports":{"three":"/n/three/build/three.module.js","three/addons/":"/n/three/examples/jsm/"}}</script><body style="margin:0">''')

srv = http.server.ThreadingHTTPServer(('127.0.0.1', 0), Handler); threading.Thread(target=srv.serve_forever, daemon=True).start()
out = pathlib.Path(a.out); out.mkdir(parents=True, exist_ok=True)
with sync_playwright() as p:
    b = p.chromium.launch(channel='chrome', args=['--use-angle=d3d11', '--enable-gpu', '--ignore-gpu-blocklist'])
    pg = b.new_page(); pg.on('console', lambda m: print(m.text[:900]) if m.type == 'log' else None); pg.on('pageerror', lambda e: print('ERR', str(e)[:400])); pg.goto(f'http://127.0.0.1:{srv.server_port}/')
    city = "import('/scene.js')" if (here / 'scene.js').exists() else 'null'
    pg.evaluate(f"(async()=>{{window.THREE=await import('three');window.M=await import('/models.js');window.S=await import('/stage.js');window.CITY=await {city};}})()")
    for s in json.loads(pathlib.Path(a.shots).read_text(encoding='utf-8')):
        data = pg.evaluate("async(s)=>{const r=S.renderer(s.w,s.h);const v=await (0,eval)('(async(r)=>{'+s.js+'})')(r);if(s.dump)console.log(JSON.stringify(v));const d=r.domElement.toDataURL('image/png');r.dispose();r.forceContextLoss();return d}", s)
        (out / f"{s['name']}.png").write_bytes(base64.b64decode(data.split(',')[1])); print(s['name'], flush=True)
os._exit(0)
