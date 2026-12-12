# 달고나 골목 (Dalgona Alley) — 작업 메모

- 사용자는 한국어로 쓴다. 답도 한국어로.
- 원본은 GitHub(`kimmina000-alt/Roblox_Dalgona_Game`). 기능마다 브랜치, 사용자가 승인하면 `main`에 머지한다.
- `레퍼런스/`는 커밋하지 않는다.
- 계획: `docs/DEVELOPMENT_PLAN.md` (4장 미니게임, 6장 개발 순서), 움직임 기준값: `docs/MOTION_REFERENCE_ANALYSIS.md`.
- 최근 인수인계: `docs/HANDOFF_1130.md` (2026-11-28~30: 손님 3D, 편집 화면 = 게임 화면, 가구 상점, 머지 안 된 브랜치·Studio 상태).
- 여러 AI가 같이 일하는 규칙·Studio 동기화 도구·시험 방법·지금 상태: `docs/AI_COLLAB_GUIDE.md` (다른 AI는 `AGENTS.md`부터).

## 코드 구조 (Rojo, `default.project.json`)
| 폴더 | Studio 위치 | 내용 |
|---|---|---|
| `src/shared` | ReplicatedStorage.Shared | `DalgonaConfig`(수치), `GrowthConfig`(저장·부지·재료·레벨 수치, Phase 2), `Scoring`(Q 공식, 서버·클라 공용), `CutterShapes`(도안 외곽선, 자동 생성), `ShapeCatalog`(도안 목록·가격), `CutterRig`(작업대 틀에 도안 끼우기) |
| `src/server` | ServerScriptService.Server | `ServerMain`, `Services/ProductionService`(세션·서버 점수, `hooks.canStart/onResult`로 경제 연결), `Services/PlayerDataService`(DataStore 저장: 스키마 버전·MIGRATIONS, 세션 잠금, 60초 자동 저장, 퇴장·BindToClose 저장), `Services/PlotService`(가게 부지 6칸 `workspace.ShopPlots`: 배정·반환·이름 간판, 손 작업대 자리·기계 1자리·공장 문 자리), `Services/EconomyService`(재료 상점, 제작 끝 → 재료 소비·재고·EXP·레벨업, HUD 상태 전송), `Services/WorkstationBuilder`(작업대를 Part로 생성), `Services/FactoryBuilder`(Lv5 공장 배치·색칠), `Services/StallDecor`(깅엄 식탁보·러그·색감 보정, 1단계 꾸미기: 은박지·설탕 결정·틀 쟁반·막대 통·포장 달고나 진열대, 테이블 오른쪽 +6 포장 공간 PackArea: 매트·비닐 통·빵끈 통) |
| `src/client` | StarterPlayerScripts.Client | `MakingClient`(진입점), `Hud`(코인·레벨·재료·보관함 HUD + 재료 상점, 제작 화면 중엔 숨김), `Making/`(Ui, CameraRig, Pointer, Station, Stir, Heat, Dalgona, SugarLook, Fx, Sfx, ChopstickPicker, CutterPicker, Toon=도구 만화 외곽선, ChopstickCup=젓가락 통, BatterMesh=EditableMesh 반죽, Showcase=완성 달고나(포장했으면 포장째) 화면 정중앙에 띄워 보여 주기, Ppopgi=뽑기(7단계, 선택: 바늘로 점선 긁기, 판정은 shared/PpopgiRules), Supplies=재료가 0이면 작업대 통을 빈 통으로, Pack=모양 찍기 뒤 포장할지 고르면 테이블 오른쪽 포장 공간에서 네모 비닐 씌우기·빵끈 집어 두 번 끌어 묶기, HelperLadles=화로 위 알바생 국자 움직임, FoamMesh=소다 많이 넣었을 때 국자 넘쳐 흘러내리는 거품 3D, BagShape=입구 벌린 포장 봉투 정점 데이터(자동 생성, `tools/blender/bag.py`)), `Making/Steps/`(Stick=막대 꽂기 포함, Bread=달고나빵: 붓기 뒤 누르기 대신 설탕 가루 뿌리기)(단계마다 모듈 1개), `MenuBoard`(뒷벽 메뉴판 그림에 달고나빵 줄 얹기) |

미니게임 단계는 모듈 하나씩 (Luau 로컬 변수 200개 제한).

## 고정 (사용자가 "너무 좋다, 고정해" 한 것 — 바꾸지 말 것, 2026-11-20)
- 반죽 붓기: `Steps/Pour` 한 방울씩 떨어뜨리기 (먼저 떨어진 방울과 경계가 흐려지며 이어짐). 2026-11-21 사용자가 바꿈: 국자를 눌러 철판 위로 끌면 국자 그릇 아래로 떨어지고, 누른 채로 끌면 따라 떨어짐 (국자는 붓는 동안에도 보임). 예전 오른쪽 반투명 판(`Ui:setPad`)은 안 씀.
- 누른 모양: `BatterMesh.rebuild` 가운데 평평하게 내려앉고 가장자리 두툼한 둥근 턱 (RIM_* 값), 기포는 부을 때 보이다 서서히 사라짐.
- 다른 기능을 고치다 이 둘이 달라지면 안 된다. 바꿔야 하면 먼저 사용자에게 묻는다.

## 에셋 (Rojo 밖, Studio에만 있음)
- `ServerStorage.Assets.LadleMesh`: 사용자가 만든 구리 국자 (`레퍼런스/dalgona_gukja.glb`를 Studio에서 가져옴). `WorkstationBuilder.attachLadleMesh`가 투명한 판정용 원기둥 `Ladle.Bowl`에 맞춰 붙인다. 게임 코드는 계속 `Bowl` 기준으로 움직인다.
- `ServerStorage.Assets.BrazierMesh / CoalMesh / CoalBurntMesh`: 사용자가 만든 화로·연탄·다 탄 연탄 (`레퍼런스/dalgona_wharo.glb`). 화로는 CorrodedMetal(낡은 금속). 연탄은 `WorkstationBuilder.setCoal(ws, 남은 양)`으로 높이·색이 바뀌고, 작업대 속성 `CoalLeft`에 남는다. 한 판 끝날 때마다 서버가 0.1씩 줄이고, 0이면 다음 판 시작 때 새 연탄.
- `ServerStorage.Assets.PresserMesh`: 누름판 (`dalgona_nulumpan.glb`), 금속 + 국자와 같은 광택 텍스처.
- `ReplicatedStorage.Assets.Chopsticks`: 나무젓가락·포장지 7조각 (`dalgona_joggalack.glb`). 클라이언트도 써야 해서 ReplicatedStorage. 조각마다 속성 `Offset`(짝 안에서 상대 위치). 포장지 = 흰 종이, 젓가락 = 연한 나무. 제작 시작 때 `Making/ChopstickPicker`가 고르기 연출을 하고, 고른 한 짝(`Chosen`)으로 젓는다.
- `ServerStorage.Assets.Factory`: Lv5 달고나 공장 (Claude가 `tools/blender/factory.py`로 만든 `레퍼런스/factory/dalgona_factory.glb`, 부품 45개, 텍스처 포함). 가져온 방향: Blender (x,y,z) → 모델 (-x, z, y), 앞 = -Z. 벽은 뒤·왼쪽 끝에만 있고 오른쪽 짧은 끝(배출 상자 쪽, 모델 -X)이 열려 있음. 2026-11-22부터 `FactoryDisplay`가 해금된 가게 뒤 공장 부지(`Plot<i>.FactoryLot`, 28×44)에 -90° 돌려 놓아 그 열린 끝이 가게 뒷문을 봄 (공용 (0,0,30) 공장은 없앰).
- `ServerStorage.Assets.MachineLine`: Lv4 연속 생산 설비(컨베이어 라인, `factory.py ... line` → `레퍼런스/line/dalgona_line.glb`, 부품 39개). `MachineDisplay`가 가게 기계 자리(`Plot<i>.Machine`, 4단계)에 줄여 놓음 (시험 자리는 없앰). 2·3단계 판매기·자판기는 `MachineDisplay`가 부품으로 만듦. 공장과 라인 모두 파스텔 사탕 공장 그림체(2026-11-19).
- 4단계 가게 기계(2026-11-27 사용자 참고 사진 스테인리스 설비)는 이제 `MachineDisplay.buildLine`이 부품으로 세움 (MachineLine 에셋·MachineLayout.Stage4 사탕 공장 틀은 가게 기계에 안 씀). 재질은 MaterialService의 MaterialVariant `L4BrushedSteel1·L4DarkMetal3·L4IvoryEnamel1·L4Brass2`(Studio Assistant generate_material로 만든 재질 그림, 없으면 코드가 그림 id로 만듦).
- 5단계 공장 라인(2026-11-27 사용자 참고 사진 스테인리스 생산 라인)은 `FactoryLine5.build`가 부품으로 세움: FactoryDisplay가 FactoryLayout 틀의 예전 Line_·Deco_ 라인을 지우고 같은 자리에 놓음 (틀에 S5_Line이 있으면 그대로). 제어대 `Fac_Console`, 벨트 길 `Fac_Pt_BeltStart/End`, 결과물 통 `Fac_Output`.
- `ServerStorage.Assets.StarCutterMesh`: 예전 별 틀 (지금은 안 씀, 도안 틀 전체로 바뀜).
- 도안 틀 전체 (`ReplicatedStorage.Assets.Cutters` — 클라이언트 미리 보기·교체에 필요, 메시 이름 `Cutter_<id>`, 금속 광택 SteelShine 넣어 둠): `tools/blender/cutters.py` → `레퍼런스/dalgona_cutters.glb`(Cutter_<id>, 23개). 사용자 모형틀(3D.blend 모형틀1~8)이 있는 도안은 그 모델, 없는 도안은 `shapes.py`로 생성. 안쪽 선이 있는 도안(문어·호랑이·공룡·궁전·Master 4종)은 먼저 `python tools/blender/design_shapes.py`(OpenCV) → `shape_data.json`. `src/shared/CutterShapes.lua`는 자동 생성.
- `ServerStorage.Assets.SugarBowlMesh / SugarHeapMesh / SodaCanMesh / SodaLabelMesh / SodaPowderMesh / WoodSpoonMesh / TinSpoonMesh`: Claude가 `tools/blender/props.py`로 만든 양은 설탕 그릇·소다 깡통·숟가락 (`레퍼런스/dalgona_props.glb`). 빌더가 붙이고 게임용 부품은 투명하게 남김. 스크립트를 다시 돌리면 `PROP_CENTER` 값도 같이 고친다.
- `ReplicatedStorage.Assets.Fx`: 설탕 결정·설탕 더미·소다 가루·부푼 거품 (`tools/blender/fx.py` → `레퍼런스/dalgona_fx.glb`). 클라이언트 `Making/Fx`가 쓰고, 없으면 예전 Part 모양.
- 포장 봉투(입구 벌린 모양)는 Studio 에셋 없이 `tools/blender/bag.py`가 `src/client/Making/BagShape.lua`(정점)를 만들고, `Pack`이 EditableMesh로 조립. 실행: `"D:\Blender 5.2\blender.exe" -b --factory-startup -P tools/blender/bag.py -- <레퍼런스/bag> <저장소 루트>`
- **손님 새 그림 (2026-12-12): 게임에는 병아리(Pongpong)만 새 모델로 바뀌었고, 나머지 6마리는 아직 예전 모델.** 새 병아리 = 그림 AI가 새로 칠한 것을 정리한 `레퍼런스/npc/tidy/dalgona_customer_Pongpong.glb`. `Assets.Customers`와 `Assets.TripCustomers`(0.8배) 두 곳을 같이 바꾸고, 메시와 `CustomerRig` 값도 꼭 같이 바꾼다. 옛것은 `ServerStorage.Backup_1212_Chick`. 나머지 6마리는 `레퍼런스/npc/ai_blank/`(백지 모델·프롬프트, `tools/blender/npc_blank.py`)로 그림을 받는 중. `npc_tidy.py`를 병아리로 다시 돌리면 새 그림이 덮어써진다. 메시를 다룬 뒤에는 면 방향(부피 부호)도 잰다 (병아리 몸통이 뒤집힌 적 있음).
- `ServerStorage.Assets.Customers`: 손님 NPC 7종 (사용자 디자인 동물 손님, 2026-11-22). `tools/blender/customers.py` → `레퍼런스/customers/dalgona_customers.glb`, 같이 `src/shared/CustomerRig.lua`(부품 가운데·크기·관절·입·손, 자동 생성). Folder 안 `Customer_<id>` Model, 그 안 MeshPart `<id>_Head/_Body/_ArmL/_ArmR/_LegL/_LegR` (Anchored, 충돌 끔, PrimaryPart = Body, 팔레트 텍스처 1장 공용). Humanoid 없이 부품 나눔: 판매 코드가 관절 기준으로 부품 CFrame을 놓아 걷기·먹기. 사용자가 가장 가벼운 버전을 고름 (손님 1명 삼각형 4,800~8,100개) — 털 결·잔 곱슬은 넣지 말 것. 뽀글이(Ppogeuli)는 2026-11-25부터 사용자가 만든 강아지 `레퍼런스/dog1.glb`를 부위별로 나눠 씀 (그 glb는 Mirror가 적용 안 돼 한쪽만 있어서 스크립트가 X 대칭으로 채우고 색을 칠함, 삼각형 2,094개). 실행: `"D:\Blender 5.2\blender.exe" -b --factory-startup -P tools/blender/customers.py -- <레퍼런스/customers> <저장소 루트>`
- `BatterMesh`(반죽 3D)는 EditableMesh (2026-11-20 사용자가 Experience Settings > Security에서 켬). 정점을 직접 움직여 부은 결·누른 모양·찍힌 홈을 표현. 삼각형 한도(약 2만 개) 때문에 SEG 160 × RINGS 48. 꺼지면 예전 접힌 메시로 돌아감.
- glb는 Roblox로 가져오면 앞뒤(Z)가 뒤집힌다. 다른 메시를 바꿀 때도 방향을 화면으로 먼저 확인한다.
- glb의 금속도·거칠기 값(Principled BSDF 숫자)은 Roblox로 넘어오지 않는다. 그래서 `LadleMesh` 안에 SurfaceAppearance `CopperShine`을 직접 넣었다: 금속도 텍스처 `rbxassetid://75555295293901`(0.95), 거칠기 텍스처 `rbxassetid://116334782975968`(0.25), 색 (214,132,72). `rbxasset://` 내장 텍스처는 게임 안에서 막혀서 쓸 수 없다.

- 가게 작업대 틀 = 편집 모드 `Workspace.WorkstationLayout` (ㄷ자 카운터, (-50,0,10), 2026-11-21 교체). 사용자가 물건 자리를 직접 옮긴다 (막대 통 `Stage1Decor.StickBox`, 비닐 통 `PackArea.BagBin`, 빵끈 통 `PackArea.TieBox`는 묶음). 게임 시작 때 서버가 Workspace에서 빼서 `ServerStorage.Assets.WorkstationTemplate`으로 쓰고(`syncCounter`), 꾸미기(dress·streetLayout)는 다시 안 한다. 예전 노점 틀 백업: `ServerStorage.Backup.WorkstationTemplate_Old`. `counterLayout`·`StallDecor` 값을 바꿔도 저장된 틀에는 안 들어가므로, 다시 만들려면 사용자에게 먼저 묻는다 (옮긴 자리가 사라짐).

- 가게 부지 틀 = 편집 모드 `Workspace.PlotLayout` (부지 하나, 속성 `PlotCFrame` = 기준, 2026-11-22). 사용자가 울타리·건물·간판·파라솔·자리 표시·공장 문·입구를 직접 옮기거나 크기·색을 바꾸고, 부품을 지우거나 새로 넣을 수 있다. 서버(`PlotService`)가 코드로 6칸을 만든 뒤 부품 속성 `LayoutKey`로 틀과 맞춰 6칸 모두에 옮긴다 (게임 중에는 ServerStorage로 옮겨 안 보임). 작업대·기계·공장 부지는 이 틀에 없다. 진열대는 틀 안 `DisplayShelf`로 고친다 (`PlotService.applyChild`, 칸 Slot1~10 자리 = 진열 자리, 손님은 몸통 앞에 섬, 칸은 지워도 숨김만). 손 작업대는 노점·월세 밀림일 때 `HandStationSpot`(가게 밖), 월세를 내고 열리면 `HandStationInside`(가게 안, 게임에서는 안 보임) 가운데에 놓인다 (`PlotService.placeWorkstation`, 알바생·알바 국자도 같이 옮김). 바닥(Floor)·입구(Entry)·간판(Sign)·셔터·간판판(Header)·임대 종이·기계 자리·공장 문짝은 지워도 숨김만 됨.
- 공장 틀 = 편집 모드 `Workspace.FactoryLayout` (칠한 공장을 Plot1 공장 부지 자리에 놓은 것, 속성 `LotCFrame` = 그 부지 기준, 2026-11-22). 사용자가 공장 부품을 옮기거나 색·크기를 바꾸고 넣고 뺄 수 있다. 서버 `FactoryDisplay`가 시작 때 ServerStorage로 옮기고, 해금된 가게마다 `Assets.Factory`+style() 대신 이걸 복제해 같은 자리 관계로 놓는다. 부품 이름을 바꾸면 움직임(Anim)·제어대가 안 붙으니 이름은 그대로 둔다. 안의 `Lot`(바닥·울타리·표지판)은 6칸 공장 부지 모두에 옮겨짐 (바닥·표지판은 지워도 숨김만).
- 가게 건물 = 사용자 가게 3D `PlotLayout.ShopModel` (2026-11-23, 1.5배, 폭 46.7 × 깊이 82, 앞 가게 + 왼쪽 복도 + 뒤 자체 공장 방 안쪽 약 40×40, 부품 속성 Role). 속성 `CloneWhole`이라 `PlotService`가 6칸에 통째로 복제(계층·효과 유지). 간판 글씨 `OwnerName` = 주인 닉네임. 옛 가게 몸체·공장 방(폭 91)·꾸미기는 `ServerStorage.Backup_NewShop_1123`. 같은 줄 간격 `G.Plots.spacing` = 55. 진열 칸은 모델 유리 진열장 안, 가게 안 작업대 자리는 카운터와 뒷벽 사이, 기계 자리는 뒷벽(2·3단계 = 모델의 기계로 만든 `MachineLayout.Stage2/3` 틀), 공장 문은 왼쪽 복도 입구, 공장 기계는 모델 공장 방 가운데(FactoryLayout의 LotCFrame도 새 문 기준). 숨김만 되는 틀 부품은 글씨·그림도 꺼짐.
- 가게 안 손 작업대는 클라이언트 `Making/ViewScale`(`WorkstationScale.client.lua`)이 내 화면에서만 1/2로 보이게 함 (서버 값은 원래 크기, 속성 AtInside·ViewOrigin은 PlotService가 넣음). 내가 만들 때는 MakingClient가 `setFull(ws, true)`로 원래 크기. 알바생 미니미는 원래 크기(사용자 결정).
- 가게 가구 배치 (2026-11-23 사용자): 진열 10칸 = 유리 진열장 1~4(왼쪽부터, 앞 이름표 카드 Card1~4에 도안 이름) · 오른쪽 벽 걸이판 5~8 · 작은 탁자 9·10 (PlotLayout.DisplayShelf Slot 자리). 손님은 틀 부품 `CustomerSpot`(카운터 앞 의자 옆, 편집 화면에서 옮김) 자리에서 그 앞(LookVector)을 보고 주문. 가게 안 손 작업대 = 예전 ㄷ자 테이블 자리, 4단계 기계 = 진열장 옆 1.4배.
- 기계 여러 대 (D32, 2026-11-23 일반 타이쿤 방식): 단계마다 고정 자리 `Plot<i>.MachineSlot2·3·4`(PlotLayout 틀, 바닥 판은 안 보임, 4단계는 벽 따라 90°). 사면 나타나고 앞 단계도 남아 모두 같이 돎. 저장은 그대로 `machineStage` = 가장 높은 단계, 기계마다 `machine.ts[id]`·`shapes[id]`. 슬롯 속성 Stage(샀으면 n, 아니면 1)·Owned·Running…, 도안 `GrowthAction("machineShape", id, 단계)`, 상태 `growth.machine.machines`. 옛 `MachineSlot` 하나에는 바뀌는 동안 가장 높은 단계를 계속 보냄(MachineDisplay·MachineClient가 새 슬롯으로 옮기면 없앰).
- 기계 틀 = 편집 모드 `Workspace.MachineLayout` 안 `Stage2`(철제 판매기)·`Stage3`(분홍 자판기)·`Stage4`(연속 생산 설비), 2026-11-22. 각 모델 안 분홍 판 `SlotAnchor` = 기계 자리 기준이라 모델째 옮겨도 그대로, 부품만 옮기면 바뀜. 가게 안 기계 위치는 PlotLayout의 `MachineSlot`을 옮긴다. `MachineDisplay`가 시작 때 ServerStorage로 옮김.
- 세 틀 모두 공통 모듈 `Services/LayoutTemplate`(LayoutKey = 경로#번째로 맞춤). 틀 부품 이름을 바꾸면 새 부품으로 취급된다.

- `ServerStorage.Assets.Furniture.<이름>`: 가구 상점 가구 15개 (사용자 `레퍼런스/store 1128.glb`, 색·재질은 Studio에서 입힘). 기준점 = 바닥 가운데, 앞 = -Z, `PrimaryPart` 없음 (정하면 기준점이 바뀜). 유리병(`bottle`)은 `레퍼런스/bottle/dalgona_bottle.glb`를 가져와야 함.
- 리어카 출장 3D (1244, GDD 26, 서버 약속 = 노트 `cart-trip-1244-api.md` 5장): `ServerStorage.Assets.Carts.Cart1` (펼친 리어카, 출장지·가게 옆 공용, 실은 달고나 자리 `ItemSpot1~20` = 앞 선반 2줄, 윗판 = 속성 `ToolBoard`·`ToolBoardSize` 휴대 화로 자리, 진열 선반 `DisplayShelf`) + `Carts.Cart1Stand`(접은 모습, 예비), `Assets.TripPlaces.School` (학교 앞, 플레이어마다 복제, 표시 부품 `PlayerSpawn`·`CartSpot`·`StationSpot`(= 리어카 윗판, 속성 BoardSize; 땅 예비 `StationSpotGround`)·`CustomerSpawn1~3`·`QueueSpot1~8`·`ExitSpot`·`Bell`), `Assets.TripCustomers` (아이 손님 = `Assets.Customers` 0.8배, 기준점 발 가운데, 속성 RigScale). Part로 만듦: `tools/studio/cart_trip_1244.lua`를 Studio에서 돌리면 다시 만듦 (있던 것은 `ServerStorage.Backup_1244_Cart`로). 기준점 바닥 가운데, 앞 -Z = 손님. 가게 옆 리어카 자리 = `PlotLayout` 틀 부품 `CartStandSpot` (서버가 `Carts.Cart1Stand`를 세움, 게임에선 숨김). 1298부터 Cart1·Cart1Stand는 Blender 메시 (`tools/blender/cart_trip.py` → `레퍼런스/cart_trip/dalgona_cart.glb`, 가져온 뒤 `tools/studio/cart_1298.lua`로 조립, 예전 Part판은 `ServerStorage.Backup_1298_Cart`). 간판 없음. 펼친 파라솔(Fabric·ParasolMetal·ParasolWire·Bulbs, 속성 `HideInMaking`)은 출장지 만들기 화면에서 클라이언트 `CartMakingHide.client.lua`가 내 화면에서만 숨김.
- 달고나 마을 (1253, 사용자 마을 그림): 편집 화면 `Workspace.DalgonaVillage` (기준 (0,0,740), 골목 남쪽 빈 땅, `tools/studio/village_1253.lua`로 다시 만듦 → 있던 것은 `ServerStorage.Backup_1253_Village`). 안 `Sites.Site1~6` = 개인 부지 가게 자리(가게 부지 i번 주인의 성장 1~5단계, `StoreGrowthService`가 자리마다 `Workspace.StoreGrowthSites.StoreGrowth<i>`), `Spots` = 리어카 `Cart1~6`·간판 `Sign1~6`·`MarketSpot`/`StationerySpot`(골목 슈퍼·문방구 복제, 기능 그대로 `Workspace.VillageShops`)·`VillageSpawn`·`GatePortal`([골목으로]·[내 가게로])·`AlleyPortal`(골목 스폰 옆 [달고나 마을]). 1255부터 3층: 1층 y0 = 부지·슈퍼·문방구·광장, 2층 y14(축대 z 920) = 제작/업그레이드·확장 구역, 3층 y28(z 984) = 학교, 가운데 계단 두 줄. 1255 좌우 뒤집음(그림대로): 입구에서 보면 부지 1~3·슈퍼·업그레이드 = 왼쪽(+x), 빌더 맨 끝 mirror(). 1258: 마을 폭 420, 부지마다 가게 뒤(사이트 로컬 +Z) 공장 부지·납품 자리·트럭 길, Spots에 `Entry<i>`·`CustomerSpawn<i>`·`CustomerExit<i>`·`FactoryLot<i>`·`FactoryDoor<i>`·`DeliveryDock<i>`·`TruckSpawn<i>`/`TruckExit<i>`·`MachineSlot<i>_2/3/4`·`DockDoor<i>`(속성 Hide, 열린 공장 부지라 셔터 숨김)·`DockRoller<i>`·`DockBoxPile<i>`(투명, 뜻은 노트 1258-spots.md). 성장 단계 모델 안 자리 `Spot_Stand·Spot_Customer·Spot_OrderSeat·Spot_Cashier(3~5)·Spot_Helper1~3(2~5)·Spot_Display1..n`(진열 6/6/10/14/18)은 `tools/studio/store_spots_1258.lua`. 속성 `EditPreview` = 편집 화면 미리보기(게임 시작 때 지움). 사용자 결정: 마을 부지 = 성장·제작만(판매는 골목 부지), 성장 시험용(조건·저장 없음), 학교·업그레이드·확장 구역은 겉모습만. 마을이 있으면 예전 `StoreGrowthSite` 한 곳은 안 씀. 학교 계단 2줄(1307, 사용자 사진)은 `North.SchoolStairs.Flight1/2` = Blender 메시(`tools/blender/school_stairs.py` → `레퍼런스/school_stairs/`, 충돌 끔) + 투명 판정 Part `Walk`(단·비탈길·옆벽·가운데 난간, 난간 판정 높이 5.5), 조립 `tools/studio/school_stairs_1307.lua`, 예전 Part 계단은 `ServerStorage.Backup_1307_Stairs`. 3층 학교(1308, 사용자 사진 3장)는 `North.School1308.Mesh` = Blender 메시 13개(`tools/blender/school.py` → `레퍼런스/school/`, 삼각형 약 6,200, 충돌 끔, 원점 (0.4912, 31.79, 1040), 거울 없음) + 투명 판정 `Walk`(화단 축대·계단 3곳·건물·교문 기둥 등, 화단 벽 막 높이 5.5), 조립 `tools/studio/school_1308.lua`, 옛 학교·국기봉·국기·운동장 판은 `ServerStorage.Backup_1308_School`. 계단 비탈길 하얀 연석은 1309에 지움(`ServerStorage.Backup_1309_Curb`). 개인 부지 경계 = 돌담(1310, 사용자가 후보 5개 중 1번): `DalgonaVillage.StoneWalls1310.Walls<i>` = Blender 한 토막 메시(`tools/blender/village_walls.py` → `레퍼런스/village_walls/dalgona_wall_stone.glb`)를 부지 양옆·뒤(가운데 32칸은 트럭 길로 비움)에 이어 붙임, 앞은 열림, 투명 판정 `WallBlock` 높이 5.5, 조립 `tools/studio/stone_walls_1310.lua`, 예전 나무 울타리는 `ServerStorage.Backup_1310_Fence`. 마을 바깥 시골 풍경(1311, 사용자 드론 사진 3장) = `Workspace.Rural1311` (Persistent, 메시 14개 약 2만 삼각형, 논·밭·비닐하우스·농로·전봇대·과수원·집·읍내·산, 충돌 없음, 마을 안·골목 쪽은 비움): `tools/blender/rural_map.py` → `레퍼런스/rural/`, 조립 `tools/studio/rural_1311.lua`. 마을 동쪽 밖 `TreeCompare1284`(나무 비교 구역)와 겹침.
- `Workspace.Alley` 속성 `Baked = true`: 굳힌 골목. 편집 화면에서 고친 그대로 게임에 씀 (`AlleyBuilder.build`). 1258: 가게 부지가 마을로 가서 골목 빈 부지 6칸은 `Alley.Fill1258`(작은 가게 정면 8채·쉼터·노점, `tools/studio/alley_fill_1258.lua`로 다시 만듦)로 채움 — 골목 부지를 되살리면(G.Plots.villageSites=false) 이 폴더를 지움. 틀 자리 맞춤은 `tools/studio/edit_preview.lua`.

## Studio 동기화
- Studio 장소: "Vantablack_Dev의 장소: 11172026_1" (placeId 122010099115917).
- **Rojo는 쓰지 않는다** (2026-11-24 사용자 결정, 토큰을 너무 많이 씀). `rojo serve`를 켜지 않고 사용자에게 Connect를 부탁하지 않는다. `default.project.json`은 폴더 구조 참고용으로만 남긴다.
- 스크립트는 **Studio MCP**(`multi_edit` / `execute_luau`로 `Source` 설정)로 넣는다.
- **평소에는 세션이 Studio에 넣지 않는다.** 자기 브랜치에 커밋·푸시만 한다.
- **묶음 끝 시험 때 한 세션(시험 담당 = 저장·가게 부지 세션)만** Studio에 넣는다:
  1. 시험 브랜치(`test/batch-<날짜>`)와 Studio 스크립트를 체크섬(`x = (x*31 + byte) % 2147483647`, CRLF → LF로 바꿔 계산)으로 비교한다.
  2. **다른 스크립트만** `Source`를 넣고, 새 스크립트는 만들고, 시험 브랜치에 없는 스크립트는 지운다.
  3. 다시 체크섬으로 전부 같은지 확인한 뒤 시험한다.
- main 머지 뒤 장소 저장은 머지한 세션(달고나 게임 세션)이 한 번 한다.
- 예외: 화면을 직접 봐야만 고칠 수 있는 일은 그 세션이 MCP로 확인만 하고 되돌린다(장소 저장 안 함).
- Studio 전용 에셋(ServerStorage.Assets, ReplicatedStorage.Assets, Workspace 모델·속성)은 MCP로 다룬다.
- Play를 켜기 전에 서로 알린다.
- 스트리밍 반경 `Workspace.StreamingTargetRadius = 256` (2026-11-22, 장소에 저장).

## 테스트
- Play → 작업대 앞에서 E (또는 클라이언트에서 `MakingClient.StartMaking:Fire()`).
- Studio에서만 `MakingClient.TestPointer:Fire(down, x, y)`로 손가락 입력을 프레임 단위로 넣을 수 있다 (자동 테스트용).
  MCP 마우스 입력은 실제 속도보다 느리게 실행돼서 젓기 속도 판정 테스트에는 맞지 않는다.
- MCP `screen_capture`는 카메라 위치를 꼭 넘긴다 (안 넘기면 플레이 카메라를 Custom으로 되돌림). 제작 중에는 CameraRig가 매 프레임 카메라를 다시 고정한다.
- 결과는 출력창 `[Making] result ...`(클라)와 `[Production] ...`(서버)에 단계별 점수가 찍힌다.
