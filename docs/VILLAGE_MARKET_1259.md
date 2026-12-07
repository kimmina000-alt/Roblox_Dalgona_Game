# 마을 새 슈퍼 (묶음 1259, 브랜치 claude/market-1259-fn)

사용자: 마을 공용 슈퍼를 새 모델(`레퍼런스/1208 수퍼마켓.glb`)로 바꾸고 "선반 위에 설탕과 소다 진열 및 구매 기능과 아이스크림 냉장고 구매 기능 구현". 골목 슈퍼는 그대로.

## 코드가 새 슈퍼를 찾는 순서 (VillageService.newVillageMarket)
1. **편집 화면 틀 `Workspace.VillageMarketTemplate`** (Model): 편집 화면에 놓인 자리 그대로 씀. 게임 시작 때 원본은 ServerStorage로 옮기고 복제본을 씀. 장소 파일에는 원본이 그대로 남음 (골목 `AlleyMarket` 틀과 같은 방식).
2. **`ServerStorage.Assets.VillageMarket1259`** (예전 이름 `VillageMarket`도 찾음, Model, 3D 세션 약속): 기준점 = 바닥 가운데, 앞(-Z) = 문 = 광장 쪽. 마을 `DalgonaVillage.Spots.MarketSpot` 바닥에 그대로 PivotTo.
3. 둘 다 없으면 예전처럼 골목 슈퍼(`Workspace.Alley.AlleyMarket`)를 복제함.

새 슈퍼는 `AlleyBuilder.wrapMarket`가 골목 슈퍼와 같은 모양으로 감쌈: `Workspace.VillageShops.VillageMarket` 안에 `Building`(모델)이 들어가고, 공용 표시 `MarketDoor`·`MarketCounter`·`MarketOwner`·`MarketSpot`, 너구리 사장님 `Shopkeeper`가 붙음. 모델에는 속성 `ShelfRoot`·`Village`가 붙어서 ShelfShopService가 선반 물건을 걸고, MarketService·MarketClient가 계산대를 씀.

## 3D 세션 약속 (1259, 3D 세션 메시지)
- 계산대 BasePart `MarketCounter`, 문 `MarketDoor` → 감쌀 때 바깥 표시로 옮기고 모델 안 부품은 `_Model`을 붙여 이름을 바꿈 (버튼 겹침 방지)
- 선반 `Shelf_Sugar1`·`Shelf_Sugar2`(백·황, 둘 다 ItemId "sugar")·`Shelf_Soda1`, `AlwaysStock = true`
- 냉장고 누르는 판 `IceFreezer` (ItemId "iceCream", Fridge "IceFreezer", `OpenSound = true` → 코드가 기본 문 소리 id로 바꿈), 뚜껑 `FridgeLid = "IceFreezer"` + `LidSlideLocal`(모델 기준) → 놓은 뒤 월드 `LidSlide`로 바꿔 넣음
- 음료냉장고는 겉모습만
- 이름표 (사용자 1259): 백·황 칸 둘 다 재료 "설탕", 마우스 이름표만 "백설탕/황설탕 10개 · 750원". 부품 속성 `ShelfName`이 있으면 그 이름, 없으면 이름에 Sugar1/white → 백설탕, Sugar2/brown → 황설탕

## 모델 안에 넣을 것 (이름·속성, 일반)
| 무엇 | 부품 이름 | 속성 | 메모 |
|---|---|---|---|
| 문 자리 | `Mk_Pt_Door` (Part, 투명) | — | 문 바깥 1.5 칸 바닥 위. 부품 앞(-Z, LookVector)이 가게 밖. 길 안내·튜토리얼 목표 |
| 계산대 앞 | `Mk_Pt_Customer` (Part, 투명) | — | 플레이어가 서서 장보기 창을 여는 자리. 여기에 `MarketCounter = true`가 붙음 |
| 사장님 자리 | `Mk_Pt_Owner` (Part, 투명) | — | 계산대 뒤. 없으면 계산대 옆 1.8칸으로 어림 |
| 백설탕 선반 | 아무 이름 (예: `Item_white`) | `ItemId = "sugar"` | 투명한 누르는 상자. 보이는 3D(봉지·상자)는 이 부품의 자식 BasePart나 Decal |
| 황설탕 선반 | 아무 이름 (예: `Item_brown`) | `ItemId = "sugar"` | 같은 설탕 재료 (게임에 황설탕 재료가 따로 없음) |
| 식소다 선반 | 아무 이름 (예: `Item_soda`) | `ItemId = "soda"` | |
| 선반 한 줄이 메시 하나면 | — | `AlwaysStock = true` | 사도 안 사라짐. 없으면 사면 그 물건이 숨고 10분마다 다시 채움 |
| 아이스크림 냉장고 | 냉장고 몸통·안 아이스크림 메시 | `ItemId = "iceCream"`, `AlwaysStock = true`, `Fridge = "IceFridge"`, `OpenSound = "rbxassetid://9118124760"` | 누르면 아이스크림 10개 875원 (냉장고 보관) |
| 냉장고 뚜껑 | 뚜껑 메시 | 위 속성 + `FridgeLid = "IceFridge"`, `LidSlide = Vector3` (월드 기준 밀 거리) | 누를 때 열렸다 1.6초 뒤 닫힘 |
| 진열 묶음 | `Mk_Goods` (Folder/Model) | — | 있으면 멀리서 숨김(FarHide 80) |

누르기는 ClickDetector(거리 12) + 가려도 눌리게 ShelfTapClient. 물건에 마우스를 올리면 "설탕 10개 · 750원" 같은 이름표(ShelfHoverClient, 1259부터 마을 슈퍼도). 보관 한도(냉장고 단계)를 넘으면 "설탕은 지금 n개예요. 냉장고에는 100개까지라 …" 문구는 EconomyService 그대로.

## 아이스크림 (기존 설계, 바꾼 것 없음)
- 재료 `iceCream` (GrowthConfig.Ingredients): 10개 875원 (D75: 10개 35 × D78 돈 단위 25), 냉장고에 보관.
- 쓰는 곳: 디저트 바(Lv8 가구)의 **달고나 아이스크림** (Lv12, 아이스크림 1 + 콘 1 + 달고나 1, 1,125원). GDD D73·D75.
- 콘은 서랍장 재료라 계산대 장보기 창에서 삼 (선반에는 없음).

## 아직 안 한 것
- Studio Play 확인: 이 세션은 Studio에 스크립트를 넣지 않음 (묶음 시험 때 확인). 새 모델이 들어오면 `VillageMarketTemplate`로 놓고 위 표대로 속성을 붙이면 됨.
