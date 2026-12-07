# 판자 그림(테두리·나사 있는 판넬)에서 안쪽 판자 8장만 잘라 위아래를 섞어 이어지는 1024 그림을 만든다.
# 실행: python tools/blender/make_wood_tile.py <7e3cdbd5...png> <wood_tile.png>
import sys
import numpy as np
from PIL import Image
src, out = sys.argv[1], sys.argv[2]
a = np.asarray(Image.open(src).convert('RGB')).astype(float)
c = a[90:1170, 184:1065]          # 홈 가운데(184)~홈 가운데(1065) = 판자 8장, 위아래 테두리 뺌
ov = 140
H = c.shape[0] - ov
t = c[:H].copy()
w = np.linspace(0, 1, ov)[:, None, None]
t[:ov] = c[H:H + ov] * (1 - w) + c[:ov] * w   # 아래 끝을 위 끝에 섞어 세로로 이어지게
Image.fromarray(t.clip(0, 255).astype('uint8')).resize((1024, 1024), Image.LANCZOS).save(out)
