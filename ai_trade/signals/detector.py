"""
Market Signal Detector for TM-EA AI Trade.
Analyzes MT5 candlestick rates in real time and detects quantitative setups:
1. TM_GoldSweepScalper: London/NY Kill-Zone Asian Liquidity Sweep Reversal on M5.
2. TM_SessionBreakout: Asian Range (00:00-06:00 GMT) Breakout on H1.
"""
import datetime
from typing import Dict, Any, List, Optional, Tuple
from ..core.models import EASignal, MarketContext
from ..bridge.mt5_mcp_server import mt5_rates, mt5_symbol_info


class SignalDetector:
    def __init__(self, symbol: str = "XAUUSDm", only_kill_zones: bool = True):
        self.symbol = symbol
        self.only_kill_zones = only_kill_zones

    def _calculate_atr(self, rates: List[Dict[str, Any]], period: int = 14) -> float:
        """Calculate Average True Range (ATR) over historical candles."""
        if len(rates) < period + 1:
            return 5.0  # Safe gold ATR default

        trs = []
        for i in range(1, len(rates)):
            high = rates[i]["high"]
            low = rates[i]["low"]
            prev_close = rates[i - 1]["close"]
            tr = max(high - low, abs(high - prev_close), abs(low - prev_close))
            trs.append(tr)

        recent_trs = trs[-period:]
        return sum(recent_trs) / len(recent_trs) if recent_trs else 5.0

    def _calculate_adx(self, rates: List[Dict[str, Any]], period: int = 14) -> float:
        """Calculate real ADX(14) using Wilder smoothing on OHLC rates."""
        if len(rates) < period * 2 + 1:
            return 25.0

        trs: List[float] = []
        plus_dm: List[float] = []
        minus_dm: List[float] = []
        for i in range(1, len(rates)):
            high = rates[i]["high"]
            low = rates[i]["low"]
            prev_high = rates[i - 1]["high"]
            prev_low = rates[i - 1]["low"]
            prev_close = rates[i - 1]["close"]

            tr = max(high - low, abs(high - prev_close), abs(low - prev_close))
            up_move = high - prev_high
            down_move = prev_low - low

            trs.append(tr)
            plus_dm.append(up_move if (up_move > down_move and up_move > 0) else 0.0)
            minus_dm.append(down_move if (down_move > up_move and down_move > 0) else 0.0)

        atr_s = sum(trs[:period])
        pdm_s = sum(plus_dm[:period])
        mdm_s = sum(minus_dm[:period])
        dx_vals: List[float] = []

        for i in range(period, len(trs)):
            atr_s = atr_s - (atr_s / period) + trs[i]
            pdm_s = pdm_s - (pdm_s / period) + plus_dm[i]
            mdm_s = mdm_s - (mdm_s / period) + minus_dm[i]
            if atr_s <= 0:
                dx_vals.append(0.0)
                continue
            pdi = 100.0 * (pdm_s / atr_s)
            mdi = 100.0 * (mdm_s / atr_s)
            denom = pdi + mdi
            dx_vals.append(100.0 * abs(pdi - mdi) / denom if denom > 0 else 0.0)

        if len(dx_vals) < period:
            return round(sum(dx_vals) / len(dx_vals), 1) if dx_vals else 25.0

        adx = sum(dx_vals[:period]) / period
        for dx in dx_vals[period:]:
            adx = ((adx * (period - 1)) + dx) / period
        return round(adx, 1)

    def detect_asian_range(self, rates_m5: List[Dict[str, Any]]) -> Tuple[float, float, bool]:
        """
        Extract current day's Asian session high and low (00:00 to 06:00 GMT).
        Filters strictly by the latest candle's UTC date so previous days' ranges are excluded.
        Returns: (asian_high, asian_low, is_valid)
        """
        if not rates_m5:
            return -1.0, 999999.0, False

        latest_dt = datetime.datetime.strptime(rates_m5[-1]["time"], "%Y-%m-%d %H:%M:%S")
        target_date = latest_dt.date()

        asian_high = -1.0
        asian_low = 999999.0
        found_candles = 0

        for c in rates_m5:
            dt = datetime.datetime.strptime(c["time"], "%Y-%m-%d %H:%M:%S")
            if dt.date() == target_date and 0 <= dt.hour < 6:
                asian_high = max(asian_high, c["high"])
                asian_low = min(asian_low, c["low"])
                found_candles += 1

        is_valid = found_candles >= 12  # At least 1 hour of M5 candles
        return asian_high, asian_low, is_valid

    def _is_in_kill_zone(self, dt_utc: datetime.datetime) -> bool:
        """Check London Kill-Zone (07:00-10:00 GMT) or NY Kill-Zone (12:30-15:00 GMT)."""
        minutes = dt_utc.hour * 60 + dt_utc.minute
        london_kz = (7 * 60) <= minutes < (10 * 60)
        ny_kz = (12 * 60 + 30) <= minutes < (15 * 60)
        return london_kz or ny_kz

    def get_market_context(self) -> MarketContext:
        """Build real-time MarketContext from MT5 live data."""
        sym = mt5_symbol_info(self.symbol)
        spread = sym.get("spread_points", 240.0) if "error" not in sym else 240.0
        digits = int(sym.get("digits", 3)) if "error" not in sym else 3
        point = float(sym.get("point", 0.001)) if "error" not in sym else 0.001
        resolved_sym = sym.get("symbol", self.symbol) if "error" not in sym else self.symbol

        rates_h1 = mt5_rates(self.symbol, "H1", 45).get("rates", [])
        atr_h1 = self._calculate_atr(rates_h1, 14)
        adx_h1 = self._calculate_adx(rates_h1, 14)

        now_utc = datetime.datetime.now(datetime.timezone.utc)
        hour = now_utc.hour
        minutes = hour * 60 + now_utc.minute

        if 0 <= hour < 7:
            session = "Asian Session"
        elif 7 <= hour < 10:
            session = "London Kill-Zone"
        elif 10 * 60 <= minutes < 12 * 60 + 30:
            session = "Pre-New York"
        elif 12 * 60 + 30 <= minutes < 15 * 60:
            session = "New York Kill-Zone"
        else:
            session = "Late Session"

        regime = "RANGE"
        if len(rates_h1) >= 5:
            c_now = rates_h1[-1]["close"]
            c_prev = rates_h1[-5]["close"]
            if c_now > c_prev + 0.5 * atr_h1:
                regime = "TREND_BULL"
            elif c_now < c_prev - 0.5 * atr_h1:
                regime = "TREND_BEAR"

        return MarketContext(
            symbol=resolved_sym,
            timestamp=datetime.datetime.now(datetime.timezone.utc).isoformat(),
            session=session,
            spread_points=float(spread),
            digits=digits,
            point=point,
            adx=adx_h1,
            adx_h1=adx_h1,
            atr=round(atr_h1, 2),
            regime=regime,
            news_risk_level="LOW"
        )

    def scan_gold_sweep(self, context: Optional[MarketContext] = None) -> Optional[Tuple[EASignal, MarketContext]]:
        """
        Scan for TM_GoldSweepScalper M5 setups after Asian Range closes (06:00+ GMT).
        When only_kill_zones=True, restricts entries to London/NY Kill-Zones.
        """
        now_utc = datetime.datetime.now(datetime.timezone.utc)
        if now_utc.hour < 6:
            return None

        in_kz = self._is_in_kill_zone(now_utc)
        if self.only_kill_zones and not in_kz:
            return None

        context = context or self.get_market_context()
        rates_m5_data = mt5_rates(self.symbol, "M5", 150)
        rates_m5 = rates_m5_data.get("rates", [])
        if len(rates_m5) < 30:
            return None

        asian_high, asian_low, valid = self.detect_asian_range(rates_m5)
        if not valid or asian_high <= 0:
            return None

        atr_m5 = self._calculate_atr(rates_m5, 14)
        latest = rates_m5[-1]
        prev = rates_m5[-2]

        # Case 1: Bearish Judas Sweep (Swept Asian High, Closed Back Below)
        if prev["high"] > asian_high and latest["close"] < asian_high:
            entry_price = latest["close"]
            sweep_top = max(prev["high"], latest["high"])
            sl_distance = max(sweep_top - entry_price + (0.75 * atr_m5), 0.75 * atr_m5)
            stop_loss = round(entry_price + sl_distance, context.digits)
            take_profit = round(entry_price - (sl_distance * 3.0), context.digits)

            signal = EASignal(
                source_ea="TM_GoldSweepScalper",
                setup_name="SweepReversal",
                symbol=context.symbol,
                timeframe="M5",
                direction=-1,
                entry_price=entry_price,
                stop_loss=stop_loss,
                take_profit=take_profit,
                candle_time=latest.get("time", ""),
                r_multiple=3.0,
                technical_score=0.88 if in_kz else 0.65,
                atr_ref=atr_m5,
                reason=f"Bearish Asian High sweep ({asian_high:.2f}) reclaim on M5"
            )
            return signal, context

        # Case 2: Bullish Judas Sweep (Swept Asian Low, Closed Back Above)
        if prev["low"] < asian_low and latest["close"] > asian_low:
            entry_price = latest["close"]
            sweep_bottom = min(prev["low"], latest["low"])
            sl_distance = max(entry_price - sweep_bottom + (0.75 * atr_m5), 0.75 * atr_m5)
            stop_loss = round(entry_price - sl_distance, context.digits)
            take_profit = round(entry_price + (sl_distance * 3.0), context.digits)

            signal = EASignal(
                source_ea="TM_GoldSweepScalper",
                setup_name="SweepReversal",
                symbol=context.symbol,
                timeframe="M5",
                direction=1,
                entry_price=entry_price,
                stop_loss=stop_loss,
                take_profit=take_profit,
                candle_time=latest.get("time", ""),
                r_multiple=3.0,
                technical_score=0.88 if in_kz else 0.65,
                atr_ref=atr_m5,
                reason=f"Bullish Asian Low sweep ({asian_low:.2f}) reclaim on M5"
            )
            return signal, context

        return None

    def scan_session_breakout(self, context: Optional[MarketContext] = None) -> Optional[Tuple[EASignal, MarketContext]]:
        """
        Scan for TM_SessionBreakout H1 Asian Range Breakout setups (after 06:00 GMT).
        """
        now_utc = datetime.datetime.now(datetime.timezone.utc)
        if now_utc.hour < 6 or now_utc.hour >= 20:
            return None

        context = context or self.get_market_context()
        rates_m5 = mt5_rates(self.symbol, "M5", 150).get("rates", [])
        rates_h1 = mt5_rates(self.symbol, "H1", 24).get("rates", [])

        if len(rates_h1) < 5 or len(rates_m5) < 30:
            return None

        asian_high, asian_low, valid = self.detect_asian_range(rates_m5)
        if not valid or asian_high <= 0:
            return None

        atr_h1 = self._calculate_atr(rates_h1, 14)
        latest_h1 = rates_h1[-1]

        # Breakout Above Asian High
        if latest_h1["close"] > asian_high:
            entry_price = latest_h1["close"]
            stop_loss = round(max(asian_low, entry_price - 1.5 * atr_h1), context.digits)
            sl_dist = entry_price - stop_loss
            if sl_dist <= 0:
                return None
            take_profit = round(entry_price + (sl_dist * 2.0), context.digits)

            signal = EASignal(
                source_ea="TM_SessionBreakout",
                setup_name="AsianBreakout",
                symbol=context.symbol,
                timeframe="H1",
                direction=1,
                entry_price=entry_price,
                stop_loss=stop_loss,
                take_profit=take_profit,
                candle_time=latest_h1.get("time", ""),
                r_multiple=2.0,
                technical_score=0.82,
                atr_ref=atr_h1,
                reason=f"H1 close ({entry_price:.2f}) broke above Asian High ({asian_high:.2f})"
            )
            return signal, context

        # Breakout Below Asian Low
        if latest_h1["close"] < asian_low:
            entry_price = latest_h1["close"]
            stop_loss = round(min(asian_high, entry_price + 1.5 * atr_h1), context.digits)
            sl_dist = stop_loss - entry_price
            if sl_dist <= 0:
                return None
            take_profit = round(entry_price - (sl_dist * 2.0), context.digits)

            signal = EASignal(
                source_ea="TM_SessionBreakout",
                setup_name="AsianBreakout",
                symbol=context.symbol,
                timeframe="H1",
                direction=-1,
                entry_price=entry_price,
                stop_loss=stop_loss,
                take_profit=take_profit,
                candle_time=latest_h1.get("time", ""),
                r_multiple=2.0,
                technical_score=0.82,
                atr_ref=atr_h1,
                reason=f"H1 close ({entry_price:.2f}) broke below Asian Low ({asian_low:.2f})"
            )
            return signal, context

        return None

    def scan_all_setups(self) -> List[Tuple[EASignal, MarketContext]]:
        """Evaluate both strategies independently using a shared MarketContext."""
        context = self.get_market_context()
        setups: List[Tuple[EASignal, MarketContext]] = []
        sweep = self.scan_gold_sweep(context=context)
        if sweep:
            setups.append(sweep)
        breakout = self.scan_session_breakout(context=context)
        if breakout:
            setups.append(breakout)
        return setups
