//+------------------------------------------------------------------+
//| AutoSLRatchet.mqh                                                |
//| 3-Stage Auto Stop-Loss Advancement (BE + Spread + Accelerated).  |
//+------------------------------------------------------------------+
#ifndef TM_EQUILIBRIUM_AUTOSLRATCHET_MQH
#define TM_EQUILIBRIUM_AUTOSLRATCHET_MQH

#include <Trade\Trade.mqh>
#include "EquilibriumTypes.mqh"
#include "..\TM_EA\SymbolSpecs.mqh"

class CAutoSLRatchet
{
private:
   CTrade m_trade;
   bool   m_enabled;
   int    m_beTriggerPts;
   int    m_beBufferPts;
   double m_beAtrMult;
   int    m_trail1TriggerPts;
   int    m_trail1DistPts;
   double m_trail1AtrMult;
   int    m_trail2TriggerPts;
   int    m_trail2DistPts;
   double m_trail2AtrMult;
   int    m_stepPts;

public:
   CAutoSLRatchet()
   {
      m_enabled = true;
      m_beTriggerPts = 1200;
      m_beBufferPts = 150;
      m_beAtrMult = 0.8;
      m_trail1TriggerPts = 2500;
      m_trail1DistPts = 1200;
      m_trail1AtrMult = 0.8;
      m_trail2TriggerPts = 5000;
      m_trail2DistPts = 600;
      m_trail2AtrMult = 0.4;
      m_stepPts = 150;
   }

   void Configure(const int magicNumber,
                  const bool enabled,
                  const int beTriggerPts,
                  const int beBufferPts,
                  const double beAtrMult,
                  const int trail1TriggerPts,
                  const int trail1DistPts,
                  const double trail1AtrMult,
                  const int trail2TriggerPts,
                  const int trail2DistPts,
                  const double trail2AtrMult,
                  const int stepPts)
   {
      m_trade.SetExpertMagicNumber(magicNumber);
      m_trade.LogLevel(LOG_LEVEL_ERRORS);

      m_enabled = enabled;
      m_beTriggerPts = beTriggerPts;
      m_beBufferPts = beBufferPts;
      m_beAtrMult = beAtrMult;
      m_trail1TriggerPts = trail1TriggerPts;
      m_trail1DistPts = trail1DistPts;
      m_trail1AtrMult = trail1AtrMult;
      m_trail2TriggerPts = trail2TriggerPts;
      m_trail2DistPts = trail2DistPts;
      m_trail2AtrMult = trail2AtrMult;
      m_stepPts = stepPts;
   }

   int Update(const string symbol,
              const CSymbolSpecs &specs,
              const SBasketState &state,
              const double atrM5,
              SEquilibriumMetrics &metrics)
   {
      if(!m_enabled || !specs.IsReady() || state.totalOrders == 0)
         return 0;

      double bid = SymbolInfoDouble(symbol, SYMBOL_BID);
      double ask = SymbolInfoDouble(symbol, SYMBOL_ASK);
      if(bid <= 0.0 || ask <= 0.0)
         return 0;

      double spread = ask - bid;
      double pt = specs.Point;
      double tick = specs.TickSize;
      double minStopDist = (double)specs.StopLevelPoints * pt;
      double freezeDist = (double)specs.FreezeLevelPoints * pt;
      double stepDist = (double)m_stepPts * pt;

      double beTrigDist = MathMax((double)m_beTriggerPts * pt, atrM5 * m_beAtrMult);
      double beBufDist = (double)m_beBufferPts * pt;
      double tr1TrigDist = MathMax((double)m_trail1TriggerPts * pt, atrM5 * 1.5);
      double tr1Dist = MathMax((double)m_trail1DistPts * pt, atrM5 * m_trail1AtrMult);
      double tr2TrigDist = MathMax((double)m_trail2TriggerPts * pt, atrM5 * 3.0);
      double tr2Dist = MathMax((double)m_trail2DistPts * pt, atrM5 * m_trail2AtrMult);

      int modified = 0;

      for(int i = 0; i < state.totalOrders; i++)
      {
         SBasketOrder ord = state.orders[i];
         bool oppInGrid = (ord.type == POSITION_TYPE_BUY) ? (state.sellCount >= 2) : (state.buyCount >= 2);
         double effTr1Dist = oppInGrid ? (tr1Dist * 1.8) : tr1Dist;
         double effTr2Dist = oppInGrid ? (tr2Dist * 1.8) : tr2Dist;
         double newSL = 0.0;

         if(ord.type == POSITION_TYPE_BUY)
         {
            double profitDist = bid - ord.openPrice;
            if(profitDist < beTrigDist)
               continue;

            // Stage 1: Breakeven + Spread + Buffer
            double beSL = ord.openPrice + spread + beBufDist;
            if(beSL >= bid - minStopDist)
               beSL = ord.openPrice + beBufDist;
            newSL = beSL;

            // Stage 2: Lock Trail
            if(profitDist >= tr1TrigDist)
            {
               double t1SL = bid - effTr1Dist;
               if(t1SL > newSL) newSL = t1SL;
            }

            // Stage 3: Tight Accelerated Trail
            if(profitDist >= tr2TrigDist)
            {
               double t2SL = bid - effTr2Dist;
               if(t2SL > newSL) newSL = t2SL;
            }

            newSL = MathFloor(newSL / tick) * tick;
            newSL = NormalizeDouble(newSL, specs.Digits);

            if(bid - newSL < minStopDist)
               newSL = NormalizeDouble(MathFloor((bid - minStopDist) / tick) * tick, specs.Digits);
            if(newSL <= ord.openPrice && profitDist >= beTrigDist)
               continue;
            if(ord.currentSL > 0.0 && newSL <= ord.currentSL)
               continue;
            if(ord.currentSL > 0.0 && (newSL - ord.currentSL) < stepDist)
               continue;
            if((bid - newSL) < freezeDist)
               continue;

            if(m_trade.PositionModify(ord.ticket, newSL, ord.currentTP))
            {
               modified++;
               metrics.slMovesCount++;
            }
         }
         else if(ord.type == POSITION_TYPE_SELL)
         {
            double profitDist = ord.openPrice - ask;
            if(profitDist < beTrigDist)
               continue;

            // Stage 1: Breakeven - Spread - Buffer
            double beSL = ord.openPrice - spread - beBufDist;
            if(beSL <= ask + minStopDist)
               beSL = ord.openPrice - beBufDist;
            newSL = beSL;

            // Stage 2: Lock Trail
            if(profitDist >= tr1TrigDist)
            {
               double t1SL = ask + effTr1Dist;
               if(t1SL < newSL) newSL = t1SL;
            }

            // Stage 3: Tight Accelerated Trail
            if(profitDist >= tr2TrigDist)
            {
               double t2SL = ask + effTr2Dist;
               if(t2SL < newSL) newSL = t2SL;
            }

            newSL = MathCeil(newSL / tick) * tick;
            newSL = NormalizeDouble(newSL, specs.Digits);

            if(newSL - ask < minStopDist)
               newSL = NormalizeDouble(MathCeil((ask + minStopDist) / tick) * tick, specs.Digits);
            if(newSL >= ord.openPrice && profitDist >= beTrigDist)
               continue;
            if(ord.currentSL > 0.0 && newSL >= ord.currentSL)
               continue;
            if(ord.currentSL > 0.0 && (ord.currentSL - newSL) < stepDist)
               continue;
            if((newSL - ask) < freezeDist)
               continue;

            if(m_trade.PositionModify(ord.ticket, newSL, ord.currentTP))
            {
               modified++;
               metrics.slMovesCount++;
            }
         }
      }

      return modified;
   }
};

#endif // TM_EQUILIBRIUM_AUTOSLRATCHET_MQH
