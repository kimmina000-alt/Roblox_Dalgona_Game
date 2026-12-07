# 마을로 옮기기 (묶음 1258, 2026-12-08)

사용자 "새로 지은 마을로 모든 기능 옮기기". 가게 부지 i(1~6) = 달고나 마을 `Workspace.DalgonaVillage.Sites.Site<i>`.
켜고 끄기: `GrowthConfig.G.Plots.villageSites` (false면 예전 골목 부지). 자리는 매번 부품을 읽어서, 편집 화면에서 마을·자리 부품을 옮기면 따라감.

## 무엇이 어디로
| 기능 | 마을 자리 | 코드 |
|---|---|---|
| 접속·[내 가게로] | `Spots.Entry<i>` (없으면 부지 앞 6칸), LookVector 쪽을 봄 | PlotService.teleport |
| 가게 건물 | 성장 가게 단계 모델 `Workspace.StoreGrowthSites.StoreGrowth<i>.Stage<n>` (골목 ShopModel·바닥·울타리·간판은 숨김) | PlotService.fitVillage, StoreGrowthService |
| 간판 글 | `Spots.Sign<i>`의 OwnerLabel | PlotService |
| 리어카 | `Spots.Cart<i>` (부지 CartStandSpot을 옮김) | PlotService, CartService |
| 기계 2·3·4단계 | `Spots.MachineSlot<i>_2/_3/_4` | PlotService.fitVillage |
| 공장 문·공장 부지 | `Spots.FactoryDoor<i>`, `Spots.FactoryLot<i>` | PlotService, FactoryDisplay |
| 납품 트럭 | `Spots.DeliveryDock<i>`(멈춤)·`TruckSpawn<i>`·`TruckExit<i>`, 칠판은 납품 자리 옆. 셔터 문·롤러·상자 더미는 `Spots.DockDoor<i>` 등이 있으면 그 자리 | DeliveryService.buildDock |
| 진열 칸 | 지금 단계 모델 안 `Spot_Display1..n` (칸 수 = `G.StoreGrowth.displaySlots[단계]` = 6·6·10·14·18), 작업대 칸은 그대로 | SalesService.villageDisplay, G.villageDisplaySlots |
| 손님 | 광장 `Spots.CustomerSpawn<i>` → (`CustomerPath<i>_k`) → 단계 모델 `Spot_Customer` 줄 → `CustomerExit<i>`. 주문 손님 = `Spot_OrderSeat` | SalesService |
| 알바생 | 단계 모델 `Spot_Helper1..3`, 계산 = `Spot_Cashier`. 단계가 바뀌면 다시 세움 | GrowthService.villageHelperFoot·syncHelpers |
| 처음 나타나는 자리 | 마을 입구(`Spots.VillageSpawn`), 부지를 받으면 내 부지 앞 | VillageService |
| 게이트 | [골목으로] = 골목(슈퍼·문방구 거리) 입구, 골목 `AlleyPortal` = 마을 | VillageService |

단계 모델 안 자리 부품은 3D 세션 `tools/studio/store_spots_1258.lua`(Assets.Store1230_Stage1..5).

## 저장 (v24)
- `storeStage` 1~5, `storeDecor = { colors = { [MatGroup] = 색 번호 }, furn = { { key, x, z, r, hx, hz, fid } } }`.
- v23 → v24 처음 단계 = 지금까지 진행 (`G.storeStageFromProgress`): 공장 5, 기계 3단계+ 4, 월세·매입 가게 3, 노점 파라솔 2, 그 밖 1. 골목 꾸미기에 놓았던 가구 자리는 비워 보관함으로.
- 성장 조건 `G.StoreGrowth.stages[n] = { level, price }` (숫자만 바꾸면 됨): 2단계 Lv2·5,000원, 3단계 Lv4·20,000원, 4단계 Lv10·125,000원, 5단계 Lv20·1,000,000원 (기획 제안, 노트 1258-growth-costs.md).

## 사용자 결정
- 꾸미기는 하나(성장 가게): 가구 상점에서 산 가구(보관함)만 놓음, 같은 가구 두 번 못 놓음.
- 마을 가게는 월세 없이 항상 열림 (`G.shopOpen` = true, 월세 안 받음, 성장 화면 임대·월세·매입 줄 없음).
- 가게 단계는 진열 칸·겉모습만 바꿈. 기계·공장 등은 지금처럼 따로(레벨·구매) 열림.
- 진열 칸: 6·6·10·14·18 (5단계 18칸).
- 손님이 든 달고나: 모양 면이 밖, 가슴 높이 (`SALES.eat.chestGap`·`biteLift`).
- 골목 빈 부지 6칸 = 장식 거리 (`Workspace.Alley.Fill1258`, 3D 세션 `tools/studio/alley_fill_1258.lua`).
