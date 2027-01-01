//+------------------------------------------------------------------+
//|                                               TM_Equilibrium.mq5 |
//|     Dual-Sided Auto-SL & Order-Balancing Volume Harvester        |
//|     Target: XAUUSDm (Exness Standard Cent / Standard)            |
//|                                       Copyright 2026, TM-EA      |
//+------------------------------------------------------------------+
#property copyright "TM-EA"
#property link      "https://github.com/TM-EA"
#property version   "1.30"
#property description "TM_Equilibrium - Trend-Biased Dual Pair + Auto-SL + Auto-Unwind HedgeLock + StaleOrderTrim"
#property strict

#include "..\Include\TM_EA\SymbolSpecs.mqh"
#include "..\Include\TM_EA\TradeExecutor.mqh"
#include "..\Include\TM_EA\Logger.mqh"
#include "..\Include\TM_Equilibrium\EquilibriumTypes.mqh"
#include "..\Include\TM_Equilibrium\SafetyGuard.mqh"
#include "..\Include\TM_Equilibrium\AutoSLRatchet.mqh"
#include "..\Include\TM_Equilibrium\OrderBalancer.mqh"
#include "..\Include\TM_Equilibrium\DualEngine.mqh"

//+------------------------------------------------------------------+
//| Input Parameters                                                 |
//+------------------------------------------------------------------+
input group "=== IDENTITY & EXECUTION ==="
input bool            InpEnabled              = true;      // Enable EA
input bool            InpDrainMode            = false;     // Drain Mode: stop new entries/reseeds, keep managing open orders until flat
input int             InpMagicNumber          = 888001;    // Magic Number
input string          InpTradeComment         = "TM_EQ";   // Trade Comment Prefix
input bool            InpAutoDetectDigits     = true;      // Auto-scale points for 2-digit (MT5 Demo) & 3-digit (Exness)
input int             InpDeviationPoints      = 25;        // Max Slippage (canonical 3-digit pts)
input ENUM_TIMEFRAMES InpATR_TF               = PERIOD_M5; // ATR Timeframe for Grid & SL
input int             InpATR_Period           = 14;        // ATR Period

input group "=== CAPITAL & LOT SIZING (CENT / STANDARD) ==="
input double          InpInitialLot           = 0.01;      // Base Seed Lot (default 0.01)
input bool            InpAutoScaleLot         = false;     // Auto-scale base lot by Equity
input double          InpCapitalPerMinLot     = 10000.0;   // Capital per 0.01 lot if AutoScale=true (10000 USC = $100)
input double          InpLotMultiplier        = 1.20;      // Grid Lot Multiplier (1.0 - 1.5 safe)
input double          InpMaxLotPerOrder       = 0.05;      // Max Lot per single order

input group "=== DUAL-SIDED GRID ENGINE ==="
input int             InpMaxOrdersPerSide     = 4;         // Max open orders per side (BUY / SELL)
input double          InpMaxImbalanceLot      = 0.03;      // Max |BuyLot - SellLot| imbalance cap (tight balanced default)
input int             InpMinGridStepPoints    = 2500;      // Min grid step in points (2500 = $2.50 on 3-digit XAUUSDm)
input double          InpGridATRMult          = 1.25;      // Dynamic step floor = k * ATR(M5)
input bool            InpUseEmergencySL       = false;     // Place hard negative SL on server (false = no negative SL; rely on DD/Hedge guards)
input int             InpEmergencySLPoints    = 60000;     // Catastrophe hard SL if enabled (60000 = $60.00 on 3-digit XAUUSDm)
input double          InpEmergencySLAtrMult   = 20.0;      // Catastrophe SL ATR floor if enabled
input bool            InpAutoReseedEmptySide  = true;      // Re-open empty side after winner closes
input int             InpCycleCooldownSec     = 10;        // Seconds before seeding next cycle after Basket Close
input int             InpReseedCooldownSec    = 60;        // Min seconds between empty-side reseeds
input int             InpTrimSideCooldownSec  = 900;       // Pause grid re-entry on same side after REALIZED_TRIM (seconds)

input group "=== TREND-BIASED PAIR LOT SIZING ==="
input bool            InpEnableTrendBias      = true;      // Skew seed/reseed pair lot toward trend direction
input ENUM_TIMEFRAMES InpTrendTF              = PERIOD_M15;// Timeframe for trend EMA detection
input int             InpTrendFastEMA         = 21;        // Fast EMA period
input int             InpTrendSlowEMA         = 50;        // Slow EMA period
input double          InpTrendLotExtra        = 0.01;      // Extra lot added to trend side (0 = use multiplier)
input double          InpTrendLotMult         = 1.50;      // Trend-side lot multiplier (when TrendLotExtra = 0)
input double          InpTrendMinGapATR       = 0.15;      // Min |FastEMA-SlowEMA| / ATR to confirm trend (else equal lots)

input group "=== AUTO-SL RATCHET (3 STAGES) ==="
input bool            InpEnableAutoSL         = true;      // Enable 3-Stage Auto-SL Advancement
input int             InpBE_TriggerPoints     = 1200;      // Stage 1: BE trigger (1200 = $1.20 on 3-digit XAUUSDm)
input double          InpBE_AtrMult           = 0.80;      // Stage 1: BE ATR trigger floor
input int             InpBE_BufferPoints      = 150;       // Stage 1: Profit buffer above BE + Spread ($0.15)
input int             InpTrail1_TriggerPts    = 2500;      // Stage 2: Lock Trail start ($2.50)
input int             InpTrail1_DistPts       = 1200;      // Stage 2: Trail distance ($1.20)
input double          InpTrail1_AtrMult       = 0.80;      // Stage 2: Trail ATR floor
input int             InpTrail2_TriggerPts    = 5000;      // Stage 3: Tight Trail start ($5.00)
input int             InpTrail2_DistPts       = 600;       // Stage 3: Tight Trail distance ($0.60)
input double          InpTrail2_AtrMult       = 0.40;      // Stage 3: Tight Trail ATR floor
input int             InpTrailStepPoints      = 150;       // Min SL modification step ($0.15)

input group "=== ORDER BALANCING & TAKE PROFIT ==="
input bool            InpUsePctTarget         = true;      // Use % of Balance for Basket/Pair Targets
input double          InpBasketTargetPct      = 0.10;      // Full Cycle Net Profit Target (% of Balance, S2 optimal)
input double          InpBasketTargetMoney    = 5.0;       // Fixed Cycle Target (USC/USD if UsePctTarget=false)
input double          InpMinBasketMoney       = 5.0;       // Min Floor for Cycle Close (USC/USD)
input bool            InpEnablePairBalancing  = true;      // Enable Pair/Multi-Winner Offset Balancing
input double          InpPairTargetPct        = 0.04;      // Min Net Profit (% Balance) to close offset pair
input double          InpMinPairMoney         = 2.0;       // Min Floor for Pair Close (USC/USD)
input int             InpMinOrdersForPair     = 3;         // Min total open orders before Pair Balancing
input bool            InpUseCloseBy           = true;      // Use PositionCloseBy for opposite equal-lot pairs
input int             InpStaleOrderHours      = 48;        // Trim stuck losing orders older than N hours (0 = off)
input double          InpStaleTrimFloorMoney  = -1.0;      // Min net after stale trim via cycleRealized (e.g. -1.0)

input group "=== 3-TIER SAFETY & CIRCUIT BREAKERS ==="
input int             InpMaxSpreadPoints      = 500;       // Max allowed spread (canonical 3-digit pts: 500 = $0.50)
input int             InpBrokerGMTOffset      = 0;         // Broker Server GMT Offset (0 for Exness)
input bool            InpBlockRollover        = true;      // Pause new entries during GMT rollover
input int             InpRolloverStartGMT     = 21;        // Rollover Blackout Start (GMT Hour)
input int             InpRolloverEndGMT       = 23;        // Rollover Blackout End (GMT Hour)
input double          InpMinMarginLevelPct    = 500.0;     // Min Margin Level % for new orders
input double          InpSoftDD_Pct           = 8.0;       // Tier 1: Stop adding losing grid (% Balance)
input double          InpHedgeLockDD_Pct      = 14.0;      // Tier 2: Neutralize NetLot hedge lock (% Balance)
input double          InpHardStopDD_Pct       = 20.0;      // Tier 3: Emergency CloseAll & Halt (% Balance floating DD)
input double          InpMaxGlobalDD_Pct      = 20.0;      // Global Equity Stop from PeakEquity % (0 = disabled)
input double          InpDailyMaxLoss_Pct     = 0.0;       // Daily Max Loss % (0 = disabled so HedgeLock 14% manages swings; MaxGlobalDD 20% stays active)
input int             InpHardStopCooldownHrs  = 24;        // Cooldown hours after Tier 3 / Global Hard Stop

input group "=== DISPLAY & REBATE TRACKING ==="
input bool            InpShowHUD              = true;      // Show live HUD on chart
input double          InpRebatePerLot         = 0.0;       // Estimated rebate per lot (in account currency, e.g. 50 USC or 5.0 USD)

//+------------------------------------------------------------------+
//| Global Instances & State                                         |
//+------------------------------------------------------------------+
CSymbolSpecs        g_specs;
CTradeExecutor      g_executor;
CLogger             g_logger;
CSafetyGuard        g_safety;
CAutoSLRatchet      g_slRatchet;
COrderBalancer      g_balancer;
CDualEngine         g_dual;

SBasketState        g_state;
SEquilibriumMetrics g_metrics;

int                 g_atrHandle = INVALID_HANDLE;
int                 g_fastEmaHandle = INVALID_HANDLE;
int                 g_slowEmaHandle = INVALID_HANDLE;
double              g_initBalance = 0.0;
datetime            g_lastHudUpdate = 0;
datetime            g_cycleStartTime = 0;
double              g_pointScale = 1.0;
int                 g_effMinGridStepPts = 2500;
int                 g_effMaxSpreadPts = 500;

//+------------------------------------------------------------------+
//| Helper: Sum Realized PnL in Current Active Cycle                 |
//+------------------------------------------------------------------+
double ComputeCycleRealizedPnL(const datetime cycleStart)
{
   if(cycleStart <= 0)
      return 0.0;

   double realized = 0.0;
   if(!HistorySelect(cycleStart, TimeCurrent()))
      return 0.0;

   int total = HistoryDealsTotal();
   for(int i = 0; i < total; i++)
   {
      ulong dt = HistoryDealGetTicket(i);
      if(dt == 0) continue;
      if(HistoryDealGetString(dt, DEAL_SYMBOL) != _Symbol) continue;
      if((int)HistoryDealGetInteger(dt, DEAL_MAGIC) != InpMagicNumber) continue;

      ENUM_DEAL_ENTRY entryType = (ENUM_DEAL_ENTRY)HistoryDealGetInteger(dt, DEAL_ENTRY);
      if(entryType == DEAL_ENTRY_OUT || entryType == DEAL_ENTRY_INOUT)
      {
         realized += HistoryDealGetDouble(dt, DEAL_PROFIT) +
                     HistoryDealGetDouble(dt, DEAL_COMMISSION) +
                     HistoryDealGetDouble(dt, DEAL_SWAP);
      }
   }
   return realized;
}

void SyncBasketAndCycleState(const datetime now)
{
   RefreshBasketState(_Symbol, InpMagicNumber, g_state);
   if(g_state.totalOrders == 0)
   {
      g_cycleStartTime = 0;
      g_state.cycleRealized = 0.0;
      g_state.cycleNetProfit = 0.0;
      return;
   }

   if(g_cycleStartTime == 0)
   {
      // Anchor cycle start at earliest open position time
      datetime minT = g_state.orders[0].openTime;
      for(int i = 1; i < g_state.totalOrders; i++)
      {
         if(g_state.orders[i].openTime < minT)
            minT = g_state.orders[i].openTime;
      }
      g_cycleStartTime = (minT > 0) ? minT : now;
   }

   g_state.cycleRealized = ComputeCycleRealizedPnL(g_cycleStartTime);
   g_state.cycleNetProfit = g_state.cycleRealized + g_state.totalProfit;
}

//+------------------------------------------------------------------+
//| Helper: Fetch Current ATR(M5) with Safe Fallback                 |
//+------------------------------------------------------------------+
double GetCurrentATR()
{
   if(g_atrHandle == INVALID_HANDLE)
      return (double)g_effMinGridStepPts * g_specs.Point;

   double buf[];
   ArraySetAsSeries(buf, true);
   if(CopyBuffer(g_atrHandle, 0, 1, 1, buf) == 1 && buf[0] > 0.0)
      return buf[0];

   return (double)g_effMinGridStepPts * g_specs.Point;
}

//+------------------------------------------------------------------+
//| Helper: Trend Direction (+1 UP, -1 DOWN, 0 FLAT)                 |
//+------------------------------------------------------------------+
int GetTrendDirection(const double atrRef)
{
   if(!InpEnableTrendBias || g_fastEmaHandle == INVALID_HANDLE || g_slowEmaHandle == INVALID_HANDLE)
      return 0;

   double fBuf[], sBuf[];
   ArraySetAsSeries(fBuf, true);
   ArraySetAsSeries(sBuf, true);
   if(CopyBuffer(g_fastEmaHandle, 0, 1, 1, fBuf) != 1 || CopyBuffer(g_slowEmaHandle, 0, 1, 1, sBuf) != 1)
      return 0;

   double diff = fBuf[0] - sBuf[0];
   double minGap = MathMax(0.0, atrRef * InpTrendMinGapATR);
   double mid = (SymbolInfoDouble(_Symbol, SYMBOL_BID) + SymbolInfoDouble(_Symbol, SYMBOL_ASK)) * 0.5;
   if(diff > minGap && mid >= fBuf[0]) return 1;
   if(diff < -minGap && mid <= fBuf[0]) return -1;
   return 0;
}

string TrendDirName(const int dir)
{
   if(dir > 0) return "UP (+BUY)";
   if(dir < 0) return "DOWN (+SELL)";
   return "FLAT (1:1)";
}

//+------------------------------------------------------------------+
//| Helper: Format Safety Mode String                                |
//+------------------------------------------------------------------+
string SafetyModeName(const ESafetyMode mode)
{
   switch(mode)
   {
      case SAFE_NORMAL:       return "NORMAL";
      case SAFE_SOFT_DD:      return "TIER-1 SOFT_DD (No Grid Add)";
      case SAFE_HEDGE_LOCKED: return "TIER-2 HEDGE_LOCKED";
      case SAFE_HARD_HALTED:  return "TIER-3 HARD_HALTED";
   }
   return "UNKNOWN";
}

#define TM_EQ_VERSION "1.30"
#define TM_EQ_VER_OBJ "TM_EQ_VER_LABEL"

void CreateVersionLabel()
{
   if((bool)MQLInfoInteger(MQL_OPTIMIZATION))
      return;

   if(ObjectFind(0, TM_EQ_VER_OBJ) < 0)
      ObjectCreate(0, TM_EQ_VER_OBJ, OBJ_LABEL, 0, 0, 0);

   ObjectSetInteger(0, TM_EQ_VER_OBJ, OBJPROP_CORNER, CORNER_RIGHT_UPPER);
   ObjectSetInteger(0, TM_EQ_VER_OBJ, OBJPROP_ANCHOR, ANCHOR_RIGHT_UPPER);
   ObjectSetInteger(0, TM_EQ_VER_OBJ, OBJPROP_XDISTANCE, 12);
   ObjectSetInteger(0, TM_EQ_VER_OBJ, OBJPROP_YDISTANCE, 24);
   ObjectSetInteger(0, TM_EQ_VER_OBJ, OBJPROP_COLOR, clrGold);
   ObjectSetInteger(0, TM_EQ_VER_OBJ, OBJPROP_FONTSIZE, 9);
   ObjectSetString(0, TM_EQ_VER_OBJ, OBJPROP_FONT, "Consolas");
   ObjectSetInteger(0, TM_EQ_VER_OBJ, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, TM_EQ_VER_OBJ, OBJPROP_HIDDEN, true);
   ObjectSetString(0, TM_EQ_VER_OBJ, OBJPROP_TEXT,
                   StringFormat("TM_Equilibrium v%s%s", TM_EQ_VERSION, InpDrainMode ? " [DRAIN]" : ""));
   ChartRedraw(0);
}

void RemoveVersionLabel()
{
   if(ObjectFind(0, TM_EQ_VER_OBJ) >= 0)
      ObjectDelete(0, TM_EQ_VER_OBJ);
}

//+------------------------------------------------------------------+
//| Render Mini HUD on Chart                                         |
//+------------------------------------------------------------------+
void UpdateHUD(const ESafetyMode mode, const double spreadPts, const double atrM5, const int trendDir)
{
   if(!InpShowHUD || (bool)MQLInfoInteger(MQL_OPTIMIZATION))
      return;

   datetime now = TimeCurrent();
   if(now - g_lastHudUpdate < 1 && !(bool)MQLInfoInteger(MQL_TESTER))
      return;
   g_lastHudUpdate = now;

   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
   string cur = AccountInfoString(ACCOUNT_CURRENCY);

   string rebateLine = "";
   if(InpRebatePerLot > 0.0)
      rebateLine = StringFormat(" | Est.Rebate: %.2f %s", g_metrics.totalTradedLots * InpRebatePerLot, cur);

   string drainTag = InpDrainMode ? " [DRAINING - No New Entries]" : "";
   string hud = StringFormat(
      "=== TM_Equilibrium v%s (%s | %dd, Scale %.1fx | Magic %d)%s ===\n"
      "Mode: %s | Trend: %s | HardSL: %s\n"
      "Spread: %.0f / %d pts ($%.2f) | ATR(M5): %.3f\n"
      "Balance: %.2f %s | Equity: %.2f %s | MaxDD: %.2f%% | Peak: %.2f\n"
      "Orders: BUY=%d (%.2f lot, %.2f) | SELL=%d (%.2f lot, %.2f)\n"
      "NetLot: %+.2f | Open: %+.2f | CycleNet: %+.2f %s\n"
      "Cycles: %d | PairsBalanced: %d | SL Moves: %d | TradedLots: %.2f%s",
      TM_EQ_VERSION, _Symbol, g_specs.Digits, g_pointScale, InpMagicNumber, drainTag,
      SafetyModeName(mode), TrendDirName(trendDir), (InpUseEmergencySL ? "ON" : "OFF"),
      spreadPts, g_effMaxSpreadPts, spreadPts * g_specs.Point, atrM5,
      bal, cur, eq, cur, g_metrics.maxDrawdownPct, g_metrics.peakEquity,
      g_state.buyCount, g_state.buyLot, g_state.buyProfit,
      g_state.sellCount, g_state.sellLot, g_state.sellProfit,
      g_state.netLot, g_state.totalProfit, g_state.cycleNetProfit, cur,
      g_metrics.cyclesClosed, g_metrics.pairsBalanced, g_metrics.slMovesCount, g_metrics.totalTradedLots, rebateLine
   );
   Comment(hud);
}

//+------------------------------------------------------------------+
//| Dump Strategy Tester Report to Common Files                      |
//+------------------------------------------------------------------+
void DumpTesterStats()
{
   if(!(bool)MQLInfoInteger(MQL_TESTER))
      return;

   double finalBal = AccountInfoDouble(ACCOUNT_BALANCE);
   double grossProfit = 0.0, grossLoss = 0.0, totalTradedVol = 0.0;
   int closedDeals = 0, wins = 0, losses = 0, consecLoss = 0, maxConsecLoss = 0;

   HistorySelect(0, TimeCurrent());
   int total = HistoryDealsTotal();
   for(int i = 0; i < total; i++)
   {
      ulong dt = HistoryDealGetTicket(i);
      if(dt == 0) continue;
      if(HistoryDealGetString(dt, DEAL_SYMBOL) != _Symbol) continue;
      if((int)HistoryDealGetInteger(dt, DEAL_MAGIC) != InpMagicNumber) continue;

      ENUM_DEAL_ENTRY entryType = (ENUM_DEAL_ENTRY)HistoryDealGetInteger(dt, DEAL_ENTRY);
      if(entryType == DEAL_ENTRY_IN)
      {
         totalTradedVol += HistoryDealGetDouble(dt, DEAL_VOLUME);
         continue;
      }
      if(entryType != DEAL_ENTRY_OUT && entryType != DEAL_ENTRY_INOUT)
         continue;

      double p = HistoryDealGetDouble(dt, DEAL_PROFIT) +
                 HistoryDealGetDouble(dt, DEAL_COMMISSION) +
                 HistoryDealGetDouble(dt, DEAL_SWAP);
      closedDeals++;
      if(p > 0.0)
      {
         grossProfit += p;
         wins++;
         consecLoss = 0;
      }
      else if(p < 0.0)
      {
         grossLoss += MathAbs(p);
         losses++;
         consecLoss++;
         if(consecLoss > maxConsecLoss) maxConsecLoss = consecLoss;
      }
   }

   double netProfit = finalBal - g_initBalance;
   double pf = (grossLoss > 0.0) ? (grossProfit / grossLoss) : (grossProfit > 0.0 ? 99.99 : 0.0);
   double winRate = (closedDeals > 0) ? (100.0 * wins / closedDeals) : 0.0;

   string outFile = StringFormat("TM_Equilibrium_report_%s.csv", _Symbol);
   int h = FileOpen(outFile, FILE_WRITE | FILE_CSV | FILE_COMMON | FILE_ANSI, ',');
   if(h != INVALID_HANDLE)
   {
      FileWrite(h, "Expert", "Symbol", "InitBalance", "FinalBalance", "NetProfit", "ProfitFactor",
                   "ClosedDeals", "WinRatePct", "MaxDDPct", "MaxConsecLoss",
                   "TotalTradedLots", "CyclesClosed", "PairsBalanced", "SLMoves", "HedgeLocks", "HardStops");
      FileWrite(h, "TM_Equilibrium", _Symbol,
                   DoubleToString(g_initBalance, 2),
                   DoubleToString(finalBal, 2),
                   DoubleToString(netProfit, 2),
                   DoubleToString(pf, 3),
                   IntegerToString(closedDeals),
                   DoubleToString(winRate, 2),
                   DoubleToString(g_metrics.maxDrawdownPct, 2),
                   IntegerToString(maxConsecLoss),
                   DoubleToString(totalTradedVol, 2),
                   IntegerToString(g_metrics.cyclesClosed),
                   IntegerToString(g_metrics.pairsBalanced),
                   IntegerToString(g_metrics.slMovesCount),
                   IntegerToString(g_metrics.hedgeLocksTriggered),
                   IntegerToString(g_metrics.hardStopsTriggered));
      FileClose(h);
   }

   g_logger.Log(StringFormat(
      "TESTER SUMMARY | Net=%.2f OpenEnd=%.2f PF=%.3f Deals=%d WR=%.1f%% MaxDD=%.2f%% TradedLots=%.2f Cycles=%d Pairs=%d SLMoves=%d HedgeLocks=%d HardStops=%d",
      netProfit, g_state.totalProfit, pf, closedDeals, winRate, g_metrics.maxDrawdownPct, totalTradedVol,
      g_metrics.cyclesClosed, g_metrics.pairsBalanced, g_metrics.slMovesCount,
      g_metrics.hedgeLocksTriggered, g_metrics.hardStopsTriggered
   ));
}

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   if(!g_specs.Refresh(_Symbol))
   {
      Print("TM_Equilibrium init failed: unable to read symbol specs for ", _Symbol);
      return INIT_FAILED;
   }

   ENUM_ACCOUNT_MARGIN_MODE marginMode = (ENUM_ACCOUNT_MARGIN_MODE)AccountInfoInteger(ACCOUNT_MARGIN_MODE);
   if(marginMode != ACCOUNT_MARGIN_MODE_RETAIL_HEDGING)
   {
      Print("TM_Equilibrium init FAILED: Account is NOT in Hedging mode (mode=", EnumToString(marginMode),
            "). Dual-sided order balancing requires an MT5 Hedging account (e.g. Exness Standard Cent).");
      return INIT_FAILED;
   }

   g_pointScale = InpAutoDetectDigits ? DetectBrokerPointScale(g_specs.Digits) : 1.0;

   int effDeviationPts     = ScaleCanonicalPoints(InpDeviationPoints, g_pointScale, 5);
   g_effMaxSpreadPts       = ScaleCanonicalPoints(InpMaxSpreadPoints, g_pointScale, 10);
   g_effMinGridStepPts     = ScaleCanonicalPoints(InpMinGridStepPoints, g_pointScale, 10);
   int effEmergencySLPts   = ScaleCanonicalPoints(InpEmergencySLPoints, g_pointScale, 100);
   int effBeTriggerPts     = ScaleCanonicalPoints(InpBE_TriggerPoints, g_pointScale, 10);
   int effBeBufferPts      = ScaleCanonicalPoints(InpBE_BufferPoints, g_pointScale, 5);
   int effTrail1TrigPts    = ScaleCanonicalPoints(InpTrail1_TriggerPts, g_pointScale, 10);
   int effTrail1DistPts    = ScaleCanonicalPoints(InpTrail1_DistPts, g_pointScale, 10);
   int effTrail2TrigPts    = ScaleCanonicalPoints(InpTrail2_TriggerPts, g_pointScale, 10);
   int effTrail2DistPts    = ScaleCanonicalPoints(InpTrail2_DistPts, g_pointScale, 10);
   int effTrailStepPts     = ScaleCanonicalPoints(InpTrailStepPoints, g_pointScale, 5);

   g_executor.Init(InpMagicNumber, effDeviationPts, _Symbol);
   g_logger.Init(_Symbol, InpMagicNumber);

   g_safety.Configure(g_effMaxSpreadPts, InpBrokerGMTOffset, InpBlockRollover,
                      InpRolloverStartGMT, InpRolloverEndGMT, InpMinMarginLevelPct,
                      InpSoftDD_Pct, InpHedgeLockDD_Pct, InpHardStopDD_Pct, InpHardStopCooldownHrs,
                      InpMaxGlobalDD_Pct, InpDailyMaxLoss_Pct);

   g_slRatchet.Configure(InpMagicNumber, InpEnableAutoSL,
                         effBeTriggerPts, effBeBufferPts, InpBE_AtrMult,
                         effTrail1TrigPts, effTrail1DistPts, InpTrail1_AtrMult,
                         effTrail2TrigPts, effTrail2DistPts, InpTrail2_AtrMult,
                         effTrailStepPts);

   g_balancer.Configure(InpMagicNumber, effDeviationPts, g_executor.GetSelectedFilling(),
                        InpUsePctTarget, InpBasketTargetPct, InpBasketTargetMoney, InpMinBasketMoney,
                        InpEnablePairBalancing, InpPairTargetPct, InpMinPairMoney,
                        InpMinOrdersForPair, InpUseCloseBy,
                        InpStaleOrderHours, InpStaleTrimFloorMoney);

   g_dual.Configure(InpInitialLot, InpAutoScaleLot, InpCapitalPerMinLot,
                    InpLotMultiplier, InpMaxLotPerOrder, InpMaxOrdersPerSide, InpMaxImbalanceLot,
                    g_effMinGridStepPts, InpGridATRMult, effEmergencySLPts, InpEmergencySLAtrMult,
                    InpAutoReseedEmptySide, InpCycleCooldownSec, InpReseedCooldownSec, InpTradeComment,
                    InpUseEmergencySL, InpTrimSideCooldownSec,
                    InpEnableTrendBias, InpTrendLotMult, InpTrendLotExtra);

   g_atrHandle = iATR(_Symbol, InpATR_TF, InpATR_Period);
   if(g_atrHandle == INVALID_HANDLE)
   {
      Print("TM_Equilibrium init failed: invalid ATR handle");
      return INIT_FAILED;
   }

   if(InpEnableTrendBias)
   {
      g_fastEmaHandle = iMA(_Symbol, InpTrendTF, MathMax(2, InpTrendFastEMA), 0, MODE_EMA, PRICE_CLOSE);
      g_slowEmaHandle = iMA(_Symbol, InpTrendTF, MathMax(3, InpTrendSlowEMA), 0, MODE_EMA, PRICE_CLOSE);
      if(g_fastEmaHandle == INVALID_HANDLE || g_slowEmaHandle == INVALID_HANDLE)
      {
         Print("TM_Equilibrium init failed: invalid Trend EMA handle");
         return INIT_FAILED;
      }
   }

   g_initBalance = AccountInfoDouble(ACCOUNT_BALANCE);
   g_metrics.Reset(AccountInfoDouble(ACCOUNT_EQUITY));

   g_logger.Log(StringFormat("Initialized %s (%s | Digits=%d | Scale=%.1fx | MaxSpread=%d pts) | Currency=%s | Balance=%.2f | BaseLot=%.2f | Soft/Hedge/Hard=%.1f%%/%.1f%%/%.1f%%",
                _Symbol, AccountInfoString(ACCOUNT_SERVER), g_specs.Digits, g_pointScale, g_effMaxSpreadPts,
                AccountInfoString(ACCOUNT_CURRENCY), g_initBalance, InpInitialLot,
                InpSoftDD_Pct, InpHedgeLockDD_Pct, InpHardStopDD_Pct));

   CreateVersionLabel();
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(g_atrHandle != INVALID_HANDLE)
   {
      IndicatorRelease(g_atrHandle);
      g_atrHandle = INVALID_HANDLE;
   }
   if(g_fastEmaHandle != INVALID_HANDLE)
   {
      IndicatorRelease(g_fastEmaHandle);
      g_fastEmaHandle = INVALID_HANDLE;
   }
   if(g_slowEmaHandle != INVALID_HANDLE)
   {
      IndicatorRelease(g_slowEmaHandle);
      g_slowEmaHandle = INVALID_HANDLE;
   }
   DumpTesterStats();
   g_logger.Deinit();
   RemoveVersionLabel();
   Comment("");
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   if(!InpEnabled)
      return;

   if(!g_specs.Refresh(_Symbol))
      return;

   datetime now = TimeCurrent();
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   if(bid <= 0.0 || ask <= 0.0)
      return;

   double spreadPts = (ask - bid) / g_specs.Point;
   double atrM5 = GetCurrentATR();
   int trendDir = GetTrendDirection(atrM5);

   // 1. Snapshot current basket & cycle realized state
   SyncBasketAndCycleState(now);

   // 2. Evaluate 3-Tier Safety & Circuit Breakers
   string safetyEvent = "";
   ESafetyMode mode = g_safety.EvaluateAndProtect(g_executor, _Symbol, g_state, now, g_metrics, safetyEvent);
   if(safetyEvent != "")
      g_logger.Log(safetyEvent);

   if(mode == SAFE_HARD_HALTED)
   {
      SyncBasketAndCycleState(now);
      UpdateHUD(mode, spreadPts, atrM5, trendDir);
      return;
   }

   // 3. Advance Stop Losses automatically on profitable legs
   g_slRatchet.Update(_Symbol, g_specs, g_state, atrM5, g_metrics);

   // 4. Order Balancing & Cycle Net Take Profit
   string balanceMsg = "";
   int trimmedSide = 0;
   int balRes = g_balancer.TryBalanceAndTakeProfit(g_executor, _Symbol, g_state, mode, g_metrics, balanceMsg, trimmedSide, now);
   if(balRes > 0)
   {
      g_logger.Log(balanceMsg);
      if(balRes == 2)
      {
         g_dual.NotifyBasketClosed(now);
         g_cycleStartTime = 0;
      }
      else if(trimmedSide != 0)
      {
         g_dual.NotifySideTrimmed(trimmedSide, now);
      }

      SyncBasketAndCycleState(now);
   }

   // 5. Execute Dual-Sided Grid / Reseed / Tier-2 Hedge Lock
   // In DrainMode, block all new entries/reseeds/grid adds (allow only Tier-2 HedgeLock if needed)
   if(!InpDrainMode || mode == SAFE_HEDGE_LOCKED)
   {
      string dualMsg = "";
      int opened = g_dual.ExecuteStep(g_executor, _Symbol, g_specs, g_state, mode, g_safety,
                                      atrM5, spreadPts, now, g_metrics, dualMsg, trendDir);
      if(opened > 0 && dualMsg != "")
      {
         g_logger.Log(dualMsg);
         SyncBasketAndCycleState(now);
      }
   }

   UpdateHUD(mode, spreadPts, atrM5, trendDir);
}
//+------------------------------------------------------------------+
