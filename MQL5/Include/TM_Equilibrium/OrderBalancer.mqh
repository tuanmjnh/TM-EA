//+------------------------------------------------------------------+
//| OrderBalancer.mqh                                                |
//| Full Basket Net Close + Pair/Multi-Winner Offset Balancing.      |
//+------------------------------------------------------------------+
#ifndef TM_EQUILIBRIUM_ORDERBALANCER_MQH
#define TM_EQUILIBRIUM_ORDERBALANCER_MQH

#include <Trade\Trade.mqh>
#include "EquilibriumTypes.mqh"
#include "..\TM_EA\TradeExecutor.mqh"

class COrderBalancer
{
private:
   CTrade m_trade;
   bool   m_usePctTarget;
   double m_basketTargetPct;
   double m_basketTargetMoney;
   double m_minBasketMoney;
   bool   m_enablePairBalancing;
   double m_pairTargetPct;
   double m_minPairMoney;
   int    m_minOrdersForPair;
   bool   m_useCloseBy;
   int    m_staleOrderHours;
   double m_staleTrimFloorMoney;

   double GetBasketTarget(const double balance) const
   {
      if(m_usePctTarget)
         return MathMax(m_minBasketMoney, balance * m_basketTargetPct / 100.0);
      return MathMax(m_minBasketMoney, m_basketTargetMoney);
   }

   double GetPairTarget(const double balance) const
   {
      if(m_usePctTarget)
         return MathMax(m_minPairMoney, balance * m_pairTargetPct / 100.0);
      return m_minPairMoney;
   }

public:
   COrderBalancer()
   {
      m_usePctTarget = true;
      m_basketTargetPct = 0.04;
      m_basketTargetMoney = 4.0;
      m_minBasketMoney = 2.5;
      m_enablePairBalancing = true;
      m_pairTargetPct = 0.02;
      m_minPairMoney = 1.0;
      m_minOrdersForPair = 3;
      m_useCloseBy = true;
      m_staleOrderHours = 48;
      m_staleTrimFloorMoney = -1.0;
   }

   void Configure(const int magicNumber,
                  const int deviationPts,
                  const ENUM_ORDER_TYPE_FILLING filling,
                  const bool usePctTarget,
                  const double basketTargetPct,
                  const double basketTargetMoney,
                  const double minBasketMoney,
                  const bool enablePairBalancing,
                  const double pairTargetPct,
                  const double minPairMoney,
                  const int minOrdersForPair,
                  const bool useCloseBy,
                  const int staleOrderHours = 48,
                  const double staleTrimFloorMoney = -1.0)
   {
      m_trade.SetExpertMagicNumber(magicNumber);
      m_trade.SetDeviationInPoints(deviationPts);
      m_trade.SetTypeFilling(filling);
      m_trade.LogLevel(LOG_LEVEL_ERRORS);

      m_usePctTarget = usePctTarget;
      m_basketTargetPct = basketTargetPct;
      m_basketTargetMoney = basketTargetMoney;
      m_minBasketMoney = minBasketMoney;
      m_enablePairBalancing = enablePairBalancing;
      m_pairTargetPct = pairTargetPct;
      m_minPairMoney = minPairMoney;
      m_minOrdersForPair = MathMax(2, minOrdersForPair);
      m_useCloseBy = useCloseBy;
      m_staleOrderHours = MathMax(0, staleOrderHours);
      m_staleTrimFloorMoney = staleTrimFloorMoney;
   }

   // Returns: 0 = no action, 1 = pair balanced / trimmed, 2 = full basket closed
   // trimmedSide: 0 = none, 1 = BUY loser trimmed via REALIZED/STALE_TRIM, -1 = SELL loser trimmed
   int TryBalanceAndTakeProfit(CTradeExecutor &executor,
                                 const string symbol,
                                 const SBasketState &state,
                                 const ESafetyMode safetyMode,
                                 SEquilibriumMetrics &metrics,
                                 string &actionDesc,
                                 int &trimmedSide,
                                 const datetime serverNow = 0)
   {
      actionDesc = "";
      trimmedSide = 0;
      if(state.totalOrders == 0)
         return 0;

      double balance = AccountInfoDouble(ACCOUNT_BALANCE);
      bool escapeMode = (safetyMode == SAFE_SOFT_DD || safetyMode == SAFE_HEDGE_LOCKED || state.totalOrders >= 5);

      // 1. Full Cycle Net Profit Close (Break-Even Escape when stressed or >=5 orders)
      double basketTarget = escapeMode ? 0.0 : GetBasketTarget(balance);

      if(state.totalOrders >= 1 && state.cycleNetProfit >= basketTarget)
      {
         double closedCyclePnL = state.cycleNetProfit;
         double openPnL = state.totalProfit;
         int closed = executor.CloseAllPositions(symbol);
         if(closed > 0)
         {
            metrics.cyclesClosed++;
            actionDesc = StringFormat("CYCLE_CLOSE%s: Closed %d orders | Open=%.2f + Realized=%.2f = Net=%.2f (Target=%.2f)",
                                      escapeMode ? "(BE_ESCAPE)" : "",
                                      closed, openPnL, state.cycleRealized, closedCyclePnL, basketTarget);
            return 2;
         }
      }

      // 2. Realized-Pool Loser Trimming (Break-Even Escape when stressed or >=5 orders)
      double pairTarget = escapeMode ? 0.0 : GetPairTarget(balance);
      int worstOnlyIdx = -1;
      double worstOnlyProfit = 0.0;
      int staleIdx = -1;
      datetime oldestOpen = 0;
      int staleSec = m_staleOrderHours * 3600;
      for(int i = 0; i < state.totalOrders; i++)
      {
         double np = state.orders[i].netProfit;
         if(np < worstOnlyProfit)
         {
            worstOnlyProfit = np;
            worstOnlyIdx = i;
         }
         if(m_staleOrderHours > 0 && serverNow > 0 && np < 0.0 &&
            (serverNow - state.orders[i].openTime) >= staleSec)
         {
            if(staleIdx == -1 || state.orders[i].openTime < oldestOpen)
            {
               oldestOpen = state.orders[i].openTime;
               staleIdx = i;
            }
         }
      }

      // 2a. Priority Stale-Order Trim (free stuck orders older than StaleOrderHours)
      if(m_enablePairBalancing && staleIdx != -1 && state.cycleRealized > 0.0)
      {
         SBasketOrder sLoser = state.orders[staleIdx];
         if(state.cycleRealized + sLoser.netProfit >= m_staleTrimFloorMoney)
         {
            if(m_trade.PositionClose(sLoser.ticket))
            {
               metrics.pairsBalanced++;
               trimmedSide = (sLoser.type == POSITION_TYPE_BUY) ? 1 : -1;
               actionDesc = StringFormat("STALE_TRIM (%dh): Closed loser #%I64u (%.2f) via cycleRealized (+%.2f)",
                                         (int)((serverNow - sLoser.openTime) / 3600),
                                         sLoser.ticket, sLoser.netProfit, state.cycleRealized);
               return 1;
            }
         }
      }

      if(m_enablePairBalancing && worstOnlyIdx != -1 && state.cycleRealized > pairTarget)
      {
         SBasketOrder wLoser = state.orders[worstOnlyIdx];
         if(state.cycleRealized + wLoser.netProfit >= pairTarget)
         {
            if(m_trade.PositionClose(wLoser.ticket))
            {
               metrics.pairsBalanced++;
               trimmedSide = (wLoser.type == POSITION_TYPE_BUY) ? 1 : -1;
               actionDesc = StringFormat("REALIZED_TRIM: Closed loser #%I64u (%.2f) via cycleRealized (+%.2f)",
                                         wLoser.ticket, wLoser.netProfit, state.cycleRealized);
               return 1;
            }
         }
      }

      // 3. Pair / Multi-Winner Offset Balancing
      if(!m_enablePairBalancing)
         return 0;

      int minReq = (safetyMode == SAFE_SOFT_DD || safetyMode == SAFE_HEDGE_LOCKED)
                   ? 2 : m_minOrdersForPair;
      if(state.totalOrders < minReq)
         return 0;

      // Find worst losing position and top 2 winning positions
      int worstIdx = -1;
      double worstProfit = 0.0;
      int best1Idx = -1;
      double best1Profit = 0.0;
      int best2Idx = -1;
      double best2Profit = 0.0;

      for(int i = 0; i < state.totalOrders; i++)
      {
         double p = state.orders[i].netProfit;
         if(p < worstProfit)
         {
            worstProfit = p;
            worstIdx = i;
         }
         if(p > 0.0)
         {
            if(best1Idx == -1 || p > best1Profit)
            {
               best2Idx = best1Idx;
               best2Profit = best1Profit;
               best1Idx = i;
               best1Profit = p;
            }
            else if(best2Idx == -1 || p > best2Profit)
            {
               best2Idx = i;
               best2Profit = p;
            }
         }
      }

      if(worstIdx == -1 || best1Idx == -1)
         return 0;

      SBasketOrder loser = state.orders[worstIdx];
      SBasketOrder win1 = state.orders[best1Idx];

      // Try 1-to-1 pair offset first
      if(win1.netProfit + loser.netProfit >= pairTarget)
      {
         bool paired = false;
         if(m_useCloseBy && win1.type != loser.type && MathAbs(win1.volume - loser.volume) < 1e-6)
         {
            if(m_trade.PositionCloseBy(win1.ticket, loser.ticket))
               paired = true;
         }

         if(!paired)
         {
            bool c1 = m_trade.PositionClose(win1.ticket);
            bool c2 = m_trade.PositionClose(loser.ticket);
            paired = (c1 || c2);
         }

         if(paired)
         {
            metrics.pairsBalanced++;
            actionDesc = StringFormat("PAIR_BALANCE (1v1): Winner #%I64u (+%.2f) + Loser #%I64u (%.2f) = +%.2f",
                                      win1.ticket, win1.netProfit, loser.ticket, loser.netProfit,
                                      win1.netProfit + loser.netProfit);
            return 1;
         }
      }

      // Try 2-to-1 offset if 1 winner is insufficient
      if(best2Idx != -1)
      {
         SBasketOrder win2 = state.orders[best2Idx];
         double sum2v1 = win1.netProfit + win2.netProfit + loser.netProfit;
         if(sum2v1 >= pairTarget)
         {
            bool c1 = m_trade.PositionClose(win1.ticket);
            bool c2 = m_trade.PositionClose(win2.ticket);
            bool c3 = m_trade.PositionClose(loser.ticket);
            if(c1 || c2 || c3)
            {
               metrics.pairsBalanced++;
               actionDesc = StringFormat("PAIR_BALANCE (2v1): #%I64u + #%I64u offset #%I64u = +%.2f",
                                         win1.ticket, win2.ticket, loser.ticket, sum2v1);
               return 1;
            }
         }
      }

      return 0;
   }

   int TryBalanceAndTakeProfit(CTradeExecutor &executor,
                                 const string symbol,
                                 const SBasketState &state,
                                 const ESafetyMode safetyMode,
                                 SEquilibriumMetrics &metrics,
                                 string &actionDesc)
   {
      int trimmedSide = 0;
      return TryBalanceAndTakeProfit(executor, symbol, state, safetyMode, metrics, actionDesc, trimmedSide);
   }
};

#endif // TM_EQUILIBRIUM_ORDERBALANCER_MQH
