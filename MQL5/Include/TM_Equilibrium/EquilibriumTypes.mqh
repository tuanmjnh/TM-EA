//+------------------------------------------------------------------+
//| EquilibriumTypes.mqh                                             |
//| Core data structures & basket snapshot for TM_Equilibrium EA.    |
//+------------------------------------------------------------------+
#ifndef TM_EQUILIBRIUM_TYPES_MQH
#define TM_EQUILIBRIUM_TYPES_MQH

enum ESafetyMode
{
   SAFE_NORMAL = 0,       // Normal dual-sided grid & balancing
   SAFE_SOFT_DD = 1,      // Tier 1: Stop adding to losing side, balance/trail only
   SAFE_HEDGE_LOCKED = 2, // Tier 2: Net delta neutralized, await recovery/pair-close
   SAFE_HARD_HALTED = 3   // Tier 3: Emergency CloseAll triggered, cooldown active
};

struct SBasketOrder
{
   ulong              ticket;
   ENUM_POSITION_TYPE type;
   double             volume;
   double             openPrice;
   double             currentSL;
   double             currentTP;
   double             netProfit;   // POSITION_PROFIT + POSITION_SWAP
   datetime           openTime;
};

struct SBasketState
{
   int          totalOrders;
   int          buyCount;
   int          sellCount;
   double       buyLot;
   double       sellLot;
   double       netLot;          // buyLot - sellLot
   double       buyProfit;
   double       sellProfit;
   double       totalProfit;     // Open floating profit + swap
   double       cycleRealized;   // Realized profit+comm+swap from closed legs in active cycle
   double       cycleNetProfit;  // cycleRealized + totalProfit
   double       highestBuy;
   double       lowestBuy;
   double       highestSell;
   double       lowestSell;
   SBasketOrder orders[];

   void Reset()
   {
      totalOrders = 0;
      buyCount = 0;
      sellCount = 0;
      buyLot = 0.0;
      sellLot = 0.0;
      netLot = 0.0;
      buyProfit = 0.0;
      sellProfit = 0.0;
      totalProfit = 0.0;
      cycleRealized = 0.0;
      cycleNetProfit = 0.0;
      highestBuy = 0.0;
      lowestBuy = 0.0;
      highestSell = 0.0;
      lowestSell = 0.0;
      ArrayResize(orders, 0);
   }
};

struct SEquilibriumMetrics
{
   int      cyclesClosed;
   int      pairsBalanced;
   int      slMovesCount;
   int      hedgeLocksTriggered;
   int      hardStopsTriggered;
   double   totalTradedLots;
   double   peakEquity;
   double   maxDrawdownPct;

   void Reset(const double initialEquity)
   {
      cyclesClosed = 0;
      pairsBalanced = 0;
      slMovesCount = 0;
      hedgeLocksTriggered = 0;
      hardStopsTriggered = 0;
      totalTradedLots = 0.0;
      peakEquity = initialEquity;
      maxDrawdownPct = 0.0;
   }
};

void RefreshBasketState(const string symbol, const int magicNumber, SBasketState &state)
{
   state.Reset();

   int cap = 0;
   int totalPos = PositionsTotal();
   ArrayResize(state.orders, totalPos);

   for(int i = totalPos - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;
      if(PositionGetString(POSITION_SYMBOL) != symbol)
         continue;
      if((int)PositionGetInteger(POSITION_MAGIC) != magicNumber)
         continue;

      ENUM_POSITION_TYPE ptype = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      double vol = PositionGetDouble(POSITION_VOLUME);
      double openP = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl = PositionGetDouble(POSITION_SL);
      double tp = PositionGetDouble(POSITION_TP);
      double netP = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      datetime oTime = (datetime)PositionGetInteger(POSITION_TIME);

      state.orders[cap].ticket = ticket;
      state.orders[cap].type = ptype;
      state.orders[cap].volume = vol;
      state.orders[cap].openPrice = openP;
      state.orders[cap].currentSL = sl;
      state.orders[cap].currentTP = tp;
      state.orders[cap].netProfit = netP;
      state.orders[cap].openTime = oTime;
      cap++;

      state.totalOrders++;
      state.totalProfit += netP;

      if(ptype == POSITION_TYPE_BUY)
      {
         state.buyCount++;
         state.buyLot += vol;
         state.buyProfit += netP;
         if(state.highestBuy == 0.0 || openP > state.highestBuy) state.highestBuy = openP;
         if(state.lowestBuy == 0.0 || openP < state.lowestBuy)   state.lowestBuy = openP;
      }
      else if(ptype == POSITION_TYPE_SELL)
      {
         state.sellCount++;
         state.sellLot += vol;
         state.sellProfit += netP;
         if(state.highestSell == 0.0 || openP > state.highestSell) state.highestSell = openP;
         if(state.lowestSell == 0.0 || openP < state.lowestSell)   state.lowestSell = openP;
      }
   }

   ArrayResize(state.orders, cap);
   state.netLot = state.buyLot - state.sellLot;
}

//+------------------------------------------------------------------+
//| Auto-Detect Broker Point Scale (2/4-digit vs 3/5-digit)          |
//| Canonical inputs assume 3-digit Gold (1000 pts = $1.00).         |
//| On 2-digit Gold (MetaQuotes-Demo, 100 pts = $1.00), scale = 0.1. |
//+------------------------------------------------------------------+
double DetectBrokerPointScale(const int digits)
{
   if(digits == 2 || digits == 4)
      return 0.1;
   return 1.0;
}

int ScaleCanonicalPoints(const int canonicalPts, const double scale, const int minPts = 1)
{
   return MathMax(minPts, (int)MathRound((double)canonicalPts * scale));
}

#endif // TM_EQUILIBRIUM_TYPES_MQH
