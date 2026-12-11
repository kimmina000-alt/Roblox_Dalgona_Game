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

# ---- 화단 v2 (2026-12-12 사용자 "화단 실제 자료 조사하고 사실적으로") ----
# 벽: 시멘트 벽돌(190×90×57 + 줄눈 10) 6켜 = 높이 0.4 m, 가로 벽돌 4장 = 0.8 m → 512×256 한 장 (가로만 반복)
#   흰 석회 칠이 바래 군데군데 벗겨져 회색 벽돌이 보임, 아래쪽은 빗물에 튄 흙 얼룩
rnd = random.Random(1302)
W, H = 512, 256
img = Image.new('RGB', (W, H)); px = img.load()
# 칠 벗겨짐: 작은 무작위 격자를 키워 부드럽게 → 높은 곳만 벗겨짐 (가로 이음매 없이 3장 이어 붙여 가운데만 씀)
small = Image.new('L', (24, 12)); sp = small.load()
for i in range(24):
    for j in range(12): sp[i, j] = rnd.randint(0, 255)
wide = Image.new('L', (72, 12)); [wide.paste(small, (k*24, 0)) for k in range(3)]
wide = wide.resize((W*3, H), Image.BICUBIC).crop((W, 0, W*2, H))
fine = Image.effect_noise((W, H), 60).filter(ImageFilter.GaussianBlur(1.2))
noise = Image.new('L', (W, H)); npx = noise.load(); wpx = wide.load(); fpx = fine.load()
for y in range(H):
    for x in range(W):
        v = wpx[x, y]/255*0.8 + fpx[x, y]/255*0.2
        npx[x, y] = int(max(0, min(1, (v-0.66)/0.1))*255)
grain = Image.effect_noise((W, H), 18).filter(ImageFilter.GaussianBlur(0.8))
bw, ch = W/4, H/6
course_c = []
for r in range(6):
    course_c.append([rnd.choice([(168, 164, 155), (160, 156, 147), (175, 171, 162), (155, 152, 144)]) for _ in range(5)])
for y in range(H):
    r = int(y // ch); yy = y - r*ch
    off = bw/2 if r % 2 else 0
    for x in range(W):
        xx = (x + off) % W; c = int(xx // bw); xb = xx - c*bw
        joint = yy < 6 or xb < 6
        brick = (196, 191, 181) if joint else course_c[r][c]
        paint = (232, 228, 218) if not joint else (200, 195, 185)
        peel = noise.getpixel((x, y))/255
        a = 0.85*(1-peel*0.7)
        g = (grain.getpixel((x, y))-128)/255*14
        col = [brick[i]*(1-a)+paint[i]*a+g for i in range(3)]
        h = 1 - y/H  # 0 = 위, 1 = 아래 → 아래쪽 흙 얼룩
        if h > 0.72:
            s = (h-0.72)/0.28*0.55
            s *= 0.6 + 0.4*((grain.getpixel((x, (y*7) % H))-100)/155)
            s = max(0, min(0.6, s))
            col = [col[i]*(1-s)+(120, 92, 66)[i]*s for i in range(3)]
        px[x, y] = tuple(int(max(0, min(255, v))) for v in col)
img = img.transpose(Image.FLIP_TOP_BOTTOM)  # Blender UV v=0 이 아래라 그림 아래=흙 얼룩이 벽 아래로 가게: 위에서 그린 h는 y 위로 커짐
img.save(os.path.join(OUT, 'wall_1301.png'))

# 턱(미장): 0.8 m × 0.12 m → 512×128, 회색 모르타르 + 흙손 자국 + 이 빠진 자리
rnd = random.Random(1303)
img = Image.new('RGB', (512, 128), (186, 181, 172)); d = ImageDraw.Draw(img)
for _ in range(40):
    x, y = rnd.uniform(0, 512), rnd.uniform(0, 128); w = rnd.uniform(30, 90)
    c = rnd.choice([(192, 187, 178), (180, 175, 166), (196, 191, 182)])
    for ox in (-512, 0, 512): d.ellipse((x+ox-w, y-6, x+ox+w, y+6), fill=c)
img = img.filter(ImageFilter.GaussianBlur(3)); d = ImageDraw.Draw(img)
for _ in range(9):  # 모서리 이 빠짐 (가장자리 줄)
    x = rnd.uniform(0, 512); y = rnd.choice([rnd.uniform(0, 14), rnd.uniform(114, 128)])
    d.ellipse((x-8, y-5, x+8, y+5), fill=(150, 146, 138))
g = Image.effect_noise((512, 128), 16).convert('RGB')
img = Image.blend(img, Image.merge('RGB', [g.split()[0]]*3), 0.08)
img.save(os.path.join(OUT, 'cap_1301.png'))

# 화단 흙: 짙은 갈색 + 작은 돌·마른 흙 점
rnd = random.Random(1304)
img = Image.new('RGB', (256, 256), (98, 72, 52)); d = ImageDraw.Draw(img)
for _ in range(400):
    c = rnd.choice([(84, 61, 44), (112, 85, 62), (126, 100, 76), (75, 55, 40)])
    x, y, r = rnd.uniform(0, 256), rnd.uniform(0, 256), rnd.uniform(0.8, 2.2)
    for ox in (-256, 0, 256):
        for oy in (-256, 0, 256): d.ellipse((x+ox-r, y+oy-r, x+ox+r, y+oy+r), fill=c)
img.save(os.path.join(OUT, 'soil_1301.png'))
print('v2 ok')
