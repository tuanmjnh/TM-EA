//+------------------------------------------------------------------+
//| TrailingEngine.mqh                                               |
//| ATR trailing stop management with break-even. No forced TP here.  |
//+------------------------------------------------------------------+
#ifndef TM_EA_TRAILINGENGINE_MQH
#define TM_EA_TRAILINGENGINE_MQH

#include "TradeExecutor.mqh"

class CTrailingEngine
{
private:
   string m_symbol;
   int    m_magicNumber;
   double m_point;
   double m_pipSize;
   int    m_digits;

public:
   CTrailingEngine()
   {
      m_symbol = "";
      m_magicNumber = 0;
      m_point = 0.0;
      m_pipSize = 0.0;
      m_digits = 5;
   }

   bool Init(const string symbol, const int magicNumber, const double point)
   {
      m_symbol = symbol;
      m_magicNumber = magicNumber;
      m_point = point;
      m_digits = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
      if(m_digits <= 0) m_digits = 5;
      m_pipSize = (m_digits == 3 || m_digits == 5) ? (point * 10.0) : point;
      return (point > 0.0);
   }

   int Update(CTradeExecutor &executor,
              const double atrValue,
              const double atrMultiplier,
              const double activateAfterProfitPips,
              const double trailStepPips,
              const double breakevenAfterPips,
              const double breakevenAtrMult,
              const double tickSize,
              const int stopLevelPoints,
              const int freezeLevelPoints)
   {
      if(atrValue <= 0.0 || atrMultiplier <= 0.0 || m_point <= 0.0)
         return 0;

      double trailDistance = atrValue * atrMultiplier;
      double activateDistance = m_pipSize * activateAfterProfitPips;
      double stepDistance = m_pipSize * trailStepPips;
      // BUG-013 fix: breakeven must not trigger below market noise. Gate it by
      // ATR so a fixed pipe value smaller than the gold spread cannot slit winners.
      double breakevenDistance = MathMax(m_pipSize * breakevenAfterPips,
                                         atrValue * breakevenAtrMult);

      double bid = SymbolInfoDouble(m_symbol, SYMBOL_BID);
      double ask = SymbolInfoDouble(m_symbol, SYMBOL_ASK);
      double spread = ask - bid;

      int modifiedCount = 0;

      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         ulong ticket = PositionGetTicket(i);
         if(ticket == 0)
            continue;
         if(PositionGetString(POSITION_SYMBOL) != m_symbol)
            continue;
         if((int)PositionGetInteger(POSITION_MAGIC) != m_magicNumber)
            continue;

         ENUM_POSITION_TYPE type = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
         double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
         double currentSL = PositionGetDouble(POSITION_SL);

         if(type == POSITION_TYPE_BUY)
         {
            double profitDistance = bid - openPrice;
            if(profitDistance < activateDistance)
               continue;

            double newSL = bid - trailDistance;

            if(profitDistance >= breakevenDistance)
            {
               // Cover spread when possible, but never place the stop on the
               // wrong side of the market (which the broker rejects).
               double breakEvenSL = openPrice + spread;
               if(breakEvenSL >= bid)
                  breakEvenSL = openPrice;
               if(breakEvenSL > newSL)
                  newSL = breakEvenSL;
            }

            newSL = MathFloor(newSL / tickSize) * tickSize;
            newSL = NormalizeDouble(newSL, 8);

            double minimumDistance = (double)stopLevelPoints * m_point;
            if(bid - newSL < minimumDistance)
               newSL = NormalizeDouble(bid - minimumDistance, 8);

            if(newSL <= currentSL)
               continue;
            if(currentSL > 0.0 && (newSL - currentSL) < stepDistance)
               continue;
            if((bid - newSL) < (double)freezeLevelPoints * m_point)
               continue;

            if(executor.ModifyStopLoss(ticket, newSL))
               modifiedCount++;
         }
         else if(type == POSITION_TYPE_SELL)
         {
            double profitDistance = openPrice - ask;
            if(profitDistance < activateDistance)
               continue;

            double newSL = ask + trailDistance;

            if(profitDistance >= breakevenDistance)
            {
               // Cover spread when possible, but never place the stop on the
               // wrong side of the market (which the broker rejects).
               double breakEvenSL = openPrice - spread;
               if(breakEvenSL <= ask)
                  breakEvenSL = openPrice;
               if(breakEvenSL < newSL)
                  newSL = breakEvenSL;
            }

            newSL = MathCeil(newSL / tickSize) * tickSize;
            newSL = NormalizeDouble(newSL, 8);

            double minimumDistance = (double)stopLevelPoints * m_point;
            if(newSL - ask < minimumDistance)
               newSL = NormalizeDouble(ask + minimumDistance, 8);

            if(currentSL > 0.0 && newSL >= currentSL)
               continue;
            if(currentSL > 0.0 && (currentSL - newSL) < stepDistance)
               continue;
            if((newSL - ask) < (double)freezeLevelPoints * m_point)
               continue;

            if(executor.ModifyStopLoss(ticket, newSL))
               modifiedCount++;
         }
      }

      return modifiedCount;
   }
};

#endif // TM_EA_TRAILINGENGINE_MQH
