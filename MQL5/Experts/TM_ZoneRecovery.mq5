//+------------------------------------------------------------------+
//|                                              TM_ZoneRecovery.mq5 |
//|     Asymmetric Zone Recovery (Opposite-Pair Hedge Basket EA)     |
//|     Target: XAUUSDm (Exness) / XAUUSD (MetaQuotes-Demo)          |
//|                                       Copyright 2026, TM-EA      |
//+------------------------------------------------------------------+
#property copyright "TM-EA"
#property link      "https://github.com/TM-EA"
#property version   "1.00"
#property description "TM_ZoneRecovery - Asymmetric Opposite-Pair Zone Recovery with Exact Lot Math & Hard DD Caps"
#property strict

#include "..\Include\TM_EA\SymbolSpecs.mqh"
#include "..\Include\TM_EA\TradeExecutor.mqh"
#include "..\Include\TM_EA\Logger.mqh"

#define TM_ZR_VERSION "1.00"
#define TM_ZR_VER_OBJ "TM_ZR_VER_LABEL"

enum ENUM_ZR_LOT_MODE
{
   ZR_LOT_MATH_RECOVERY = 0, // Exact lot math to hit target outside zone
   ZR_LOT_MULTIPLIER    = 1  // Geometric multiplier (e.g. 2.0x)
};

//+------------------------------------------------------------------+
//| Input Parameters                                                 |
//+------------------------------------------------------------------+
input group "=== IDENTITY & EXECUTION ==="
input bool             InpEnabled                  = true;      // Enable EA
input bool             InpDrainMode                = false;     // Drain Mode: do not start new L1 cycles
input int              InpMagicNumber              = 888002;    // Magic Number
input string           InpTradeComment             = "TM_ZR";   // Comment Prefix
input bool             InpAutoDetectDigits         = true;      // Auto-scale canonical 3-digit points
input int              InpDeviationPoints          = 25;        // Max slippage (canonical 3-digit pts)

input group "=== ZONE & LOT SIZING ==="
input double           InpInitialLot               = 0.01;      // Level 1 initial lot
input ENUM_ZR_LOT_MODE InpLotMode                  = ZR_LOT_MATH_RECOVERY; // Hedge lot calculation mode
input double           InpLotMultiplier            = 2.00;      // Multiplier (used when ZR_LOT_MULTIPLIER)
input int              InpMaxLevels                = 5;         // Max hedge levels per cycle (1 = no hedge)
input double           InpMaxLotPerOrder           = 0.32;      // Hard cap per single leg
input int              InpZonePoints               = 5000;      // Base zone width (5000 = $5.00 on 3-digit XAUUSDm)
input ENUM_TIMEFRAMES  InpATR_TF                   = PERIOD_M5; // ATR timeframe for dynamic zone floor
input int              InpATR_Period               = 14;        // ATR period
input double           InpZoneAtrMult              = 1.50;      // Dynamic zone floor = k * ATR
input int              InpMaxZonePoints            = 15000;     // Max zone width cap (15000 = $15.00)
input double           InpTargetZoneRatio          = 1.00;      // Math-recovery escape distance = r * ZoneWidth

input group "=== LEVEL 1 TREND SEED ==="
input ENUM_TIMEFRAMES  InpTrendTF                  = PERIOD_M15;// EMA timeframe for initial direction
input int              InpTrendFastEMA             = 21;        // Fast EMA
input int              InpTrendSlowEMA             = 50;        // Slow EMA

input group "=== BASKET TAKE PROFIT & SAFETY ==="
input bool             InpUsePctTarget             = false;     // Use % of Balance for L1/L2 target
input double           InpCycleTargetPct           = 0.06;      // L1/L2 target % of Balance
input double           InpCycleTargetMoney         = 3.0;       // L1/L2 target in account currency
input double           InpRecoveryTargetMoney      = 1.0;       // L3+ escape target in account currency (quick exit)
input int              InpCycleCooldownSec         = 30;        // Seconds before opening next L1 cycle
input int              InpMaxSpreadPoints          = 500;       // Max spread for L1 entry (canonical 3-digit pts)
input int              InpBrokerGMTOffset          = 0;         // Broker server GMT offset
input bool             InpBlockRollover            = true;      // Block new L1 entries during rollover
input int              InpRolloverStartGMT         = 21;        // Rollover start GMT hour
input int              InpRolloverEndGMT           = 23;        // Rollover end GMT hour
input double           InpMaxBasketDD_Pct          = 15.0;      // Close all & cooldown if floating DD >= %
input int              InpCooldownHours            = 24;        // Cooldown hours after basket DD stop
input double           InpMaxTotalLossFromInit_Pct = 40.0;      // Permanent halt if Equity drops >= % from InitBalance (0=off)

input group "=== DISPLAY ==="
input bool             InpShowHUD                  = true;      // Show HUD on chart

//+------------------------------------------------------------------+
//| State & Metrics                                                  |
//+------------------------------------------------------------------+
CSymbolSpecs    g_specs;
CTradeExecutor  g_executor;
CLogger         g_logger;

int      g_atrHandle     = INVALID_HANDLE;
int      g_fastEmaHandle = INVALID_HANDLE;
int      g_slowEmaHandle = INVALID_HANDLE;

double   g_pointScale      = 1.0;
int      g_effMaxSpreadPts = 500;
int      g_effZonePts      = 5000;
int      g_effMaxZonePts   = 15000;

double   g_initBalance     = 0.0;
double   g_peakEquity      = 0.0;
double   g_maxDDPct        = 0.0;
datetime g_lastCloseTime   = 0;
datetime g_haltUntil       = 0;
bool     g_permHalted      = false;
datetime g_lastHudUpdate   = 0;

// Active Zone Recovery Cycle
bool     g_cycleActive     = false;
int      g_level           = 0;
int      g_lastSide        = 0;      // +1 BUY, -1 SELL
double   g_lastLot         = 0.0;
double   g_zoneTop         = 0.0;
double   g_zoneBottom      = 0.0;
double   g_zoneWidth       = 0.0;

// Summary counters
int      g_cyclesClosed    = 0;
int      g_maxLevelReached = 0;
int      g_basketStops     = 0;
double   g_totalLots       = 0.0;

// Snapshot struct
struct SZRSnapshot
{
   int    totalOrders;
   int    buyCount;
   int    sellCount;
   double buyLot;
   double sellLot;
   double netProfit;
   double openEndPnL;
   int    lastSide;
   double lastLot;
   double highestBuy;
   double lowestSell;
};

//+------------------------------------------------------------------+
//| Helpers                                                          |
//+------------------------------------------------------------------+
double DetectPointScale(const int digits)
{
   if(digits == 2 || digits == 4)
      return 0.1;
   return 1.0;
}

int ScalePts(const int canonicalPts, const double scale, const int minPts = 1)
{
   return MathMax(minPts, (int)MathRound((double)canonicalPts * scale));
}

double NormalizeLot(const double rawLot)
{
   double cap = MathMin(g_specs.VolumeMax, InpMaxLotPerOrder);
   double v = MathMin(rawLot, cap);
   double floored = MathFloor(v / g_specs.VolumeStep + 1e-9) * g_specs.VolumeStep;
   if(floored < g_specs.VolumeMin)
      floored = g_specs.VolumeMin;
   return NormalizeDouble(floored, 2);
}

double CeilLot(const double rawLot)
{
   double cap = MathMin(g_specs.VolumeMax, InpMaxLotPerOrder);
   double v = MathMin(rawLot, cap);
   double ceiled = MathCeil(v / g_specs.VolumeStep - 1e-9) * g_specs.VolumeStep;
   if(ceiled < g_specs.VolumeMin)
      ceiled = g_specs.VolumeMin;
   return NormalizeDouble(ceiled, 2);
}

double GetCurrentATR()
{
   if(g_atrHandle == INVALID_HANDLE)
      return (double)g_effZonePts * g_specs.Point;

   double buf[];
   ArraySetAsSeries(buf, true);
   if(CopyBuffer(g_atrHandle, 0, 1, 1, buf) == 1 && buf[0] > 0.0)
      return buf[0];
   return (double)g_effZonePts * g_specs.Point;
}

double ComputeZoneWidth(const double atrVal)
{
   double w = MathMax((double)g_effZonePts * g_specs.Point, atrVal * InpZoneAtrMult);
   double maxW = (double)g_effMaxZonePts * g_specs.Point;
   if(maxW > 0.0 && w > maxW)
      w = maxW;
   return NormalizeDouble(w, g_specs.Digits);
}

int GetSeedDirection()
{
   if(g_fastEmaHandle != INVALID_HANDLE && g_slowEmaHandle != INVALID_HANDLE)
   {
      double f[], s[];
      ArraySetAsSeries(f, true);
      ArraySetAsSeries(s, true);
      if(CopyBuffer(g_fastEmaHandle, 0, 1, 1, f) == 1 &&
         CopyBuffer(g_slowEmaHandle, 0, 1, 1, s) == 1)
      {
         if(f[0] >= s[0]) return 1;
         return -1;
      }
   }
   double c1 = iClose(_Symbol, PERIOD_M5, 1);
   double o1 = iOpen(_Symbol, PERIOD_M5, 1);
   return (c1 >= o1) ? 1 : -1;
}

bool IsRolloverBlackout(const datetime serverNow)
{
   if(!InpBlockRollover)
      return false;
   MqlDateTime dt;
   TimeToStruct(serverNow, dt);
   int gmtHour = (dt.hour - InpBrokerGMTOffset) % 24;
   if(gmtHour < 0) gmtHour += 24;
   if(InpRolloverStartGMT <= InpRolloverEndGMT)
      return (gmtHour >= InpRolloverStartGMT && gmtHour < InpRolloverEndGMT);
   return (gmtHour >= InpRolloverStartGMT || gmtHour < InpRolloverEndGMT);
}

double ValuePerPricePerLot()
{
   if(g_specs.TickSize > 0.0 && g_specs.TickValue > 0.0)
      return g_specs.TickValue / g_specs.TickSize;
   double cs = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_CONTRACT_SIZE);
   return (cs > 0.0) ? cs : 100.0;
}

double EstimateBasketPnLAtPrice(const double targetPrice)
{
   double vpp = ValuePerPricePerLot();
   double total = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((int)PositionGetInteger(POSITION_MAGIC) != InpMagicNumber) continue;

      ENUM_POSITION_TYPE pt = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      double vol = PositionGetDouble(POSITION_VOLUME);
      double op  = PositionGetDouble(POSITION_PRICE_OPEN);
      double sw  = PositionGetDouble(POSITION_SWAP);
      double diff = (pt == POSITION_TYPE_BUY) ? (targetPrice - op) : (op - targetPrice);
      total += diff * vol * vpp + sw;
   }
   return total;
}

void ReadSnapshot(SZRSnapshot &snap)
{
   snap.totalOrders = 0;
   snap.buyCount    = 0;
   snap.sellCount   = 0;
   snap.buyLot      = 0.0;
   snap.sellLot     = 0.0;
   snap.netProfit   = 0.0;
   snap.openEndPnL  = 0.0;
   snap.lastSide    = 0;
   snap.lastLot     = 0.0;
   snap.highestBuy  = 0.0;
   snap.lowestSell  = 0.0;

   datetime latestT = 0;
   ulong    latestTicket = 0;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((int)PositionGetInteger(POSITION_MAGIC) != InpMagicNumber) continue;

      ENUM_POSITION_TYPE pt = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      double vol = PositionGetDouble(POSITION_VOLUME);
      double op  = PositionGetDouble(POSITION_PRICE_OPEN);
      double np  = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      datetime ot = (datetime)PositionGetInteger(POSITION_TIME);

      snap.totalOrders++;
      snap.netProfit += np;
      if(pt == POSITION_TYPE_BUY)
      {
         snap.buyCount++;
         snap.buyLot += vol;
         if(snap.highestBuy == 0.0 || op > snap.highestBuy)
            snap.highestBuy = op;
      }
      else
      {
         snap.sellCount++;
         snap.sellLot += vol;
         if(snap.lowestSell == 0.0 || op < snap.lowestSell)
            snap.lowestSell = op;
      }

      if(ot > latestT || (ot == latestT && ticket > latestTicket))
      {
         latestT = ot;
         latestTicket = ticket;
         snap.lastSide = (pt == POSITION_TYPE_BUY) ? 1 : -1;
         snap.lastLot  = vol;
      }
   }
   snap.openEndPnL = snap.netProfit;
}

void ResetCycleState()
{
   g_cycleActive = false;
   g_level       = 0;
   g_lastSide    = 0;
   g_lastLot     = 0.0;
   g_zoneTop     = 0.0;
   g_zoneBottom  = 0.0;
   g_zoneWidth   = 0.0;
}

void SyncCycleFromOpen(const SZRSnapshot &snap)
{
   if(snap.totalOrders == 0)
   {
      ResetCycleState();
      return;
   }

   g_cycleActive = true;
   g_level       = snap.totalOrders;
   g_lastSide    = snap.lastSide;
   g_lastLot     = snap.lastLot;
   if(g_level > g_maxLevelReached)
      g_maxLevelReached = g_level;

   if(g_zoneWidth <= 0.0)
      g_zoneWidth = ComputeZoneWidth(GetCurrentATR());

   if(g_zoneTop <= 0.0 || g_zoneBottom <= 0.0)
   {
      if(snap.buyCount > 0 && snap.sellCount > 0 && snap.highestBuy > snap.lowestSell)
      {
         g_zoneTop    = snap.highestBuy;
         g_zoneBottom = snap.lowestSell;
         g_zoneWidth  = g_zoneTop - g_zoneBottom;
      }
      else if(snap.buyCount > 0)
      {
         g_zoneTop    = snap.highestBuy;
         g_zoneBottom = NormalizeDouble(g_zoneTop - g_zoneWidth, g_specs.Digits);
      }
      else if(snap.sellCount > 0)
      {
         g_zoneBottom = snap.lowestSell;
         g_zoneTop    = NormalizeDouble(g_zoneBottom + g_zoneWidth, g_specs.Digits);
      }
   }
}

double GetTargetMoney(const int level)
{
   if(level >= 3)
      return MathMax(0.5, InpRecoveryTargetMoney);

   if(InpUsePctTarget)
   {
      double bal = AccountInfoDouble(ACCOUNT_BALANCE);
      return MathMax(1.0, bal * InpCycleTargetPct / 100.0);
   }
   return MathMax(0.5, InpCycleTargetMoney);
}

double ComputeHedgeLot(const int nextSide, const double entryPrice, const double lastLot)
{
   if(InpLotMode == ZR_LOT_MULTIPLIER)
      return NormalizeLot(lastLot * MathMax(1.1, InpLotMultiplier));

   // Exact Math Recovery: size next leg so basket hits targetMoney after moving escapeDist outside zone
   double escapeDist = MathMax(g_zoneWidth * MathMax(0.25, InpTargetZoneRatio), g_specs.Point * 100);
   double targetPrice = (nextSide > 0) ? (entryPrice + escapeDist) : (entryPrice - escapeDist);
   double existingAtTarget = EstimateBasketPnLAtPrice(targetPrice);
   double targetMoney = GetTargetMoney(g_level + 1);
   double neededMoney = targetMoney - existingAtTarget;
   double vpp = ValuePerPricePerLot();

   double rawLot = (neededMoney > 0.0 && escapeDist > 0.0 && vpp > 0.0)
                   ? (neededMoney / (escapeDist * vpp))
                   : (lastLot + g_specs.VolumeStep);

   double minHedge = lastLot + g_specs.VolumeStep;
   if(rawLot < minHedge)
      rawLot = minHedge;

   return CeilLot(rawLot);
}

void CreateVersionLabel()
{
   if((bool)MQLInfoInteger(MQL_OPTIMIZATION))
      return;
   if(ObjectFind(0, TM_ZR_VER_OBJ) < 0)
      ObjectCreate(0, TM_ZR_VER_OBJ, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, TM_ZR_VER_OBJ, OBJPROP_CORNER, CORNER_RIGHT_UPPER);
   ObjectSetInteger(0, TM_ZR_VER_OBJ, OBJPROP_ANCHOR, ANCHOR_RIGHT_UPPER);
   ObjectSetInteger(0, TM_ZR_VER_OBJ, OBJPROP_XDISTANCE, 12);
   ObjectSetInteger(0, TM_ZR_VER_OBJ, OBJPROP_YDISTANCE, 24);
   ObjectSetInteger(0, TM_ZR_VER_OBJ, OBJPROP_COLOR, clrAqua);
   ObjectSetInteger(0, TM_ZR_VER_OBJ, OBJPROP_FONTSIZE, 9);
   ObjectSetString(0, TM_ZR_VER_OBJ, OBJPROP_FONT, "Consolas");
   ObjectSetInteger(0, TM_ZR_VER_OBJ, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, TM_ZR_VER_OBJ, OBJPROP_HIDDEN, true);
   ObjectSetString(0, TM_ZR_VER_OBJ, OBJPROP_TEXT,
                   StringFormat("TM_ZoneRecovery v%s%s", TM_ZR_VERSION, InpDrainMode ? " [DRAIN]" : ""));
   ChartRedraw(0);
}

void RemoveVersionLabel()
{
   if(ObjectFind(0, TM_ZR_VER_OBJ) >= 0)
      ObjectDelete(0, TM_ZR_VER_OBJ);
}

void UpdateHUD(const SZRSnapshot &snap, const double spreadPts)
{
   if(!InpShowHUD || (bool)MQLInfoInteger(MQL_OPTIMIZATION))
      return;
   datetime now = TimeCurrent();
   if(now - g_lastHudUpdate < 1 && !(bool)MQLInfoInteger(MQL_TESTER))
      return;
   g_lastHudUpdate = now;

   string status = g_permHalted ? "PERM_HALTED" : ((now < g_haltUntil) ? "COOLDOWN" : (InpDrainMode ? "DRAINING" : "ACTIVE"));
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
   double tgt = GetTargetMoney(g_level);

   string hud = StringFormat(
      "=== TM_ZoneRecovery v%s (%s | %dd, Scale %.1fx | Magic %d) ===\n"
      "Status: %s | Spread: %.0f / %d pts | Mode: %s\n"
      "Balance: %.2f | Equity: %.2f | MaxDD: %.2f%% | Init: %.2f\n"
      "Level: %d / %d (MaxSeen: %d) | Zone: [%.2f .. %.2f] (W=%.2f)\n"
      "BUY: %d (%.2f lot) | SELL: %d (%.2f lot) | OpenPnL: %+.2f (Tgt: +%.2f)\n"
      "CyclesClosed: %d | BasketStops: %d | TradedLots: %.2f",
      TM_ZR_VERSION, _Symbol, g_specs.Digits, g_pointScale, InpMagicNumber,
      status, spreadPts, g_effMaxSpreadPts,
      (InpLotMode == ZR_LOT_MATH_RECOVERY ? "MATH_RECOVERY" : "MULTIPLIER"),
      bal, eq, g_maxDDPct, g_initBalance,
      g_level, InpMaxLevels, g_maxLevelReached, g_zoneBottom, g_zoneTop, g_zoneWidth,
      snap.buyCount, snap.buyLot, snap.sellCount, snap.sellLot, snap.netProfit, tgt,
      g_cyclesClosed, g_basketStops, g_totalLots
   );
   Comment(hud);
}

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

      ENUM_DEAL_ENTRY et = (ENUM_DEAL_ENTRY)HistoryDealGetInteger(dt, DEAL_ENTRY);
      if(et == DEAL_ENTRY_IN)
      {
         totalTradedVol += HistoryDealGetDouble(dt, DEAL_VOLUME);
         continue;
      }
      if(et != DEAL_ENTRY_OUT && et != DEAL_ENTRY_INOUT)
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

   SZRSnapshot endSnap;
   ReadSnapshot(endSnap);

   double netProfit = finalBal - g_initBalance;
   double pf = (grossLoss > 0.0) ? (grossProfit / grossLoss) : (grossProfit > 0.0 ? 99.99 : 0.0);
   double wr = (closedDeals > 0) ? (100.0 * wins / closedDeals) : 0.0;

   string outFile = StringFormat("TM_ZoneRecovery_report_%s.csv", _Symbol);
   int h = FileOpen(outFile, FILE_WRITE | FILE_CSV | FILE_COMMON | FILE_ANSI, ',');
   if(h != INVALID_HANDLE)
   {
      FileWrite(h, "Expert", "Symbol", "InitBalance", "FinalBalance", "NetProfit", "OpenEnd",
                   "ProfitFactor", "ClosedDeals", "WinRatePct", "MaxDDPct", "MaxConsecLoss",
                   "TotalTradedLots", "CyclesClosed", "MaxLevelReached", "BasketStops");
      FileWrite(h, "TM_ZoneRecovery", _Symbol,
                   DoubleToString(g_initBalance, 2),
                   DoubleToString(finalBal, 2),
                   DoubleToString(netProfit, 2),
                   DoubleToString(endSnap.openEndPnL, 2),
                   DoubleToString(pf, 3),
                   IntegerToString(closedDeals),
                   DoubleToString(wr, 2),
                   DoubleToString(g_maxDDPct, 2),
                   IntegerToString(maxConsecLoss),
                   DoubleToString(totalTradedVol, 2),
                   IntegerToString(g_cyclesClosed),
                   IntegerToString(g_maxLevelReached),
                   IntegerToString(g_basketStops));
      FileClose(h);
   }

   g_logger.Log(StringFormat(
      "TESTER SUMMARY | Net=%.2f OpenEnd=%.2f PF=%.3f Deals=%d WR=%.1f%% MaxDD=%.2f%% Lots=%.2f Cycles=%d MaxLv=%d Stops=%d",
      netProfit, endSnap.openEndPnL, pf, closedDeals, wr, g_maxDDPct, totalTradedVol,
      g_cyclesClosed, g_maxLevelReached, g_basketStops
   ));
}

//+------------------------------------------------------------------+
//| Expert initialization / deinitialization                         |
//+------------------------------------------------------------------+
int OnInit()
{
   if(!g_specs.Refresh(_Symbol))
   {
      Print("TM_ZoneRecovery init failed: symbol specs unavailable for ", _Symbol);
      return INIT_FAILED;
   }

   ENUM_ACCOUNT_MARGIN_MODE mm = (ENUM_ACCOUNT_MARGIN_MODE)AccountInfoInteger(ACCOUNT_MARGIN_MODE);
   if(mm != ACCOUNT_MARGIN_MODE_RETAIL_HEDGING)
   {
      Print("TM_ZoneRecovery init FAILED: requires MT5 Hedging account (mode=", EnumToString(mm), ")");
      return INIT_FAILED;
   }

   g_pointScale      = InpAutoDetectDigits ? DetectPointScale(g_specs.Digits) : 1.0;
   int effDev        = ScalePts(InpDeviationPoints, g_pointScale, 5);
   g_effMaxSpreadPts = ScalePts(InpMaxSpreadPoints, g_pointScale, 10);
   g_effZonePts      = ScalePts(InpZonePoints, g_pointScale, 10);
   g_effMaxZonePts   = ScalePts(InpMaxZonePoints, g_pointScale, 50);

   g_executor.Init(InpMagicNumber, effDev, _Symbol);
   g_logger.Init(_Symbol, InpMagicNumber);

   g_atrHandle     = iATR(_Symbol, InpATR_TF, InpATR_Period);
   g_fastEmaHandle = iMA(_Symbol, InpTrendTF, MathMax(2, InpTrendFastEMA), 0, MODE_EMA, PRICE_CLOSE);
   g_slowEmaHandle = iMA(_Symbol, InpTrendTF, MathMax(3, InpTrendSlowEMA), 0, MODE_EMA, PRICE_CLOSE);
   if(g_atrHandle == INVALID_HANDLE)
   {
      Print("TM_ZoneRecovery init failed: invalid ATR handle");
      return INIT_FAILED;
   }

   g_initBalance = AccountInfoDouble(ACCOUNT_BALANCE);
   g_peakEquity  = AccountInfoDouble(ACCOUNT_EQUITY);

   SZRSnapshot snap;
   ReadSnapshot(snap);
   SyncCycleFromOpen(snap);

   CreateVersionLabel();
   g_logger.Log(StringFormat("Initialized %s (%s | Digits=%d | Scale=%.1fx | MaxSpread=%d) | Bal=%.2f | ZonePts=%d | MaxLv=%d | Mode=%d",
                _Symbol, AccountInfoString(ACCOUNT_SERVER), g_specs.Digits, g_pointScale, g_effMaxSpreadPts,
                g_initBalance, g_effZonePts, InpMaxLevels, (int)InpLotMode));
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   if(g_atrHandle != INVALID_HANDLE)     IndicatorRelease(g_atrHandle);
   if(g_fastEmaHandle != INVALID_HANDLE) IndicatorRelease(g_fastEmaHandle);
   if(g_slowEmaHandle != INVALID_HANDLE) IndicatorRelease(g_slowEmaHandle);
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
   if(!InpEnabled || !g_specs.Refresh(_Symbol) || !g_specs.TradeAllowed)
      return;

   datetime now = TimeCurrent();
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   if(bid <= 0.0 || ask <= 0.0)
      return;
   double spreadPts = (ask - bid) / g_specs.Point;

   SZRSnapshot snap;
   ReadSnapshot(snap);
   SyncCycleFromOpen(snap);

   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
   if(eq > g_peakEquity) g_peakEquity = eq;
   if(g_peakEquity > 0.0)
   {
      double dd = (g_peakEquity - eq) / g_peakEquity * 100.0;
      if(dd > g_maxDDPct) g_maxDDPct = dd;
   }

   // 1. Permanent Equity Floor Check (from InitBalance)
   if(!g_permHalted && InpMaxTotalLossFromInit_Pct > 0.0 && g_initBalance > 0.0)
   {
      double totalLossPct = (g_initBalance - eq) / g_initBalance * 100.0;
      if(totalLossPct >= InpMaxTotalLossFromInit_Pct)
      {
         int closed = (snap.totalOrders > 0) ? g_executor.CloseAllPositions(_Symbol) : 0;
         g_permHalted = true;
         g_basketStops++;
         ResetCycleState();
         g_logger.Log(StringFormat("PERM HALT (TotalLoss=%.2f%% >= %.2f%%): Closed %d positions",
                      totalLossPct, InpMaxTotalLossFromInit_Pct, closed));
         ReadSnapshot(snap);
         UpdateHUD(snap, spreadPts);
         return;
      }
   }
   if(g_permHalted)
   {
      UpdateHUD(snap, spreadPts);
      return;
   }

   // 2. Active Basket Take Profit & Basket DD Hard Stop
   if(snap.totalOrders > 0)
   {
      double targetMoney = GetTargetMoney(g_level);
      if(snap.netProfit >= targetMoney)
      {
         int closed = g_executor.CloseAllPositions(_Symbol);
         if(closed > 0)
         {
            g_cyclesClosed++;
            g_lastCloseTime = now;
            g_logger.Log(StringFormat("CYCLE_TP Lv%d: Closed %d orders | Net=+%.2f (Target=%.2f)",
                         g_level, closed, snap.netProfit, targetMoney));
            ResetCycleState();
            ReadSnapshot(snap);
            UpdateHUD(snap, spreadPts);
            return;
         }
      }

      double basketDDPct = (bal > 0.0 && snap.netProfit < 0.0) ? (-snap.netProfit / bal * 100.0) : 0.0;
      if(InpMaxBasketDD_Pct > 0.0 && basketDDPct >= InpMaxBasketDD_Pct)
      {
         int closed = g_executor.CloseAllPositions(_Symbol);
         g_basketStops++;
         g_lastCloseTime = now;
         g_haltUntil = now + (datetime)(MathMax(1, InpCooldownHours) * 3600);
         g_logger.Log(StringFormat("BASKET_DD_STOP Lv%d (DD=%.2f%% >= %.2f%%): Closed %d orders, cooldown %dh",
                      g_level, basketDDPct, InpMaxBasketDD_Pct, closed, InpCooldownHours));
         ResetCycleState();
         ReadSnapshot(snap);
         UpdateHUD(snap, spreadPts);
         return;
      }

      // 3. Opposite-Side Zone Recovery Trigger (do NOT block by rollover; never miss a hedge)
      if(g_level < InpMaxLevels && g_zoneWidth > 0.0)
      {
         if(g_lastSide > 0 && bid <= g_zoneBottom)
         {
            double hLot = ComputeHedgeLot(-1, bid, g_lastLot);
            ulong t = 0;
            if(g_executor.OpenSell(_Symbol, hLot, 0.0, 0.0,
               StringFormat("%s_L%d_S", InpTradeComment, g_level + 1), t, true))
            {
               g_level++;
               g_lastSide = -1;
               g_lastLot  = hLot;
               g_totalLots += hLot;
               if(g_level > g_maxLevelReached) g_maxLevelReached = g_level;
               g_logger.Log(StringFormat("ZONE_HEDGE_SELL L%d %.2f lot @ %.3f (#%I64u) Zone=[%.2f..%.2f]",
                            g_level, hLot, bid, t, g_zoneBottom, g_zoneTop));
               ReadSnapshot(snap);
            }
         }
         else if(g_lastSide < 0 && ask >= g_zoneTop)
         {
            double hLot = ComputeHedgeLot(1, ask, g_lastLot);
            ulong t = 0;
            if(g_executor.OpenBuy(_Symbol, hLot, 0.0, 0.0,
               StringFormat("%s_L%d_B", InpTradeComment, g_level + 1), t, true))
            {
               g_level++;
               g_lastSide = 1;
               g_lastLot  = hLot;
               g_totalLots += hLot;
               if(g_level > g_maxLevelReached) g_maxLevelReached = g_level;
               g_logger.Log(StringFormat("ZONE_HEDGE_BUY L%d %.2f lot @ %.3f (#%I64u) Zone=[%.2f..%.2f]",
                            g_level, hLot, ask, t, g_zoneBottom, g_zoneTop));
               ReadSnapshot(snap);
            }
         }
      }

      UpdateHUD(snap, spreadPts);
      return;
   }

   // 4. Flat: Open New Level 1 Cycle (respect cooldown, DrainMode, spread, rollover)
   if(InpDrainMode || now < g_haltUntil || (now - g_lastCloseTime) < InpCycleCooldownSec)
   {
      UpdateHUD(snap, spreadPts);
      return;
   }
   if(spreadPts > (double)g_effMaxSpreadPts || IsRolloverBlackout(now))
   {
      UpdateHUD(snap, spreadPts);
      return;
   }

   double atrVal = GetCurrentATR();
   double zw = ComputeZoneWidth(atrVal);
   double l1Lot = NormalizeLot(InpInitialLot);
   int dir = GetSeedDirection();
   ulong t = 0;

   if(dir > 0)
   {
      if(g_executor.OpenBuy(_Symbol, l1Lot, 0.0, 0.0, InpTradeComment + "_L1_B", t, true))
      {
         g_cycleActive = true;
         g_level       = 1;
         g_lastSide    = 1;
         g_lastLot     = l1Lot;
         g_zoneWidth   = zw;
         g_zoneTop     = ask;
         g_zoneBottom  = NormalizeDouble(ask - zw, g_specs.Digits);
         g_totalLots  += l1Lot;
         if(g_level > g_maxLevelReached) g_maxLevelReached = g_level;
         g_logger.Log(StringFormat("SEED_BUY L1 %.2f lot @ %.3f (#%I64u) Zone=[%.2f..%.2f]",
                      l1Lot, ask, t, g_zoneBottom, g_zoneTop));
      }
   }
   else
   {
      if(g_executor.OpenSell(_Symbol, l1Lot, 0.0, 0.0, InpTradeComment + "_L1_S", t, true))
      {
         g_cycleActive = true;
         g_level       = 1;
         g_lastSide    = -1;
         g_lastLot     = l1Lot;
         g_zoneWidth   = zw;
         g_zoneBottom  = bid;
         g_zoneTop     = NormalizeDouble(bid + zw, g_specs.Digits);
         g_totalLots  += l1Lot;
         if(g_level > g_maxLevelReached) g_maxLevelReached = g_level;
         g_logger.Log(StringFormat("SEED_SELL L1 %.2f lot @ %.3f (#%I64u) Zone=[%.2f..%.2f]",
                      l1Lot, bid, t, g_zoneBottom, g_zoneTop));
      }
   }

   ReadSnapshot(snap);
   UpdateHUD(snap, spreadPts);
}
//+------------------------------------------------------------------+
