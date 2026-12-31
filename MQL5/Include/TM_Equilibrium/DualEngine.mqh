//+------------------------------------------------------------------+
//| DualEngine.mqh                                                   |
//| Two-Way Seed, Empty-Side Reseed, Dynamic ATR Grid & Hedge Lock.  |
//+------------------------------------------------------------------+
#ifndef TM_EQUILIBRIUM_DUALENGINE_MQH
#define TM_EQUILIBRIUM_DUALENGINE_MQH

#include "EquilibriumTypes.mqh"
#include "SafetyGuard.mqh"
#include "..\TM_EA\SymbolSpecs.mqh"
#include "..\TM_EA\TradeExecutor.mqh"

class CDualEngine
{
private:
   double m_initialLot;
   bool   m_autoScaleLot;
   double m_capitalPerMinLot;
   double m_lotMult;
   double m_maxLotPerOrder;
   int    m_maxOrdersPerSide;
   double m_maxImbalanceLot;
   int    m_minGridStepPts;
   double m_gridAtrMult;
   bool   m_useEmergencySL;
   int    m_emergencySLPts;
   double m_emergencySLAtrMult;
   bool   m_autoReseedEmptySide;
   int    m_cycleCooldownSec;
   int    m_reseedCooldownSec;
   int    m_trimSideCooldownSec;
   bool   m_enableTrendBias;
   double m_trendLotMult;
   double m_trendLotExtra;
   string m_commentPrefix;

   datetime m_lastBasketCloseTime;
   datetime m_lastBuyOpenTime;
   datetime m_lastSellOpenTime;
   datetime m_buyGridPauseUntil;
   datetime m_sellGridPauseUntil;
   bool     m_hedgeExecutedForLock;

   double NormalizeLot(const double rawLot, const CSymbolSpecs &specs) const
   {
      double capped = MathMin(rawLot, MathMin(specs.VolumeMax, m_maxLotPerOrder));
      double floored = MathFloor(capped / specs.VolumeStep) * specs.VolumeStep;
      if(floored < specs.VolumeMin)
         floored = specs.VolumeMin;
      return NormalizeDouble(floored, 2);
   }

   double ComputeBaseLot(const CSymbolSpecs &specs) const
   {
      if(!m_autoScaleLot)
         return NormalizeLot(m_initialLot, specs);

      double eq = AccountInfoDouble(ACCOUNT_EQUITY);
      if(m_capitalPerMinLot <= 0.0 || eq <= 0.0)
         return NormalizeLot(m_initialLot, specs);

      double mult = MathMax(1.0, MathFloor(eq / m_capitalPerMinLot));
      return NormalizeLot(specs.VolumeMin * mult, specs);
   }

   double ComputeEmergencySL(const int direction,
                             const double entryPrice,
                             const CSymbolSpecs &specs,
                             const double atrM5) const
   {
      if(!m_useEmergencySL)
         return 0.0;

      double slDist = MathMax((double)m_emergencySLPts * specs.Point, atrM5 * m_emergencySLAtrMult);
      double minDist = (double)specs.StopLevelPoints * specs.Point;
      if(slDist < minDist * 1.5)
         slDist = minDist * 1.5;

      double rawSL = (direction > 0) ? (entryPrice - slDist) : (entryPrice + slDist);
      return NormalizeDouble(rawSL, specs.Digits);
   }

public:
   CDualEngine()
   {
      m_initialLot = 0.01;
      m_autoScaleLot = false;
      m_capitalPerMinLot = 10000.0;
      m_lotMult = 1.20;
      m_maxLotPerOrder = 0.05;
      m_maxOrdersPerSide = 4;
      m_maxImbalanceLot = 0.05;
      m_minGridStepPts = 2500;
      m_gridAtrMult = 1.25;
      m_useEmergencySL = true;
      m_emergencySLPts = 60000;
      m_emergencySLAtrMult = 20.0;
      m_autoReseedEmptySide = true;
      m_cycleCooldownSec = 10;
      m_reseedCooldownSec = 60;
      m_trimSideCooldownSec = 900;
      m_enableTrendBias = true;
      m_trendLotMult = 1.50;
      m_trendLotExtra = 0.01;
      m_commentPrefix = "TM_EQ";

      m_lastBasketCloseTime = 0;
      m_lastBuyOpenTime = 0;
      m_lastSellOpenTime = 0;
      m_buyGridPauseUntil = 0;
      m_sellGridPauseUntil = 0;
      m_hedgeExecutedForLock = false;
   }

   void Configure(const double initialLot,
                  const bool autoScaleLot,
                  const double capitalPerMinLot,
                  const double lotMult,
                  const double maxLotPerOrder,
                  const int maxOrdersPerSide,
                  const double maxImbalanceLot,
                  const int minGridStepPts,
                  const double gridAtrMult,
                  const int emergencySLPts,
                  const double emergencySLAtrMult,
                  const bool autoReseedEmptySide,
                  const int cycleCooldownSec,
                  const int reseedCooldownSec,
                  const string commentPrefix,
                  const bool useEmergencySL = false,
                  const int trimSideCooldownSec = 900,
                  const bool enableTrendBias = true,
                  const double trendLotMult = 1.50,
                  const double trendLotExtra = 0.01)
   {
      m_initialLot = initialLot;
      m_autoScaleLot = autoScaleLot;
      m_capitalPerMinLot = capitalPerMinLot;
      m_lotMult = MathMax(1.0, lotMult);
      m_maxLotPerOrder = maxLotPerOrder;
      m_maxOrdersPerSide = MathMax(1, maxOrdersPerSide);
      m_maxImbalanceLot = MathMax(0.01, maxImbalanceLot);
      m_minGridStepPts = MathMax(100, minGridStepPts);
      m_gridAtrMult = MathMax(0.2, gridAtrMult);
      m_useEmergencySL = useEmergencySL;
      m_emergencySLPts = MathMax(1000, emergencySLPts);
      m_emergencySLAtrMult = MathMax(3.0, emergencySLAtrMult);
      m_autoReseedEmptySide = autoReseedEmptySide;
      m_cycleCooldownSec = MathMax(0, cycleCooldownSec);
      m_reseedCooldownSec = MathMax(5, reseedCooldownSec);
      m_trimSideCooldownSec = MathMax(0, trimSideCooldownSec);
      m_enableTrendBias = enableTrendBias;
      m_trendLotMult = MathMax(1.0, trendLotMult);
      m_trendLotExtra = MathMax(0.0, trendLotExtra);
      m_commentPrefix = commentPrefix;
   }

   double ComputeTrendLot(const double baseLot, const CSymbolSpecs &specs) const
   {
      if(!m_enableTrendBias)
         return NormalizeLot(baseLot, specs);
      double raw = (m_trendLotExtra > 0.0)
                   ? (baseLot + m_trendLotExtra)
                   : (baseLot * m_trendLotMult);
      return NormalizeLot(MathMax(baseLot, raw), specs);
   }

   void NotifyBasketClosed(const datetime now)
   {
      m_lastBasketCloseTime = now;
      m_buyGridPauseUntil = 0;
      m_sellGridPauseUntil = 0;
      m_hedgeExecutedForLock = false;
   }

   void NotifySideTrimmed(const int side, const datetime now)
   {
      if(m_trimSideCooldownSec <= 0)
         return;
      if(side > 0)
         m_buyGridPauseUntil = now + (datetime)m_trimSideCooldownSec;
      else if(side < 0)
         m_sellGridPauseUntil = now + (datetime)m_trimSideCooldownSec;
   }

   bool IsSideGridPaused(const int side, const datetime now) const
   {
      if(side > 0) return (now < m_buyGridPauseUntil);
      if(side < 0) return (now < m_sellGridPauseUntil);
      return false;
   }

   int ExecuteStep(CTradeExecutor &executor,
                   const string symbol,
                   const CSymbolSpecs &specs,
                   const SBasketState &state,
                   const ESafetyMode safetyMode,
                   const CSafetyGuard &guard,
                   const double atrM5,
                   const double spreadPoints,
                   const datetime now,
                   SEquilibriumMetrics &metrics,
                   string &logMsg,
                   const int trendDir = 0)
   {
      logMsg = "";
      if(!specs.IsReady() || !specs.TradeAllowed)
         return 0;

      double bid = SymbolInfoDouble(symbol, SYMBOL_BID);
      double ask = SymbolInfoDouble(symbol, SYMBOL_ASK);
      if(bid <= 0.0 || ask <= 0.0)
         return 0;

      if(state.totalOrders == 0)
         m_hedgeExecutedForLock = false;

      // Tier 2 Hedge Lock execution (one-shot delta neutralization)
      if(safetyMode == SAFE_HEDGE_LOCKED)
      {
         if(!m_hedgeExecutedForLock && MathAbs(state.netLot) >= specs.VolumeMin)
         {
            double lockLot = NormalizeDouble(MathMin(MathAbs(state.netLot), specs.VolumeMax), 2);
            ulong ticket = 0;
            if(state.netLot > 0.0) // Excess BUY -> open SELL lock
            {
               double sl = ComputeEmergencySL(-1, bid, specs, atrM5);
               if(executor.OpenSell(symbol, lockLot, sl, 0.0, m_commentPrefix + "_HLOCK", ticket, !m_useEmergencySL))
               {
                  m_hedgeExecutedForLock = true;
                  metrics.totalTradedLots += lockLot;
                  logMsg = StringFormat("HEDGE_LOCK_SELL %.2f lot (#%I64u) to neutralize NetLot=%.2f",
                                        lockLot, ticket, state.netLot);
                  return 1;
               }
            }
            else // Excess SELL -> open BUY lock
            {
               double sl = ComputeEmergencySL(1, ask, specs, atrM5);
               if(executor.OpenBuy(symbol, lockLot, sl, 0.0, m_commentPrefix + "_HLOCK", ticket, !m_useEmergencySL))
               {
                  m_hedgeExecutedForLock = true;
                  metrics.totalTradedLots += lockLot;
                  logMsg = StringFormat("HEDGE_LOCK_BUY %.2f lot (#%I64u) to neutralize NetLot=%.2f",
                                        lockLot, ticket, state.netLot);
                  return 1;
               }
            }
         }
         return 0;
      }

      if(safetyMode == SAFE_HARD_HALTED)
         return 0;

      string blockReason = "";
      if(safetyMode == SAFE_NORMAL && !guard.CanOpenNewEntry(spreadPoints, now, blockReason))
         return 0;

      double baseLot = ComputeBaseLot(specs);
      double trendLot = ComputeTrendLot(baseLot, specs);
      int opened = 0;

      // 1. Seed Dual-Sided Pair when flat (skew toward trend side when enabled)
      if(state.totalOrders == 0 && safetyMode == SAFE_NORMAL)
      {
         if((now - m_lastBasketCloseTime) < m_cycleCooldownSec)
            return 0;

         double buySeedLot  = (m_enableTrendBias && trendDir > 0) ? trendLot : baseLot;
         double sellSeedLot = (m_enableTrendBias && trendDir < 0) ? trendLot : baseLot;

         ulong tBuy = 0, tSell = 0;
         double slBuy = ComputeEmergencySL(1, ask, specs, atrM5);
         double slSell = ComputeEmergencySL(-1, bid, specs, atrM5);

         bool okB = executor.OpenBuy(symbol, buySeedLot, slBuy, 0.0, m_commentPrefix + "_SEED_B", tBuy, !m_useEmergencySL);
         if(okB)
         {
            opened++;
            m_lastBuyOpenTime = now;
            metrics.totalTradedLots += buySeedLot;
         }

         bool okS = executor.OpenSell(symbol, sellSeedLot, slSell, 0.0, m_commentPrefix + "_SEED_S", tSell, !m_useEmergencySL);
         if(okS)
         {
            opened++;
            m_lastSellOpenTime = now;
            metrics.totalTradedLots += sellSeedLot;
         }

         if(opened > 0)
            logMsg = StringFormat("DUAL_SEED: opened=%d B=%.2f(#%I64u) S=%.2f(#%I64u) trend=%d",
                                  opened, buySeedLot, tBuy, sellSeedLot, tSell, trendDir);
         return opened;
      }

      // In SAFE_SOFT_DD: block grid expansion; allow only an opposite-side reseed if 0 orders on that side
      bool allowGridExpand = (safetyMode == SAFE_NORMAL);

      // 2. Auto-Reseed Empty Side (keeps two-way volume & balancing alive after one side trails out)
      if(m_autoReseedEmptySide && state.totalOrders > 0 && guard.CanOpenReseed(spreadPoints, now))
      {
         if(state.buyCount == 0 && state.sellCount > 0 && (now - m_lastBuyOpenTime) >= m_reseedCooldownSec)
         {
            double reseedLot = (state.sellCount >= 2) ? NormalizeLot(MathMax(baseLot, state.sellLot * 0.5), specs) : baseLot;
            if(m_enableTrendBias && trendDir > 0)
               reseedLot = MathMax(reseedLot, trendLot);
            double newNet = (state.buyLot + reseedLot) - state.sellLot;
            if(MathAbs(newNet) <= m_maxImbalanceLot || MathAbs(newNet) < MathAbs(state.netLot))
            {
               ulong tBuy = 0;
               double slBuy = ComputeEmergencySL(1, ask, specs, atrM5);
               if(executor.OpenBuy(symbol, reseedLot, slBuy, 0.0, m_commentPrefix + "_RESEED_B", tBuy, !m_useEmergencySL))
               {
                  opened++;
                  m_lastBuyOpenTime = now;
                  metrics.totalTradedLots += reseedLot;
                  logMsg = StringFormat("RESEED_BUY %.2f lot (#%I64u, trend=%d)", reseedLot, tBuy, trendDir);
                  return opened;
               }
            }
         }
         if(state.sellCount == 0 && state.buyCount > 0 && (now - m_lastSellOpenTime) >= m_reseedCooldownSec)
         {
            double reseedLot = (state.buyCount >= 2) ? NormalizeLot(MathMax(baseLot, state.buyLot * 0.5), specs) : baseLot;
            if(m_enableTrendBias && trendDir < 0)
               reseedLot = MathMax(reseedLot, trendLot);
            double newNet = state.buyLot - (state.sellLot + reseedLot);
            if(MathAbs(newNet) <= m_maxImbalanceLot || MathAbs(newNet) < MathAbs(state.netLot))
            {
               ulong tSell = 0;
               double slSell = ComputeEmergencySL(-1, bid, specs, atrM5);
               if(executor.OpenSell(symbol, reseedLot, slSell, 0.0, m_commentPrefix + "_RESEED_S", tSell, !m_useEmergencySL))
               {
                  opened++;
                  m_lastSellOpenTime = now;
                  metrics.totalTradedLots += reseedLot;
                  logMsg = StringFormat("RESEED_SELL %.2f lot (#%I64u, trend=%d)", reseedLot, tSell, trendDir);
                  return opened;
               }
            }
         }
      }

      if(!allowGridExpand)
         return 0;

      // 3. ATR-Adaptive Grid Expansion on Retracing Side
      double stepDist = MathMax((double)m_minGridStepPts * specs.Point, atrM5 * m_gridAtrMult);

      // Expand BUY grid if price dropped by stepDist below lowest BUY
      if(state.buyCount > 0 && state.buyCount < m_maxOrdersPerSide &&
         (now - m_lastBuyOpenTime) >= 15 &&
         now >= m_buyGridPauseUntil &&
         ask <= (state.lowestBuy - stepDist))
      {
         double nextLot = NormalizeLot(baseLot * MathPow(m_lotMult, state.buyCount), specs);
         double newNet = (state.buyLot + nextLot) - state.sellLot;
         if(MathAbs(newNet) <= m_maxImbalanceLot || MathAbs(newNet) < MathAbs(state.netLot))
         {
            ulong tBuy = 0;
            double slBuy = ComputeEmergencySL(1, ask, specs, atrM5);
            if(executor.OpenBuy(symbol, nextLot, slBuy, 0.0, m_commentPrefix + "_GRID_B", tBuy, !m_useEmergencySL))
            {
               opened++;
               m_lastBuyOpenTime = now;
               metrics.totalTradedLots += nextLot;
               logMsg = StringFormat("GRID_BUY L%d %.2f lot @ %.3f (#%I64u)", state.buyCount + 1, nextLot, ask, tBuy);
               return opened;
            }
         }
      }

      // Expand SELL grid if price rose by stepDist above highest SELL
      if(state.sellCount > 0 && state.sellCount < m_maxOrdersPerSide &&
         (now - m_lastSellOpenTime) >= 15 &&
         now >= m_sellGridPauseUntil &&
         bid >= (state.highestSell + stepDist))
      {
         double nextLot = NormalizeLot(baseLot * MathPow(m_lotMult, state.sellCount), specs);
         double newNet = state.buyLot - (state.sellLot + nextLot);
         if(MathAbs(newNet) <= m_maxImbalanceLot || MathAbs(newNet) < MathAbs(state.netLot))
         {
            ulong tSell = 0;
            double slSell = ComputeEmergencySL(-1, bid, specs, atrM5);
            if(executor.OpenSell(symbol, nextLot, slSell, 0.0, m_commentPrefix + "_GRID_S", tSell, !m_useEmergencySL))
            {
               opened++;
               m_lastSellOpenTime = now;
               metrics.totalTradedLots += nextLot;
               logMsg = StringFormat("GRID_SELL L%d %.2f lot @ %.3f (#%I64u)", state.sellCount + 1, nextLot, bid, tSell);
               return opened;
            }
         }
      }

      return opened;
   }
};

#endif // TM_EQUILIBRIUM_DUALENGINE_MQH
