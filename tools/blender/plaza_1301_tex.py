# 1301 광장 바닥 그림 2장 (직접 그림, 사진 아님): 흙 마당(마사토) · 회색 사각 블록
# python tools/blender/plaza_1301_tex.py <out dir>   → dirt_1301.png, block_1301.png (둘 다 이음매 없이 반복)
import sys, os, random
from PIL import Image, ImageDraw, ImageFilter
OUT = sys.argv[1]; os.makedirs(OUT, exist_ok=True)
S = 512
def hexc(h): return tuple(int(h[i:i+2], 16) for i in (0, 2, 4))
def wrap_dot(d, x, y, r, c):
    for ox in (-S, 0, S):
        for oy in (-S, 0, S):
            d.ellipse((x+ox-r, y+oy-r, x+ox+r, y+oy+r), fill=c)

# 흙: 바랜 베이지 바탕 + 넓고 흐린 얼룩 + 작은 자갈 점 (채도 낮게)
rnd = random.Random(1301)
base = Image.new('RGB', (S, S), hexc('E2C68E'))
blot = Image.new('RGB', (S, S), hexc('E2C68E')); d = ImageDraw.Draw(blot)
for _ in range(70):
    c = rnd.choice(['D9BB80', 'E8CF9C', 'DCC088', 'EAD3A3'])
    wrap_dot(d, rnd.uniform(0, S), rnd.uniform(0, S), rnd.uniform(18, 60), hexc(c))
blot = blot.filter(ImageFilter.GaussianBlur(18))
img = Image.blend(base, blot, 0.85); d = ImageDraw.Draw(img)
for _ in range(900):
    c = rnd.choice(['CBAE78', 'C7A872', 'EFDDB6', 'D4B985', 'BFA06C'])
    wrap_dot(d, rnd.uniform(0, S), rnd.uniform(0, S), rnd.uniform(1.0, 2.6), hexc(c))
img.save(os.path.join(OUT, 'dirt_1301.png'))

# 회색 블록: 4칸 × 6줄 엇갈려 쌓기 (블록 3:2), 블록마다 조금 다른 회색, 줄눈은 진한 회색
rnd = random.Random(7)
img = Image.new('RGB', (S, S), hexc('9C978E')); d = ImageDraw.Draw(img)
cols, rows = 4, 6; bw, bh = S / cols, S / rows; g = 5
for r in range(rows):
    off = (bw / 2) if r % 2 else 0
    for c in range(cols + 1):
        x0 = c * bw - off; y0 = r * bh
        col = hexc(rnd.choice(['BDB9B1', 'B7B3AB', 'C3BFB7', 'B1ADA5', 'BAB6AE']))
        for ox in (-S, 0, S):
            d.rectangle((x0 + ox + g / 2, y0 + g / 2, x0 + ox + bw - g / 2, y0 + bh - g / 2), fill=col)
for _ in range(500):  # 잔 점 (결)
    x, y = rnd.uniform(0, S), rnd.uniform(0, S); c = rnd.choice(['A9A59D', 'CAC6BE'])
    d.ellipse((x - 1, y - 1, x + 1, y + 1), fill=hexc(c))
img.save(os.path.join(OUT, 'block_1301.png'))
print('ok')
