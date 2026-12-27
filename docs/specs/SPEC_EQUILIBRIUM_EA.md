# Specification: TM_Equilibrium (`TM_Equilibrium.mq5`)

**Version:** 1.00  
**Target Symbol:** `XAUUSDm` (Exness Standard Cent `USC`, compatible with Standard `USD`)  
**Engine Type:** Pure MQL5 Tick-Driven Dual-Sided Auto-SL & Order-Balancing Volume Harvester  
**Magic Number:** `888001`  

---

## 1. Design Goals

1. **Dual-Sided Volume & Net-Positive Turnover:** Maintain controlled two-way (`BUY` + `SELL`) exposure to capture broker volume/rebate turnover while closing cycles and offset pairs with positive net profit (`Profit + Swap >= Target`).
2. **3-Stage Auto-SL Advancement (`AutoSLRatchet`):** Automatically advance Stop Loss on profitable legs through Breakeven (+ Spread + Buffer) and 2 accelerated ATR/point trailing stages so winners lock profit and become risk-free.
3. **Order Balancing (`OrderBalancer`):** Continuously reconcile open positions via:
   - **Full Basket Net Close** when aggregate basket PnL reaches `max(Balance * BasketTargetPct, MinBasketMoney)`.
   - **Pair / Multi-Winner Offset Close** pairing the deepest losing position with the highest profitable position(s) (using `PositionCloseBy` when opposite & equal volume, with sequential close fallback) whenever `CombinedNetPnL >= MinPairNet`.
4. **Capital-Agnostic 3-Tier Circuit Breakers (`SafetyGuard`):**
   - **Tier 1 (`SoftDD = 8.0%`):** Stop adding to the losing side; allow `AutoSLRatchet` and `OrderBalancer` to de-risk.
   - **Tier 2 (`HedgeLockDD = 14.0%`):** Neutralize net volume imbalance (`TotalBuyLot == TotalSellLot`) once to freeze floating drawdown.
   - **Tier 3 (`HardStopDD = 20.0%`):** Close all open positions immediately and enter a 24-hour cooldown to preserve >= 80% capital.

---

## 2. Cent-Account, Account Mode, Leverage & Capital Scaling Rules

- **Mandatory Hedging Mode:** `OnInit()` enforces `ACCOUNT_MARGIN_MODE_RETAIL_HEDGING` and returns `INIT_FAILED` on Netting accounts to prevent opposite orders from closing each other on the same tick.
- **Auto-Detection (2-Digit vs 3-Digit Gold):** `DetectBrokerPointScale(Digits)` automatically applies `1.0x` on 3-digit Exness `XAUUSDm` (`Point = 0.001`) and `0.1x` on 2-digit MetaQuotes-Demo `XAUUSD` (`Point = 0.01`) when `InpAutoDetectDigits = true`.
- **Recommended Leverage:**
  - **Exness Cent / Standard:** `1:2000` (optimal for `TM_Equilibrium` multi-order balancing on `$50–$200` Cent; avoids `1:50–1:100` margin lockouts and avoids `1:Unlimited` sudden pre-news/weekend drops to `1:200`).
  - **MT5 `MetaQuotes-Demo`:** `1:500` with `$5,000–$10,000` virtual balance.
- All PnL checks (`POSITION_PROFIT + POSITION_SWAP`) and `AccountInfoDouble(ACCOUNT_BALANCE / ACCOUNT_EQUITY)` operate natively in the broker's account currency (`USC` on Exness Cent, `USD` on Standard).
- **Lot Sizing Modes:**
  - `InpAutoScaleLot = false` (default): Uses `InpInitialLot = 0.01`.
  - `InpAutoScaleLot = true`: Computes `floor(Equity / InpCapitalPerMinLot) * InpMinLot`, clamped to `[InpMinLot, InpMaxLotPerOrder]`.
  - Recommended Cent capital for `0.01`: minimum `5,000 USC` ($50), optimal `10,000–20,000 USC` ($100–$200).

---

## 3. Module Architecture (`MQL5/Include/TM_Equilibrium/`)

| Module | Responsibility |
|---|---|
| `EquilibriumTypes.mqh` | `SBasketOrder`, `SBasketState`, `ESafetyMode`, `SEquilibriumMetrics` |
| `SafetyGuard.mqh` | Spread filter, GMT rollover blackout (`21:00–23:00`), Margin floor (`500%`), 3-Tier DD (`8% / 14% / 20%`), Hard-Stop cooldown |
| `DualEngine.mqh` | Two-way seed pair, empty-side re-seed with cooldown & delta cap, ATR-adaptive grid expansion (`MaxOrdersPerSide = 4`, gentle `1.20x` multiplier), mandatory emergency SL |
| `AutoSLRatchet.mqh` | 3-stage SL advancement (BE + spread + buffer -> Trail 1 -> Trail 2), preserving existing TP, respecting `TickSize`, `StopLevel`, `FreezeLevel` |
| `OrderBalancer.mqh` | Full Basket Net Close + Pair Offset Close (`PositionCloseBy` / sequential close) + volume tracking |
| `TM_Equilibrium.mq5` | Main EA orchestrating `OnInit`, `OnTick`, `OnDeinit`, chart HUD, and Strategy Tester CSV/metrics dump |

---

## 4. Default Parameters (`XAUUSDm` 3-Digit Gold, `1000 pts = $1.00`)

| Group | Parameter | Default | Purpose |
|---|---|---|---|
| Sizing | `InpInitialLot` | `0.01` | Base lot per seed order |
| Sizing | `InpAutoScaleLot` | `false` | Optional capital-proportional base lot |
| Sizing | `InpCapitalPerMinLot` | `10000.0` | Capital units (`USC`/`USD`) per `0.01` lot when auto-scaling |
| Sizing | `InpLotMult` | `1.20` | Gentle grid multiplier (no 2x Martingale) |
| Sizing | `InpMaxLotPerOrder` | `0.05` | Hard per-order lot cap |
| Dual Grid | `InpMaxOrdersPerSide` | `4` | Max concurrent orders per side (`BUY` / `SELL`) |
| Dual Grid | `InpMaxImbalanceLot` | `0.05` | Max `\|BuyLot - SellLot\|` before blocking same-direction additions |
| Dual Grid | `InpMinGridStepPoints` | `2500` | Min grid spacing (`$2.50` price move on 3-digit `XAUUSDm`) |
| Dual Grid | `InpGridATRMult` | `1.25` | Dynamic spacing floor `1.25 * ATR(M5)` |
| Dual Grid | `InpEmergencySLPoints` | `25000` | Catastrophe hard SL (`$25.00`) attached to every order |
| Auto-SL | `InpBE_TriggerPoints` | `1200` | Move SL to BE+spread at `+$1.20` (`max` with `0.8 * ATR_M5`) |
| Auto-SL | `InpBE_BufferPoints` | `150` | Profit lock buffer (`+$0.15`) above BE+spread |
| Auto-SL | `InpTrail1_TriggerPoints` | `2500` | Start Stage 1 trail at `+$2.50` |
| Auto-SL | `InpTrail1_DistPoints` | `1200` | Stage 1 trailing distance (`$1.20`) |
| Auto-SL | `InpTrail2_TriggerPoints` | `5000` | Start tight Stage 2 trail at `+$5.00` |
| Auto-SL | `InpTrail2_DistPoints` | `600` | Stage 2 trailing distance (`$0.60`) |
| Balancing | `InpBasketTargetPct` | `0.04` | Close full cycle when `cycleRealized + openFloating >= 0.04%` of Balance (`4 USC` / `10k`) |
| Balancing | `InpMinBasketMoney` | `2.5` | Min floor for full cycle close (`2.5 USC` / `$0.025`) |
| Balancing | `InpPairTargetPct` | `0.02` | Offset-close worst loser + top winner(s) at `>= 0.02%` of Balance (`2 USC` / `10k`) |
| Balancing | `InpMinPairMoney` | `1.0` | Min floor for pair close (`1.0 USC`) |
| Safety | `InpMaxSpreadPoints` | `500` | Max entry spread (`$0.50`, auto-scaled `0.1x` on 2-digit brokers) |
| Safety | `InpSoftDD_Pct` | `8.0` | Stop adding to losing side |
| Safety | `InpHedgeLockDD_Pct` | `14.0` | Neutralize net delta via balancing hedge |
| Safety | `InpHardStopDD_Pct` | `20.0` | Emergency CloseAll + 24h halt |
