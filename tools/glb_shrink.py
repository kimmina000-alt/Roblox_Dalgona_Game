# glb 안 그림을 줄여(가장 긴 변 MAX, 불투명은 JPEG) 같은 구조의 작은 glb 사본을 만든다. 메시·재질·UV는 그대로.
# 실행: python tools/glb_shrink.py <in.glb> <out.glb> [MAX=1024]
import sys, json, struct, io
from PIL import Image
src, out = sys.argv[1], sys.argv[2]
MAX = int(sys.argv[3]) if len(sys.argv) > 3 else 1024
b = open(src, 'rb').read()
jl = struct.unpack('<I', b[12:16])[0]
j = json.loads(b[20:20 + jl])
bin0 = 20 + jl + 8
binlen = struct.unpack('<I', b[20 + jl:24 + jl])[0]
B = b[bin0:bin0 + binlen]
img_views = {im['bufferView']: i for i, im in enumerate(j.get('images', [])) if 'bufferView' in im}
new = bytearray()
for vi, v in enumerate(j['bufferViews']):
    d = B[v.get('byteOffset', 0):v.get('byteOffset', 0) + v['byteLength']]
    if vi in img_views:
        im = j['images'][img_views[vi]]
        p = Image.open(io.BytesIO(d))
        p.load()
        if max(p.size) > MAX:
            s = MAX / max(p.size)
            p = p.resize((max(1, round(p.size[0] * s)), max(1, round(p.size[1] * s))), Image.LANCZOS)
        has_a = p.mode in ('RGBA', 'LA') or (p.mode == 'P' and 'transparency' in p.info)
        if has_a and p.convert('RGBA').getchannel('A').getextrema()[0] < 255:
            o = io.BytesIO(); p.convert('RGBA').save(o, 'PNG', optimize=True); im['mimeType'] = 'image/png'
        else:
            o = io.BytesIO(); p.convert('RGB').save(o, 'JPEG', quality=90); im['mimeType'] = 'image/jpeg'
        d2 = o.getvalue()
        if len(d2) >= len(d) and max(Image.open(io.BytesIO(d)).size) <= MAX:
            d2 = d; im['mimeType'] = 'image/png' if d[:4] == b'\x89PNG' else 'image/jpeg'
        d = d2
    while len(new) % 4: new += b'\0'
    v['byteOffset'] = len(new); v['byteLength'] = len(d); new += d
while len(new) % 4: new += b'\0'
j['buffers'][0]['byteLength'] = len(new)
js = json.dumps(j, ensure_ascii=False, separators=(',', ':')).encode('utf-8')
while len(js) % 4: js += b' '
total = 12 + 8 + len(js) + 8 + len(new)
with open(out, 'wb') as f:
    f.write(struct.pack('<III', 0x46546C67, 2, total))
    f.write(struct.pack('<II', len(js), 0x4E4F534A)); f.write(js)
    f.write(struct.pack('<II', len(new), 0x004E4942)); f.write(new)
print('done', round(len(b) / 1e6, 1), 'MB ->', round(total / 1e6, 1), 'MB')
