# 테이블보 깅엄 무늬 여러 색 (2026-11-29, 사용자 "테이블보만 깅엄으로 플레이어가 종류별로 선택")
#   256 × 256, 8 × 8 체크 (천 한 장에 한 번 펼침 → 탁자 3.2칸이면 체크 약 0.4칸). 흰 바탕 + 연한 줄 + 진한 겹침 칸.
#   색마다 PNG 하나 → Roblox에 올려 rbxassetid → 코드가 천 MeshPart(table3_Cloth).TextureID만 바꿔 종류를 고름.
# 실행: python tools/gingham.py <출력 폴더>
import os
import sys

from PIL import Image

OUT = sys.argv[1]
os.makedirs(OUT, exist_ok=True)
# 이름: (연한 줄, 진한 겹침)
KINDS = {
    "pink": ((246, 196, 206), (232, 150, 170)),
    "mint": ((196, 232, 214), (140, 204, 176)),
    "butter": ((250, 228, 170), (240, 200, 110)),
    "sky": ((196, 220, 242), (140, 184, 226)),
    "lilac": ((222, 206, 240), (186, 160, 220)),
    "red": ((240, 170, 160), (214, 96, 88)),   # 옛날 빨간 깅엄
}
WHITE = (252, 250, 244)
S, N = 256, 8
w = S // N
for name, (lite, deep) in KINDS.items():
    im = Image.new("RGB", (S, S), WHITE)
    px = im.load()
    for y in range(S):
        for x in range(S):
            a = (x // w) % 2 == 0
            b = (y // w) % 2 == 0
            px[x, y] = deep if (a and b) else (lite if (a or b) else WHITE)
    im.save(os.path.join(OUT, f"gingham_{name}.png"))
    print("saved", name)

# 올린 id (2026-11-29, Studio upload_image): 코드가 table3_Cloth.TextureID에 넣음
# pink   rbxassetid://106713575629473
# mint   rbxassetid://81209160361693
# butter rbxassetid://79970301453183
# sky    rbxassetid://106479948084353
# lilac  rbxassetid://90903283931334
# red    rbxassetid://131483796669442
