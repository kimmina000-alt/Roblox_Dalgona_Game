# 인수인계 — 2026-11-28 ~ 11-30 작업 (최상위 세션)

이 문서 하나만 읽고 이어서 작업할 수 있게, 이 세션이 한 일·지금 상태·남은 일·주의할 점을 모두 적는다.
작성 2026-11-30. 사용자는 한국어로 쓰고, 답도 한국어로 한다 (CLAUDE.md).

---

## 0. 한눈에 보기

| 구분 | 상태 |
|---|---|
| main | `e7e0292` (편집 화면 미리 보기 + 벽 가구 이동까지 머지됨) |
| 머지 안 된 브랜치 | `feat/npc-quality-1128`, `feat/edit-sync-1128`, `feat/batch-1130` (모두 원격에 push 됨) |
| Studio 장소 | "Vantablack_Dev의 장소: 11172026_1" (placeId 122010099115917), **저장 버전 263** |
| Studio ↔ git | Studio 스크립트 = **main + 위 세 브랜치를 합친 것**. 12개 파일 체크섬 일치 확인 (3장 표) |
| 세 브랜치 충돌 | 서로 같은 파일을 건드리지 않음 → 그대로 합치면 충돌 없음 |
| 사용자 결정 대기 | 없음. 사라진 가구 배치는 사용자 "그대로 둬" (6장) |

**다음 사람이 가장 먼저 할 일**: 사용자 승인 뒤 세 브랜치를 main에 머지 (머지 규칙은 memory `merge-policy` · `batch-workflow-rule`: 묶음 끝에 한 번, 최상위 세션만). 머지하면 main = Studio가 된다.

---

## 1. 작업 순서 (시간 순)

1. **2·3단계 기계 / 4·5단계 설비 마무리** → `feat/machine-1130` → main 머지 완료 (`61c77b8`).
   - 2단계 Q96 Perfect, 3단계 새 3D로 한 판 끝까지, 5단계 공장 라인을 3번 건물 안으로(`FactoryDisplay.fitLineToHall`), 4단계 1.5배(`popIn`이 `GetScale` 사용).
   - 사용자 새 2·3단계 기계 3D(`machines 1128`) 교체: `MachineLayout.Stage2Machine/Stage3Machine`.
2. **편집 화면 = 플레이 화면 (1차)** → `feat/edit-preview-1128` → main `e7e0292`.
   - `tools/studio/edit_preview.lua` 처음 버전, `BuildService` 벽 가구가 벽을 따라 움직이게(`placed`, `areaOf`).
   - 2인 테스트 통과 (가게 따로 배정, 가구 이동·선반 재고 동기화, 오류 없음).
3. **손님 3D 품질 개선** (사용자 작업 지시서: 텍스처 얼룩·관절) → `feat/npc-quality-1128` (머지 전).
   - 최종 결과: **부엉이만 새 버전**, 나머지 6마리(꿀단지 포함)는 사용자 판단으로 **수정 전으로 되돌림** (2장).
4. **편집 화면 = 게임 화면, 편집이 게임에 반영 (2차)** + 전봇대·화분 정리 + 자전거 잠금 해제 → `feat/edit-sync-1128` (머지 전).
5. **묶음 1130 이어서** → `feat/batch-1130` (머지 전):
   - 주문 실제 판매 시험(Studio 전용 시험 스위치), 3단계 기계 화면 확인 + 젓가락이 화면 가리는 문제 수정.
   - 2단계 기계 옆면·외곽선 (사용자 "옆면 수정, 외곽선도 수정").
   - 테이블보 끔, **가구 상점**(새 가구 13종) · **미니 카운터 진열 칸** · **노점 파라솔/천막**.

---

## 2. 브랜치별 상세

### 2-1. `feat/npc-quality-1128` — 손님 3D (커밋 4개)

| 커밋 | 내용 |
|---|---|
| `3049c10` | 색 옮기기 새 방식(`tools/blender/npc_bake.py`), 얼룩 정리(`npc_clean.py`), 관절 이음새, 돌려 보기(`npc_turn.py`) |
| `9251514` | 어깨 채우기(직각으로 깎인 어깨), 부엉이는 어깨 채우기 없음, 텍스처 PNG로 내보냄 |
| `c342842` | 꿀단지(곰돌) 수정 전으로 되돌림 (`gomdol.py` = main 그대로) |
| `ab815ec` | **부엉이 빼고 모두 수정 전으로** — `CustomerRig.lua`는 main에서 부엉이 칸만 다름 |

- **게임에 들어간 것**: 부엉이(`Customer_Owl`)만 새 메시. `CustomerRig`의 Owl `Head/ArmL/ArmR` 값만 바뀜 (입 위치 `mouth`는 main 값 유지).
- **3D 파일 위치** (`레퍼런스/`, 커밋 안 함):
  - 부엉이(새): `레퍼런스/npc/rig2/dalgona_customers_npc.glb` (6마리 다 들어 있지만 게임에는 부엉이만 씀)
  - 나머지 5마리(수정 전): `레퍼런스/npc/rig/dalgona_customers_npc.glb`
  - 꿀단지(수정 전): `레퍼런스/npc/gomdol/dalgona_gomdol.glb`
  - 수정 전후 비교 이미지: `레퍼런스/npc/rig2/전후비교_최종_1.jpg`, `_2.jpg`, 손님별 `compare_<id>.png`, `<id>_turn.png`(앞·옆·뒤·뛰기·팔)
- **도구 사용법** (다시 만들 때):
  ```
  "D:\Blender 5.2\blender.exe" -b --factory-startup -P tools/blender/npc_customers.py -- 레퍼런스 C:/Users/ma912/Downloads 레퍼런스/npc/rig2 . [id ...]
  "D:\Blender 5.2\blender.exe" -b --factory-startup -P tools/blender/npc_turn.py -- <customers.glb> <출력.png> [id ...]
  ```
  - `npc_customers.py`는 실행하면 `src/shared/CustomerRig.lua`의 그 손님 칸을 **덮어씀**. 부엉이 외 손님을 다시 돌리면 사용자가 되돌린 결과가 바뀌니 주의.
  - id를 주고 돌리면 glb에 **그 손님만** 들어감 (모두 필요하면 id 없이).
  - Tripo 원본은 사용자 PC `C:/Users/ma912/Downloads/*.glb` (부엉이는 원본 없이 `@self` = 사용자가 칠한 UV).
- **방식 요약**: 얼굴은 예전 Cycles 굽기 그대로(`face_base`), 나머지는 원본 표면에서 방향 맞는 색만 가져옴 → OpenCV로 노이즈·번짐·옆/뒤 얼룩 정리 → 팔·목 관절 이음새(`add_cap`), 몸통 어깨 채우기(`add_shoulders`).
- **사용자 판단**: "곰돌이는 수정 전이 더 나았어", 이후 "부엉이 빼고 다 전으로 돌려놔". 다른 손님을 다시 손볼지는 정해지지 않음.
- 손님 리그는 뼈(스킨) 방식이 아니라 **조각 6개를 관절 점에서 돌리는 방식** (`SalesService`가 CFrame으로 움직임). 웨이트 페인트 개념이 없음.

### 2-2. `feat/edit-sync-1128` — 편집 화면 = 게임 화면 (커밋 2개)

사용자 요청: "게임 구현 화면과 동일한 화면으로, 개인 부지 제작대가 문구사에 있음, 내가 편집 모드에서 수정하면 게임에도 적용되도록".

- **골목 굳히기** (`AlleyBuilder.build`): `Workspace.Alley`에 속성 `Baked = true`면 지우지 않고 그대로 씀. 바닥·전봇대·가로등·자전거·화분·평상·꾸미기 가게를 편집 화면에서 옮기거나 지우면 게임에 반영.
  - 게임 시작 때 다시 만드는 것: 골목 슈퍼·문구사(틀 `AlleyMarket`·`AlleyStationery`에서) + 전선(`A.rewire`: 남은 전봇대끼리 다시 이음).
- **틀 자리 맞춤** (`tools/studio/edit_preview.lua`, 편집 모드에서 execute_luau로 실행):
  - `PlotLayout` → 1번 가게 자리, `WorkstationLayout` → 1번 가게 작업대 자리(**가게를 산 상태 = 가게 안 자리**), `MachineLayout.Stage2/3/4` → 1번 가게 `MachineSlot2/3/4` 위, `FactoryLayout` → 1번 가게 공장 부지(`LotCFrame`도 같이).
  - 틀을 통째로 옮길 때 기준(SlotAnchor·LotCFrame·높이 속성 GrillTopY/BottomY/TopY·Center)도 같이 옮겨서 게임 모습은 그대로.
  - 2~6번 가게는 보기용(잠김). 가게 모습은 틀 `PlotLayout`(1번 자리)에서 고치면 6칸 모두 적용.
- 도구용으로 내보낸 함수: `PlotService.previewWorkstation(i)`, `FactoryDisplay.lotFrame`.
- **Studio에서 직접 한 정리** (코드 아님, 장소에 저장됨):
  - 지운 것: 문구사 오른쪽 전봇대·화분(사용자 X 표시), 개인 부지에 걸친 전봇대 7개 + 달린 가로등, 가게 3D(`PlotLayout.ShopModel.Shell1127`) 안 `전봇대` 2개(6칸 모두에서 사라짐). 남은 전봇대: 골목 양 끝 ±150의 4개.
  - 사용자가 추가한 오락기 → `AlleyStationery.Mk_Look."오락기 2"`(문구사 틀 안, 같은 자리).
  - 자전거가 안 움직이던 원인 = 보기용 부품 잠금(Locked). 굳힌 골목은 잠금 해제.
- **편집 화면에서 고치는 법** (사용자에게 안내할 것):
  - 골목 물건 → `Workspace.Alley` 안에서 직접.
  - 슈퍼·문구사 → `AlleyMarket`·`AlleyStationery` 틀.
  - 가게 건물·자리 표시 → `PlotLayout`.
  - 작업대 → `WorkstationLayout`, 기계 → `MachineLayout.StageN`, 공장 → `FactoryLayout`.
  - `Workspace` 바로 아래에 놓은 모델은 게임에도 그대로 나옴 (가게마다 복사·기능 연결은 안 됨).

### 2-3. `feat/batch-1130` — 묶음 1130 (커밋 3개 + 이 문서)

| 커밋 | 내용 |
|---|---|
| `9e107ab` | Studio 전용 주문 시험 스위치 + 3단계 젓가락이 카메라 앞에서 반투명 |
| `607074f` | 2단계 기계 옆·뒤 그림(빨간 철판 + 은색 테두리), 기계 등장 연출 뒤 텍스처 줄어듦 수정 |
| `fa21f1f` | 가구 상점 · 미니 카운터 진열 · 노점 파라솔/천막 · 테이블보 끔 |

**(1) 주문 판매 시험 스위치** (`OrderService`, Studio에서만, 저장 데이터 안 바꿈)
- 플레이어 속성 `TestNoCashier = true` → 계산 알바가 없는 것처럼 ([팔기] 길 시험).
- 플레이어 속성 `TestOrderFromStock = true` → 다음 주문을 포장 없는 아이 손님 + 보관함에 있는 모양으로.
- 확인한 것: 알바 없으면 자동으로 안 팔림, 말풍선 "탭해서 팔기", 손님 앞에서 `Remotes.OrderAction:InvokeServer("give", {id})` → 하트 1개 +30코인, 손님 떠남.

**(2) 3단계 기계 화면** (`MachineMakeScene`)
- 확인: 자동 시험 한 판 Q93 Excellent, 녹이기 때 원통 안쪽 주황 빛, 누르기 때 넓힌 검은 판에 5개.
- 고침: 3단계는 위에서 내려다봐서 세운 젓가락 윗끝이 카메라 앞에 와 화면을 큰 나무 덩어리처럼 가림 → 카메라 2.5 안이면 내 화면에서만 반투명(최대 0.6, `self.nearCamConn`).
- 자동 시험 드라이버: `tools/studio/machine_make_drive.lua` (STAGE = 3으로 바꿔 Client에서 실행).

**(3) 2단계 기계 옆면·외곽선**
- 원인: 2단계 기계 메시(`Stage2Machine`, Studio에 올라간 것)에 몸통 옆면 큰 면이 **없음** (Blender로 만든 glb에는 있는데 Roblox 메시에는 빠져 있음, EditableMesh로 면을 세어 확인). 그래서 예전에 민 빨간 판 `BodySideL/R/Back`을 덧댔었음.
- 수정: 그 판 바깥면에 기계 아틀라스 텍스처의 옆면 칸(1-3: x 512 · y 392 · 256칸)을 `Texture`로 잘라 붙임 (`StudsPerTile = 면 크기 × 4`, `Offset = 512/1024 × 4w, 392/1024 × 4h`, **양수**).
  - Studio `MachineLayout.Stage2.BodySideL/R/Back`에 `SideSkin` Texture 넣음(장소 저장됨), 기계 직접 만들기 화면은 코드(`MachineMakeScene`)가 같은 Texture를 붙임.
- 같이 고친 버그: `MachineDisplay.popIn`이 `Model:ScaleTo`로 커질 때 Texture 반복 크기가 0.05배로 줄어든 값이 **클라이언트에 남음**(서버 값은 정상인데 속성 변경이 안 넘어감) → 연출 끝에 Texture를 복제해 새로 끼움.
- 사용자가 다시 준 `store 1128.glb`의 2·3단계 기계는 이전 것과 **완전히 같음**(텍스처 해시까지). 새 메시 가져오기 불필요.

**(4) 테이블보** — `G.ShopCloth.enabled = false`: 작은 탁자 3개 위 천을 안 깜 (사용자 "테이블보 올라간 것만 삭제"). `CLOTH_LIFT`도 0.

**(5) 가구 상점** (사용자 "기존 가구 바꾸지 말고 유지하고 가구 상점에서 구매할 수 있는 가구 종류를 추가해")
- 3D: 사용자 `레퍼런스/store 1128.glb` → Studio `ServerStorage.Assets.Furniture.<이름>` 15개
  (`table1~4, miniCounter, counter, drawer, stool, aSign, wallShelf, frame, wallCase, parasol, tent, bottles5`).
  - glb 가구에는 **색·재질이 없어서**(흰색) Studio에서 Roblox 재질(Wood/Fabric/Metal/Glass)과 색을 입힘. 기계·천막만 원래 텍스처.
  - 모델 기준점 = **바닥 가운데**, 앞 = **-Z**(가져온 그대로는 +Z라 180° 돌림). 천막은 열린 면이 길 쪽이 되게 한 번 더 180°.
  - **주의**: 모델에 `PrimaryPart`를 정하면 기준점이 부품 가운데로 바뀜 → 가구가 바닥에 묻히거나 떠서 모두 `PrimaryPart = nil` + `WorldPivot`으로 고정함.
  - 원본 가져오기 장면은 `ServerStorage.Backup_1128.Import_store1128`에 보관.
- 설정: `G.FurnitureShop` (`GrowthConfig`)
  - `items` 13종: 이름·가격·최대 개수·`wall`(뒷벽)·`small`(작은 장식)·`display`(진열 칸). 가격·개수는 **임시 값**(사용자 확인 안 받음).
  - `refund = 0.5`(팔면 반값), `slotBase = 101`, `slotsEach = 8`.
  - `stall`: 2단계 파라솔 800, 3단계 천막 2500.
- 저장 데이터 (기본값으로 채워져서 스키마 버전 안 올림): `furniture = { {id, k} }`, `nextFurnId`, `stallDecor = 1`(1 없음 · 2 파라솔 · 3 천막). 산 가구 자리 = `layout["f<id>"]`.
- 서버 `BuildService` (`Remotes.BuildAction`):
  - `"shop"` 목록 · `"buy", key` 사기(빈자리 자동) · `"sell", "f<id>"` 팔기 · `"buyStall"` 노점 다음 단계.
  - 산 가구 = 부지 안 `Furn_<id>` 모델, 꾸미기 물건 key `f<id>`로 기존 옮기기·돌리기·겹침 검사를 그대로 씀.
  - 벽 물건(`wall`)은 뒷벽(메뉴판 깊이)에 `wallY` 높이로, 옆으로만. 작은 장식(`small`, 유리병)은 겹침 검사 없이 그 아래 가구 윗면에 놓임(`supportTop`).
  - 가게를 빌리기 전(노점)에는 가구를 못 삼. 노점 꾸미기만 삼.
  - 나가면 산 가구 모델과 노점 꾸미기를 치우고, 들어오면 다시 세움.
- 화면 `BuildClient`: 꾸미기 위쪽 **[🛒 가구 상점]**(버튼 이름 `ShopButton`) → 창(카드 목록, 노점이면 맨 앞에 노점 다음 단계). 산 가구를 고르면 아래 **[💰 팔기]**.
- **미니 카운터 진열**: 하나에 4×2 = 8칸. 칸 번호 = `101 + (가구 번호 - 1) × 8 + k` (`G.furnSlotRange`, `G.furnSlots`) → 다른 가구를 팔아도 번호 안 바뀜.
  - `G.openSlots`/`G.shelfSlots`에 더해짐(진열장 단계와 따로). `SalesService.furnitureSlot`이 카운터 윗면 자리 계산, 카운터를 옮기면 진열된 달고나도 다시 놓임.
  - `ShelfClient`: 미니 카운터 부품을 누르면 `ShelfPlace("f<id>", 위치)`.
  - 팔면 그 카운터에 진열된 달고나는 보관함으로.
- **노점 파라솔/천막**: `syncStall` — 노점(`shop.state == "stall"`)일 때만 `HandStationSpot` 자리에. 파라솔 기둥은 작업대 뒤(+3.2), 천막은 작업대를 덮게.
- 시험한 것: 미니 카운터·유리병·액자·진열 테이블 3 사기 → 미니 카운터에 3개 진열 → 4개 모두 팔기(반값), 상점 창 화면, 콘솔 오류 없음. 이 시험으로 사용자 계정 코인 약 2,175 줄어듦.
- 못 한 것: 실제 노점 계정에서 파라솔/천막 (편집 화면에 같은 계산으로 세워 자리만 확인), 폰 터치, 2인에서 산 가구 보이는지.

---

## 3. Studio 상태 (저장 버전 263)

**스크립트** — 아래 12개가 git 브랜치 파일과 체크섬 일치 (`x = (x*31 + byte) % 2147483647`, CR 제거).

| 파일 | 브랜치 | 체크섬 |
|---|---|---|
| `src/shared/CustomerRig.lua` | npc-quality | 407991873 |
| `src/server/Services/AlleyBuilder.lua` | edit-sync | 1754658559 |
| `src/server/Services/FactoryDisplay.lua` | edit-sync | 1580033841 |
| `src/server/Services/PlotService.lua` | edit-sync | 187295815 |
| `src/client/BuildClient.client.lua` | batch-1130 | 1683792361 |
| `src/client/MachineMakeScene.lua` | batch-1130 | 908106441 |
| `src/client/ShelfClient.client.lua` | batch-1130 | 2116056535 |
| `src/server/Services/BuildService.lua` | batch-1130 | 1443716921 |
| `src/server/Services/MachineDisplay.lua` | batch-1130 | 337098576 |
| `src/server/Services/OrderService.lua` | batch-1130 | 1903430980 |
| `src/server/Services/SalesService.lua` | batch-1130 | 1339916600 |
| `src/shared/GrowthConfig.lua` | batch-1130 | 1576991398 |

나머지 스크립트는 main(`e7e0292`)과 같음.

**에셋·장면**
- `ServerStorage.Assets.Furniture` — 가구 15개 (2-3 (5)).
- `ServerStorage.Assets.Customers` — 부엉이만 새 메시, 나머지 원래 것 (텍스처 번호: Kkuldanji 95133391161602, Ppogeuli 121510563582968, Mochi 134995924720544, Godeungeo 127781354671537, Pongpong 77888355356331, Dotori 99333226153752, Owl 113832002743327).
- `ServerStorage.Backup_1128` — 되돌리기용:
  `WorkstationLayout / MachineLayout / FactoryLayout / PlotLayout / AlleyStationery / AlleyMarket / "오락기 "`(바꾸기 전 틀),
  `CustomersOld`(교체 전 손님 5마리 사본), `CustomersNew_1128`(새로 만든 5마리, 지금 안 씀),
  `ImportedCustomers_v1`(첫 번째로 가져온 손님 3D), `Import_store1128`(가구 3D 원본 가져오기).
- `Workspace.Alley` — `Baked = true` (굳힌 골목, 잠금 풀림).
- `MachineLayout.Stage2.BodySideL/R/Back` — `SideSkin` Texture.
- 템플릿 위치: 2-2 참고 (1번 가게 자리).

---

## 4. 작업 방법 (이 프로젝트에서 검증된 것)

- **Rojo 안 씀**. Studio에는 MCP `execute_luau`로 넣고 체크섬으로 확인 (CLAUDE.md, memory `no-rojo`).
- **줄 단위 패치**: `tools/studio/mkpatch.py` (이번에 저장소로 옮김)
  ```
  python tools/studio/mkpatch.py <저장소> origin/main out.lua src/server/Services/X.lua=ServerScriptService.Server.Services.X ...
  ```
  → `out.lua` 내용을 execute_luau(Edit)로 실행. 전제: Studio 소스 = 기준 커밋(base). 실행 전에 Studio 체크섬이 base와 같은지 먼저 확인.
  큰 블록은 한 번에 붙이기 버거우면 먼저 `StringValue`에 넣고 패치 코드에서 읽어 쓰면 됨.
- 전체 체크섬: `tools/studio/checksum.py` (로컬) ↔ `tools/studio/studio_checksum.lua` (Studio).
- **Play 중에는 Edit 데이터모델을 못 씀**. 스크립트를 고치면 Play를 멈추고 다시 시작해야 반영.
- execute_luau 안에서 `require`한 모듈은 게임이 쓰는 것과 **다른 복사본** (실제 플레이어 데이터를 못 봄). 플레이어 데이터는 원격 함수(`BuildAction "get"` 등)나 DataStore 버전 기록으로 봄.
- 저장 데이터 버전 기록 보기 (Server, 읽기만): `DataStoreService:GetDataStore("DalgonaPlayer_v1")`, 키 `u_<UserId>`, 값은 `{ data = {...} }` 형태.
- `user_mouse_input`의 `instance_path`는 **이름이 같은 첫 번째 것**을 누름. 꾸미기 위쪽 줄에 버튼이 둘(`Button` = [처음 배치로], `ShopButton` = 가구 상점) — 이름으로 정확히 지정할 것.
- `screen_capture`는 카메라 위치를 꼭 넘김. 가끔 시간 초과 → 다시 시도하면 됨.
- Blender: `"D:\Blender 5.2\blender.exe" -b --factory-startup -P <스크립트> -- <인자>`. 경로에 한글(`레퍼런스`)이 있으면 OpenCV `imread/imwrite` 대신 `np.fromfile + imdecode / imencode().tofile` 사용.
- glb 가져오기는 **사용자가 Studio에서 직접** 함 (MCP로 메시 가져오기 불가). 가져오면 보통 `Workspace.Scene`에 들어옴.

---

## 5. 남은 일 (우선순위 순)

1. **세 브랜치 머지** (사용자 승인 후): `feat/npc-quality-1128`, `feat/edit-sync-1128`, `feat/batch-1130` → main. 파일이 안 겹쳐 충돌 없음. 머지 후 Studio = main.
2. **유리병 3D 가져오기**: `레퍼런스/bottle/dalgona_bottle.glb` (5개 묶음에서 1개만 떼어 냄, 0.94 × 1.46). 사용자가 가져오면 → 모델 이름 `bottle`로 `ServerStorage.Assets.Furniture`에 넣고 기준점 바닥 가운데·`PrimaryPart` 없음·유리 재질. 그 전까지 코드가 임시 유리병(Part)을 씀(`partBottle`).
3. **가구 상점 확인**: 가격·최대 개수 사용자 확인, 실제 노점 계정에서 파라솔/천막, 폰에서 가구 끌기·미니 카운터 누르기, 2인에서 산 가구 보이는지.
4. 사용자가 시킨 순서의 다음 항목 ("2부터 순서대로"):
   - ③ **D47 대량 납품** — 기획 확정(GDD 14장 D47: 주문 3칸, 100/250/500개, 상자 25개, 손님가 70% + 완료 +20%, 트럭 출고). 서버 저장·공장 제어대 [납품] 탭·셔터·트럭/상자 3D·뒷길이 필요한 큰 기능. 아직 시작 안 함.
   - ④ 문어·연꽃 뽑기 완주 확인 · ⑤ 로고·썸네일·아이콘.
   - 원래 ①②(벽면 진열장 `wall_case`, `user_furniture`)는 사용자가 새 가구 3D(store 1128)로 대신 줌 → 가구 상점으로 처리함. `레퍼런스/wall_case`, `user_furniture` glb는 안 씀.
5. **문서 반영**: `WORK_PRIORITIES.md`(묶음 1130 줄), `GAME_DESIGN_DOCUMENT.md`(가구 상점·노점 꾸미기 결정 D번호)에 아직 안 적음. 이 문서를 근거로 기획 세션이 정리하면 됨.
6. 확인 못 한 것 (이전부터): 폰 터치 입력 전반, 3단계 젓가락 반투명 최종값(0.6) 화면 확인.

---

## 6. 사용자 결정·주의 사항

- **고정 기능** (CLAUDE.md): `Steps/Pour` 한 방울씩 붓기, `BatterMesh` 누른 모양 — 이번 작업에서 안 건드림.
- **가구 배치(`layout`)가 비어 있음**: 저장 기록상 2026-11-28 22:49(KST) 저장부터 빔. 마지막으로 남아 있던 것은 21:59 저장 — `drawer(7,2,0) m2(7,-1,0) m3(9,-5,0) m4(2,5,0) poster(8,9,0) table1(-7,-7,0) table2(-9,0,0) table3(-1,-2,1)`. 사용자 "그대로 둬" → 되돌리지 않음. 다시 필요하다고 하면 이 값을 `layout`에 넣으면 됨.
- 손님 3D: 부엉이만 새 버전 (사용자 결정). 다른 손님을 다시 손볼지는 미정.
- 꾸미기에서 **계산대·유리 진열장은 안 옮김** (2026-11-27 사용자, 기존 규칙 유지).
- 시험용으로 사용자 계정 코인을 씀: 주문 판매(+30), 가구 사고 팔기(약 -2,175).
- 다른 세션: 에셋 세션 `local_741af95f`(가게 3D·슈퍼/문구사·곰돌 NPC 리깅 담당, 대기 중, 손님은 처음부터 A자 자세로 받으면 좋다는 의견을 남김), 기획 세션 `local_add42ddd`(대기 중).
