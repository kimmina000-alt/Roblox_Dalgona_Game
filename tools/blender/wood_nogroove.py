# 가게 판자 그림(7e3cdbd5...png)에서 판자 사이 세로 홈(진한 줄)만 왼쪽 판자 결로 덮어 지운 그림을 만든다.
# 다리·기둥·가로대처럼 가는 부품에만 이 그림을 씀 (UV가 홈을 가로질러 모서리에 검은 선이 보이던 문제, 1253).
# 실행: python tools/blender/wood_nogroove.py <7e3cdbd5...png> <wood_nogroove.png>
import sys
import numpy as np
from PIL import Image
src, out = sys.argv[1], sys.argv[2]
a = np.asarray(Image.open(src).convert('RGB')).astype(float)
o = a.copy()
B = 10
for g in (184, 300, 408, 522, 628, 733, 847, 950, 1065):   # 홈 가운데 x (1254 그림 기준)
    s = g - 3 * B - 4
    w = np.ones(2 * B + 1); r = 4
    w[:r] = np.linspace(0, 1, r + 1)[1:]; w[-r:] = w[:r][::-1]
    w = w[None, :, None]
    o[:, g - B:g + B + 1] = o[:, g - B:g + B + 1] * (1 - w) + a[:, s:s + 2 * B + 1] * w
Image.fromarray(o.clip(0, 255).astype('uint8')).save(out)
