# 1260 5단계 가게 내벽·외벽 꾸미기, 마을 문방구 새 모델 (브랜치 claude/decor-1260)

사용자: "5단계 가게 내벽, 외벽 메테리얼 따로 분리함. 둘 다 꾸미기에서 따로 설정할 수 있도록", "원래 5단계 가게에 있던 기능 그대로 전승", 문방구도 새 glb로.

## 내벽·외벽 (StoreGrowthRules · StoreGrowthService · StoreGrowthDecor)
- 3D 모델 부품 속성 `MatGroup`: 내벽 `"wallIn"`, 외벽 `"wallOut"`. 1~4단계는 지금처럼 `"wall"` 하나.
- 팔레트는 벽과 같음. 저장은 그대로 `storeDecor.colors[MatGroup] = 번호` (새 키 `wallIn`·`wallOut`만 늘어남, 저장 버전 그대로).
- 내벽·외벽을 안 골랐으면(키 없음) 벽 색을 따라감 (`R.pick`). "기본"을 고르면 0으로 적혀 원래 모습.
- 내벽·외벽 부품이 없는 단계(1~4)에서 벽 색을 고르면 내벽·외벽 기록을 지움 → 5단계가 되면 둘 다 그 벽 색.
- [꾸미기] 창 [색] 탭: 지금 건물에 내벽·외벽 부품이 있으면 "벽" 버튼 대신 "내벽"·"외벽" (벽 부품도 따로 있으면 셋 다). 버튼 폭 68 → 60 (9개까지 한 줄).
- 나머지 기능 부품·속성(진열 칸·WallDisplayCase·창문/문·간판·알바·손님 자리, FootSize·InteriorSize·InteriorCenter·ToolBoard)은 지금 `Store1230_Stage5`와 같은 이름으로 3D 세션이 넣음 → 코드 바꿀 것 없음. 회귀는 묶음 시험 때.

## 마을 문방구 (VillageService.newVillageStationery)
- 찾는 순서: 편집 화면 틀 `Workspace.VillageStationeryTemplate` → `ServerStorage.Assets.VillageStationery1260`(또는 `VillageStationery`)을 `DalgonaVillage.Spots.StationerySpot` 바닥에 PivotTo → 없으면 예전처럼 골목 문방구 복제.
- 모델 약속: 기준점 바닥 가운데, 앞 -Z = 문 = 광장 쪽. 문 표시 `Mk_Pt_Door`(투명), 모양틀 선반 판 속성 `Display = "cutters"`, 국자 탁자 `Display = "ladles"`(선택), 계산대 `St_Counter`(겉모습).
- 코드: 스크립트 지우고 모든 BasePart `Anchored = true`. 모델 안에 `St_Goods`나 `ItemId` 부품이 없으면 `AlleyBuilder.fillStationery`가 판에 도안 모양틀(ItemId "cutter" + ShapeId)·국자를 놓음 → 누르면 삼 (ShelfShopService, 골목과 같음).
- 감싼 모양: `Workspace.VillageShops.VillageStationery`(속성 Stationery·ShelfRoot·Village) 안 `Building` + `St_Goods`.
