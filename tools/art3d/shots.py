"""Writes the shot list for render.py:  python shots.py > shots.json"""
import json
out = []
for t in ('dawn', 'day', 'dusk', 'night'):
    for layer in ('far', 'near'):
        out.append(dict(name=f'{layer}_{t}', w=1170, h=1080, js=f"return CITY.scene(r,'{t}',{{layer:'{layer}'}})", dump=layer == 'far' and t == 'day'))
        out.append(dict(name=f'{layer}_{t}_wide', w=2160, h=900, js=f"CITY.scene(r,'{t}',{{layer:'{layer}',wide:true}})"))
out.append(dict(name='lantern', w=300, h=340, js="S.shoot(r,CITY.lantern(),{azimuth:20,elevation:12,pad:1,shadow:0})"))
print(json.dumps(out))
