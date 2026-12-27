//+------------------------------------------------------------------+
//| SafetyGuard.mqh                                                  |
//| 3-Tier Equity Drawdown Protection, Spread & Rollover Guards.     |
//+------------------------------------------------------------------+
#ifndef TM_EQUILIBRIUM_SAFETYGUARD_MQH
#define TM_EQUILIBRIUM_SAFETYGUARD_MQH

#include "EquilibriumTypes.mqh"
#include "..\TM_EA\TradeExecutor.mqh"

class CSafetyGuard
{
private:
   int         m_maxSpreadPoints;
   int         m_gmtOffsetHours;
   bool        m_blockRollover;
   int         m_rolloverStartGMT;
   int         m_rolloverEndGMT;
   double      m_minMarginLevelPct;
   double      m_softDDPct;
   double      m_hedgeLockDDPct;
   double      m_hardStopDDPct;
   int         m_hardStopCooldownSec;

   ESafetyMode m_mode;
   datetime    m_haltUntil;
   bool        m_hedgeLocked;

public:
   CSafetyGuard()
   {
      m_maxSpreadPoints = 350;
      m_gmtOffsetHours = 0;
      m_blockRollover = true;
      m_rolloverStartGMT = 21;
      m_rolloverEndGMT = 23;
      m_minMarginLevelPct = 500.0;
      m_softDDPct = 8.0;
      m_hedgeLockDDPct = 14.0;
      m_hardStopDDPct = 20.0;
      m_hardStopCooldownSec = 86400;

      m_mode = SAFE_NORMAL;
      m_haltUntil = 0;
      m_hedgeLocked = false;
   }

   void Configure(const int maxSpreadPoints,
                  const int gmtOffsetHours,
                  const bool blockRollover,
                  const int rolloverStartGMT,
                  const int rolloverEndGMT,
                  const double minMarginLevelPct,
                  const double softDDPct,
                  const double hedgeLockDDPct,
                  const double hardStopDDPct,
                  const int hardStopCooldownHours)
   {
      m_maxSpreadPoints = maxSpreadPoints;
      m_gmtOffsetHours = gmtOffsetHours;
      m_blockRollover = blockRollover;
      m_rolloverStartGMT = rolloverStartGMT;
      m_rolloverEndGMT = rolloverEndGMT;
      m_minMarginLevelPct = minMarginLevelPct;
      m_softDDPct = softDDPct;
      m_hedgeLockDDPct = MathMax(softDDPct + 1.0, hedgeLockDDPct);
      m_hardStopDDPct = MathMax(m_hedgeLockDDPct + 1.0, hardStopDDPct);
      m_hardStopCooldownSec = MathMax(60, hardStopCooldownHours * 3600);
   }

   bool IsRolloverBlackout(const datetime serverNow) const
   {
      if(!m_blockRollover)
         return false;

      MqlDateTime dt;
      TimeToStruct(serverNow, dt);
      int gmtHour = (dt.hour - m_gmtOffsetHours) % 24;
      if(gmtHour < 0) gmtHour += 24;

      if(m_rolloverStartGMT <= m_rolloverEndGMT)
         return (gmtHour >= m_rolloverStartGMT && gmtHour < m_rolloverEndGMT);
      return (gmtHour >= m_rolloverStartGMT || gmtHour < m_rolloverEndGMT);
   }

   bool CanOpenNewEntry(const double spreadPoints, const datetime serverNow, string &reason) const
   {
      reason = "ok";

      if(m_mode == SAFE_HARD_HALTED)
      {
         reason = "hard_stop_cooldown";
         return false;
      }
      if(m_mode == SAFE_HEDGE_LOCKED)
      {
         reason = "hedge_locked";
         return false;
      }
      if(spreadPoints > (double)m_maxSpreadPoints)
      {
         reason = "spread_exceeded";
         return false;
      }
      if(IsRolloverBlackout(serverNow))
      {
         reason = "rollover_blackout";
         return false;
      }

      double marginLevel = AccountInfoDouble(ACCOUNT_MARGIN_LEVEL);
      if(marginLevel > 0.0 && marginLevel < m_minMarginLevelPct)
      {
         reason = "low_margin_level";
         return false;
      }

      return true;
   }

   bool CanOpenReseed(const double spreadPoints, const datetime serverNow) const
   {
      if(m_mode == SAFE_HARD_HALTED || m_mode == SAFE_HEDGE_LOCKED)
         return false;
      if(spreadPoints > (double)m_maxSpreadPoints)
         return false;
      if(IsRolloverBlackout(serverNow))
         return false;

      double marginLevel = AccountInfoDouble(ACCOUNT_MARGIN_LEVEL);
      if(marginLevel > 0.0 && marginLevel < m_minMarginLevelPct)
         return false;

      return true;
   }

   ESafetyMode EvaluateAndProtect(CTradeExecutor &executor,
                                    const string symbol,
                                    const SBasketState &state,
                                    const datetime serverNow,
                                    SEquilibriumMetrics &metrics,
                                    string &eventMsg)
   {
      eventMsg = "";

      // Update peak equity and max observed DD%
      double equity = AccountInfoDouble(ACCOUNT_EQUITY);
      double balance = AccountInfoDouble(ACCOUNT_BALANCE);
      if(equity > metrics.peakEquity)
         metrics.peakEquity = equity;

      if(metrics.peakEquity > 0.0)
      {
         double eqDD = ((metrics.peakEquity - equity) / metrics.peakEquity) * 100.0;
         if(eqDD > metrics.maxDrawdownPct)
            metrics.maxDrawdownPct = eqDD;
      }

      // Check cooldown expiration after Tier 3 Hard Stop
      if(m_mode == SAFE_HARD_HALTED)
      {
         if(serverNow < m_haltUntil)
            return SAFE_HARD_HALTED;

         m_mode = SAFE_NORMAL;
         m_hedgeLocked = false;
         eventMsg = "Hard-stop cooldown ended; trading resumed";
      }

      // Reset hedge-lock state once basket is flat
      if(state.totalOrders == 0)
      {
         m_hedgeLocked = false;
         m_mode = SAFE_NORMAL;
         return SAFE_NORMAL;
      }

      // Compute basket floating drawdown % vs current balance
      double basketDDPct = 0.0;
      if(balance > 0.0 && state.totalProfit < 0.0)
         basketDDPct = (-state.totalProfit / balance) * 100.0;

      // Tier 3: Hard Equity Stop -> Close All & Cooldown
      if(basketDDPct >= m_hardStopDDPct)
      {
         int closed = executor.CloseAllPositions(symbol);
         m_mode = SAFE_HARD_HALTED;
         m_haltUntil = serverNow + (datetime)m_hardStopCooldownSec;
         m_hedgeLocked = false;
         metrics.hardStopsTriggered++;
         eventMsg = StringFormat("TIER-3 HARD STOP (DD=%.2f%% >= %.2f%%): Closed %d positions",
                                 basketDDPct, m_hardStopDDPct, closed);
         return SAFE_HARD_HALTED;
      }

      // Tier 2: Hedge Lock -> Flag mode for DualEngine to neutralize net delta
      if(basketDDPct >= m_hedgeLockDDPct || m_hedgeLocked)
      {
         if(!m_hedgeLocked)
         {
            m_hedgeLocked = true;
            metrics.hedgeLocksTriggered++;
            eventMsg = StringFormat("TIER-2 HEDGE LOCK ENGAGED (DD=%.2f%% >= %.2f%%)",
                                    basketDDPct, m_hedgeLockDDPct);
         }
         m_mode = SAFE_HEDGE_LOCKED;
         return SAFE_HEDGE_LOCKED;
      }

      // Tier 1: Soft DD -> Stop adding to losing side, allow balancing/trailing
      if(basketDDPct >= m_softDDPct)
      {
         m_mode = SAFE_SOFT_DD;
         return SAFE_SOFT_DD;
      }

      m_mode = SAFE_NORMAL;
      return SAFE_NORMAL;
   }

   ESafetyMode Mode() const { return m_mode; }
   bool IsHedgeLocked() const { return m_hedgeLocked; }
};

#endif // TM_EQUILIBRIUM_SAFETYGUARD_MQH
