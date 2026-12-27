"""
TM-EA AI Trade Live & Paper Orchestrator Runner.
Continuously scans MT5 market rates, detects quantitative setups,
adjudicates via Multi-Agent Committee, validates through Hard RiskGate,
enforces Portfolio Capital Allocation, monitors System Health,
and executes risk-controlled trades.
"""
import sys
import time
import argparse
import logging
import datetime
from typing import Optional

if sys.platform == "win32":
    try:
        sys.stdout.reconfigure(encoding="utf-8")
        sys.stderr.reconfigure(encoding="utf-8")
    except Exception:
        pass

from .core.models import EASignal, MarketContext, VerdictEnum
from .core.safety import is_kill_active, emergency_halt_and_close
from .core.portfolio import PortfolioManager
from .core.watchdog import SystemWatchdog
from .committee.orchestrator import AIOrchestrator
from .signals.detector import SignalDetector
from .bridge.mt5_mcp_server import (
    mt5_status,
    mt5_order_send,
    mt5_position_modify,
    mt5_symbol_info,
    mt5_positions,
    mt5_account_info,
    set_terminal_path
)

# Configure logging
logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(message)s",
    handlers=[logging.StreamHandler(sys.stdout)]
)
logger = logging.getLogger("ai_trade.runner")


class TradeRunner:
    def __init__(self,
                 symbol: str = "XAUUSDm",
                 mode: str = "paper",
                 fixed_lot: float = 0.01,
                 interval: int = 30,
                 be_trigger_points: float = 2.0,
                 be_buffer_points: float = 0.3,
                 trail_trigger_points: float = 4.0,
                 trail_distance_points: float = 2.0,
                 offline_only: bool = False,
                 fast_ai: bool = False,
                 only_kill_zones: bool = True,
                 terminal_path: Optional[str] = None):
        self.symbol = symbol
        self.digits = 3
        self.mode = mode.lower()  # "paper" or "live"
        self.fixed_lot = fixed_lot
        self.interval = interval
        self.be_trigger_points = be_trigger_points
        self.be_buffer_points = be_buffer_points
        self.trail_trigger_points = trail_trigger_points
        self.trail_distance_points = trail_distance_points

        if terminal_path:
            set_terminal_path(terminal_path)

        self.orchestrator = AIOrchestrator(
            providers_path="config/ai/providers.json",
            agents_path="config/ai/agents.json",
            db_path="data/results.db",
            offline_only=offline_only,
            fast_ai=fast_ai
        )
        self.detector = SignalDetector(symbol=self.symbol, only_kill_zones=only_kill_zones)
        self.watchdog = SystemWatchdog()
        self.portfolio = PortfolioManager(
            total_equity=5000.0,
            is_live_probing=(self.mode == "live")
        )
        self.processed_candles: set = set()

    def manage_open_positions(self) -> int:
        """
        Monitor active positions, move SL to Breakeven when profit >= be_trigger_points,
        and optionally ratchet trailing stop. Returns count of modified positions.
        """
        if self.mode != "live":
            return 0

        positions = mt5_positions(self.symbol)
        if not isinstance(positions, list) or (positions and "error" in positions[0]):
            return 0

        modified_count = 0
        for p in positions:
            ticket = p.get("ticket")
            pos_type = str(p.get("type", "BUY")).upper()
            entry = p.get("price_open", 0.0)
            cur_price = p.get("price_current", 0.0)
            cur_sl = p.get("sl", 0.0)
            cur_tp = p.get("tp", 0.0)

            if not ticket or entry <= 0 or cur_price <= 0:
                continue

            # 1. Breakeven & Trailing for BUY
            if "BUY" in pos_type:
                profit_pts = cur_price - entry
                target_be_sl = round(entry + self.be_buffer_points, self.digits)
                new_sl = cur_sl

                # Check Breakeven threshold
                if profit_pts >= self.be_trigger_points and (cur_sl < target_be_sl):
                    new_sl = target_be_sl

                # Check Trailing Stop threshold (can ratchet beyond breakeven)
                if self.trail_trigger_points > 0 and profit_pts >= self.trail_trigger_points:
                    trail_sl = round(cur_price - self.trail_distance_points, self.digits)
                    if trail_sl > new_sl:
                        new_sl = trail_sl

                if new_sl > cur_sl:
                    res = mt5_position_modify(ticket=ticket, sl=new_sl, tp=cur_tp)
                    if res.get("success"):
                        logger.info(f"🛡️ [AUTO BREAKEVEN/TRAIL] Ticket #{ticket} BUY (+{profit_pts:.2f} pts) moved SL: {cur_sl} -> {new_sl} (Zero risk locked!)")
                        modified_count += 1
                    else:
                        logger.warning(f"Failed to modify SL for Ticket #{ticket}: {res.get('error') or res.get('comment')}")

            # 2. Breakeven & Trailing for SELL
            elif "SELL" in pos_type:
                profit_pts = entry - cur_price
                target_be_sl = round(entry - self.be_buffer_points, self.digits)
                new_sl = cur_sl

                # Check Breakeven threshold
                if profit_pts >= self.be_trigger_points and (cur_sl == 0.0 or cur_sl > target_be_sl):
                    new_sl = target_be_sl

                # Check Trailing Stop threshold (can ratchet beyond breakeven)
                if self.trail_trigger_points > 0 and profit_pts >= self.trail_trigger_points:
                    trail_sl = round(cur_price + self.trail_distance_points, self.digits)
                    if cur_sl == 0.0 or trail_sl < new_sl:
                        new_sl = trail_sl

                if (cur_sl == 0.0 and new_sl > 0) or (new_sl < cur_sl):
                    res = mt5_position_modify(ticket=ticket, sl=new_sl, tp=cur_tp)
                    if res.get("success"):
                        logger.info(f"🛡️ [AUTO BREAKEVEN/TRAIL] Ticket #{ticket} SELL (+{profit_pts:.2f} pts) moved SL: {cur_sl} -> {new_sl} (Zero risk locked!)")
                        modified_count += 1
                    else:
                        logger.warning(f"Failed to modify SL for Ticket #{ticket}: {res.get('error') or res.get('comment')}")

        return modified_count

    def check_connection(self) -> bool:
        """Verify MT5 terminal is active and accessible."""
        status = mt5_status()
        if not status.get("connected"):
            logger.error(f"MT5 Terminal not connected: {status.get('error')}")
            self.watchdog.pulse(status_label="DISCONNECTED", extra_meta={"error": status.get("error")})
            return False

        balance = status.get("balance", 5000.0)
        self.portfolio.total_equity = balance
        logger.info(f"MT5 Connected | Login: {status.get('login')} | Server: {status.get('server')} | Balance: ${balance:,.2f} USD")
        self.watchdog.pulse(status_label="CONNECTED", extra_meta={"login": status.get("login"), "balance": balance})
        return True

    def run_cycle(self) -> bool:
        """Execute one complete detection -> adjudication -> execution cycle."""
        # 1. Physical Kill-Switch Check
        if is_kill_active():
            logger.critical("🛑 [KILL-SWITCH ACTIVE] Trading cycle aborted. config/ai/KILL detected.")
            self.watchdog.pulse(status_label="HALTED", extra_meta={"reason": "kill_switch_active"})
            return False

        # Pulse Watchdog
        self.watchdog.pulse(status_label="RUNNING", extra_meta={"symbol": self.symbol, "mode": self.mode})

        # 2. Manage Active Positions (Auto Breakeven & Trailing Stop)
        self.manage_open_positions()

        # 3. Market Pulse
        sym_info = mt5_symbol_info(self.symbol)
        if "error" in sym_info:
            logger.warning(f"Failed to fetch quote for {self.symbol}: {sym_info.get('error')}")
            return False

        self.digits = int(sym_info.get("digits", self.digits))
        bid = sym_info.get("bid", 0.0)
        ask = sym_info.get("ask", 0.0)
        spread = sym_info.get("spread_points", 0)

        # 3. Scan for Setups independently (M5 GoldSweep + H1 SessionBreakout)
        setups = self.detector.scan_all_setups()

        if not setups:
            context = self.detector.get_market_context()
            session_name = getattr(context, "session", getattr(context, "kill_zone", "Session"))
            logger.info(f"Market Pulse [{session_name}] {self.symbol} | Bid: {bid:.3f} Ask: {ask:.3f} | Spread: {spread} pts | Regime: {context.regime} | (No active setup)")
            return True

        for signal, context in setups:
            # Deduplicate signals on identical candle time (Prevent flip-flop spam within same bar)
            candle_id = getattr(signal, "candle_time", "") or f"{signal.entry_price:.1f}"
            candle_key = f"{signal.source_ea}_{candle_id}"
            if candle_key in self.processed_candles:
                logger.info(f"Candle already evaluated for {signal.source_ea} ({candle_id}). Waiting for next bar.")
                continue

            # Mark candle as evaluated
            self.processed_candles.add(candle_key)
            if len(self.processed_candles) > 1000:
                self.processed_candles.pop()

            logger.info("=" * 60)
            logger.info(f"🎯 NEW SETUP DETECTED: {signal.source_ea} ({signal.setup_name})")
            logger.info(f"Direction: {'BUY' if signal.direction > 0 else 'SELL'} | Entry: {signal.entry_price} | SL: {signal.stop_loss} | TP: {signal.take_profit}")
            logger.info("=" * 60)

            # 4. Multi-Agent Committee Adjudication
            logger.info("🤖 Summoning Multi-Agent Committee (Technical, News, Risk, Bull/Bear, Chair)...")
            decision = self.orchestrator.evaluate_signal(context, signal)

            logger.info(f"🏛️ COMMITTEE VERDICT: {decision.verdict.value} (Confidence: {decision.confidence * 100:.1f}%)")
            logger.info(f"Risk Multiplier: {decision.execution_params.suggested_risk_mult:.2f}x | Reasoning: {decision.chair_reasoning}")

            # 5. RiskGate Check
            if not decision.validation.passed:
                logger.warning(f"❌ BLOCKED BY HARD RISKGATE: {decision.validation.reason} ({decision.validation.violations})")
                continue

            # Check Actionable Verdicts
            is_actionable = decision.verdict in [
                VerdictEnum.STRONG_BUY, VerdictEnum.BUY, VerdictEnum.OVERWEIGHT,
                VerdictEnum.UNDERWEIGHT, VerdictEnum.SELL, VerdictEnum.STRONG_SELL
            ]

            if not is_actionable:
                logger.info("⏸️ Committee decided to HOLD/CANCEL. No trade executed.")
                continue

            # 6. Portfolio Capacity & Dynamic Lot Calculation
            open_pos = mt5_positions(self.symbol) if self.mode == "live" else []
            if isinstance(open_pos, list) and open_pos and "error" in open_pos[0]:
                open_pos = []

            proposed_risk = 1.0 * decision.execution_params.suggested_risk_mult
            can_open, effective_risk, reason = self.portfolio.can_open_trade(
                strategy_name=signal.source_ea,
                proposed_risk_pct=proposed_risk,
                open_positions=open_pos,
                direction=signal.direction
            )
            if not can_open:
                logger.warning(f"❌ BLOCKED BY PORTFOLIO MANAGER: {reason}")
                continue

            # Compute dynamic lot size based on equity, SL distance, and contract size
            dyn_lot = self.portfolio.calculate_lot_size(
                entry_price=signal.entry_price,
                stop_loss=decision.execution_params.stop_loss,
                risk_pct=effective_risk,
                min_volume=0.01,
                max_volume=max(0.01, self.fixed_lot)
            )
            lot_size = round(dyn_lot, 2)
            action_str = "BUY" if signal.direction > 0 else "SELL"
            sl = decision.execution_params.stop_loss
            tp = decision.execution_params.take_profit
            strat_tag = "GSS" if "Sweep" in signal.source_ea else ("SB" if "Breakout" in signal.source_ea else "AI")
            order_comment = f"{strat_tag}_{decision.id}" if decision.id else f"{strat_tag}_{action_str}"

            # 7. Trade Execution (Paper vs Live)
            if self.mode == "live":
                logger.info(f"🚀 [LIVE EXECUTION] Sending {action_str} {lot_size} lot (Effective Risk: {effective_risk:.2f}%, Tag: {order_comment}) on {self.symbol}...")
                res = mt5_order_send(
                    symbol=self.symbol,
                    action=action_str,
                    volume=lot_size,
                    sl=sl,
                    tp=tp,
                    deviation=20,
                    magic=999001,
                    comment=order_comment
                )
                if res.get("success"):
                    logger.info(f"✅ ORDER FILLED: Ticket #{res.get('deal')} (Order #{res.get('order')}) @ {res.get('price')}")
                else:
                    logger.error(f"❌ ORDER FAILED: Retcode {res.get('retcode')} - {res.get('error_details')}")
            else:
                logger.info(f"📝 [PAPER MODE] Virtual trade recorded: {action_str} {lot_size} lot @ {decision.execution_params.entry_price} (SL: {sl}, TP: {tp}, Risk: {effective_risk:.2f}%, Tag: {order_comment})")

        return True

    def start_loop(self):
        """Start continuous monitoring loop."""
        if not self.check_connection():
            return

        logger.info(f"Starting AI Trade Runner in [{self.mode.upper()}] mode on {self.symbol} (Interval: {self.interval}s)...")
        logger.info("Press Ctrl+C to stop.")

        try:
            while True:
                self.run_cycle()
                time.sleep(self.interval)
        except KeyboardInterrupt:
            logger.info("Runner stopped by user.")
            self.watchdog.pulse(status_label="STOPPED", extra_meta={"reason": "user_interrupt"})


def main():
    parser = argparse.ArgumentParser(description="TM-EA AI Trade Orchestrator Runner")
    parser.add_argument("--mode", type=str, default="paper", choices=["paper", "live"],
                        help="Execution mode: paper (virtual log only) or live (Exness Demo execution)")
    parser.add_argument("--symbol", type=str, default="XAUUSDm",
                        help="Trading symbol (e.g. XAUUSDm, XAUUSD)")
    parser.add_argument("--lot", type=float, default=0.01,
                        help="Base lot size for trades (default 0.01)")
    parser.add_argument("--interval", type=int, default=30,
                        help="Loop interval in seconds (default 30)")
    parser.add_argument("--be-trigger", type=float, default=2.0,
                        help="Profit price move to trigger Breakeven SL (default 2.0 USD/oz)")
    parser.add_argument("--be-buffer", type=float, default=0.3,
                        help="Price buffer above/below entry for Breakeven SL (default 0.3 USD/oz)")
    parser.add_argument("--trail-trigger", type=float, default=4.0,
                        help="Profit price move to start trailing stop (default 4.0 USD/oz, 0 to disable)")
    parser.add_argument("--trail-dist", type=float, default=2.0,
                        help="Trailing distance in USD/oz behind current price (default 2.0)")
    parser.add_argument("--no-ai", action="store_true",
                        help="Use instant rule-based quantitative filter (skip LLM API calls)")
    parser.add_argument("--fast-ai", action="store_true",
                        help="Single Chair LLM call per signal (~80%% lower token cost)")
    parser.add_argument("--allow-off-session", action="store_true",
                        help="Allow M5 SweepReversal setups outside London/NY Kill-Zones")
    parser.add_argument("--terminal-path", type=str, default=None,
                        help="Explicit path to MT5 terminal64.exe (for /portable multi-instance)")
    parser.add_argument("--once", action="store_true",
                        help="Run a single evaluation cycle and exit")
    parser.add_argument("--kill", action="store_true",
                        help="Emergency halt and liquidation trigger")

    args = parser.parse_args()

    if args.kill:
        logger.critical("Initiating emergency halt...")
        result = emergency_halt_and_close()
        print(result)
        return

    runner = TradeRunner(
        symbol=args.symbol,
        mode=args.mode,
        fixed_lot=args.lot,
        interval=args.interval,
        be_trigger_points=args.be_trigger,
        be_buffer_points=args.be_buffer,
        trail_trigger_points=args.trail_trigger,
        trail_distance_points=args.trail_dist,
        offline_only=args.no_ai,
        fast_ai=args.fast_ai,
        only_kill_zones=(not args.allow_off_session),
        terminal_path=args.terminal_path
    )

    if args.once:
        runner.check_connection()
        runner.run_cycle()
    else:
        runner.start_loop()


if __name__ == "__main__":
    main()
