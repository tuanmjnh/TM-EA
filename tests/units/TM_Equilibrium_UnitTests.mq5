//+------------------------------------------------------------------+
//| TM_Equilibrium_UnitTests.mq5                                     |
//| Self-check for TM_Equilibrium pure logic headers.                |
//| Compile via MetaEditor or run on MT5 chart.                      |
//+------------------------------------------------------------------+
#property script_show_inputs

#include "../../MQL5/Include/TM_Equilibrium/EquilibriumTypes.mqh"
#include "../../MQL5/Include/TM_Equilibrium/SafetyGuard.mqh"
#include "../../MQL5/Include/TM_Equilibrium/AutoSLRatchet.mqh"
#include "../../MQL5/Include/TM_Equilibrium/OrderBalancer.mqh"
#include "../../MQL5/Include/TM_Equilibrium/DualEngine.mqh"

int g_pass = 0;
int g_fail = 0;

void Check(const string name, const bool ok, const string expected, const string actual)
{
   if(ok) { g_pass++; Print("PASS  ", name, "  expected=", expected, " actual=", actual); }
   else   { g_fail++; Print("FAIL  ", name, "  expected=", expected, " actual=", actual); }
}

void TestSafetyGuard()
{
   CSafetyGuard guard;
   guard.Configure(350, 0, true, 21, 23, 500.0, 8.0, 14.0, 20.0, 24);

   // Rollover window 21:00 - 23:00 GMT
   datetime tRoll = D'2026.12.15 21:30:00';
   datetime tNorm = D'2026.12.15 09:30:00';
   Check("Rollover blackout active at 21:30", guard.IsRolloverBlackout(tRoll), "true",
         guard.IsRolloverBlackout(tRoll) ? "true" : "false");
   Check("Rollover blackout inactive at 09:30", !guard.IsRolloverBlackout(tNorm), "false",
         guard.IsRolloverBlackout(tNorm) ? "true" : "false");

   string reason = "";
   Check("Spread > 350 blocked", !guard.CanOpenNewEntry(400.0, tNorm, reason), "false", reason);
   Check("Spread <= 350 allowed", guard.CanOpenNewEntry(220.0, tNorm, reason), "true", reason);
   Check("Reseed blocked during rollover", !guard.CanOpenReseed(220.0, tRoll), "false", "blocked");
   Check("Reseed allowed in normal window", guard.CanOpenReseed(220.0, tNorm), "true", "allowed");

   // Global Equity DD Stop check (peak=5000, eq=3900 => 22% >= 20%)
   Check("Global DD 22% triggers stop", guard.IsGlobalDDHit(3900.0, 5000.0), "true", "hit");
   Check("Global DD 10% does not trigger", !guard.IsGlobalDDHit(4500.0, 5000.0), "false", "safe");

   // Trim-side grid pause check
   CDualEngine dual;
   dual.Configure(0.01, false, 10000.0, 1.2, 0.05, 4, 0.05, 2500, 1.25, 60000, 20.0, true, 10, 60, "TM_EQ", true, 900);
   dual.NotifySideTrimmed(1, tNorm);
   Check("BUY grid paused right after BUY trim", dual.IsSideGridPaused(1, tNorm + 60), "true", "paused");
   Check("SELL grid not paused after BUY trim", !dual.IsSideGridPaused(-1, tNorm + 60), "false", "active");
   Check("BUY grid resumed after 900s", !dual.IsSideGridPaused(1, tNorm + 901), "false", "resumed");
}

void TestBasketStateReset()
{
   SBasketState st;
   st.Reset();
   Check("Basket reset orders=0", st.totalOrders == 0, "0", IntegerToString(st.totalOrders));
   Check("Basket reset netLot=0", MathAbs(st.netLot) < 1e-9, "0.0", DoubleToString(st.netLot, 2));

   // Auto-detect broker digits scaling
   Check("Point scale 2-digit (MetaQuotes-Demo)", MathAbs(DetectBrokerPointScale(2) - 0.1) < 1e-9, "0.1", DoubleToString(DetectBrokerPointScale(2), 2));
   Check("Point scale 3-digit (Exness)", MathAbs(DetectBrokerPointScale(3) - 1.0) < 1e-9, "1.0", DoubleToString(DetectBrokerPointScale(3), 2));
   Check("ScaleCanonicalPoints 2500 @ 2-digit", ScaleCanonicalPoints(2500, 0.1) == 250, "250", IntegerToString(ScaleCanonicalPoints(2500, 0.1)));
   Check("ScaleCanonicalPoints 500 @ 2-digit", ScaleCanonicalPoints(500, 0.1) == 50, "50", IntegerToString(ScaleCanonicalPoints(500, 0.1)));
}

void OnStart()
{
   Print("=== TM_Equilibrium unit tests ===");
   TestSafetyGuard();
   TestBasketStateReset();
   PrintFormat("=== DONE: %d passed, %d failed ===", g_pass, g_fail);
   if(g_fail > 0) Alert("TM_Equilibrium unit tests: ", g_fail, " FAILED");
}
//+------------------------------------------------------------------+
