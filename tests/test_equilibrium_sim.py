"""
Tick-level Mathematical Simulator & Stress-Test for TM_Equilibrium.
Mirrors the MQL5 modules (DualEngine, AutoSLRatchet, OrderBalancer, SafetyGuard)
on Exness XAUUSDm Standard Cent (10,000 USC = $100, 0.01 lot = 1 USC per $1.00 move).
"""
from dataclasses import dataclass, field
from typing import List, Tuple
import math
import pytest


@dataclass
class SimPosition:
    ticket: int
    side: str  # "BUY" or "SELL"
    volume: float
    open_price: float
    sl: float
    open_step: int
    comment: str = ""

    def pnl(self, bid: float, ask: float) -> float:
        # Exness XAUUSDm Standard Cent: 1.00 lot = 100 units of USC per $1 move -> 0.01 lot = 1.0 USC per $1 move
        diff = (bid - self.open_price) if self.side == "BUY" else (self.open_price - ask)
        return diff * self.volume * 100.0


class EquilibriumSim:
    def __init__(
        self,
        balance: float = 10000.0,
        initial_lot: float = 0.01,
        lot_mult: float = 1.20,
        max_lot_per_order: float = 0.05,
        max_orders_per_side: int = 4,
        max_imbalance_lot: float = 0.05,
        min_grid_step: float = 2.50,
        emergency_sl: float = 25.0,
        be_trigger: float = 1.20,
        be_buffer: float = 0.15,
        trail1_trigger: float = 2.50,
        trail1_dist: float = 1.20,
        trail2_trigger: float = 5.00,
        trail2_dist: float = 0.60,
        basket_target_pct: float = 0.04,
        min_basket_money: float = 2.5,
        pair_target_pct: float = 0.02,
        min_pair_money: float = 1.0,
        soft_dd_pct: float = 8.0,
        hedge_lock_dd_pct: float = 14.0,
        hard_stop_dd_pct: float = 20.0,
        spread: float = 0.22,
    ):
        self.balance = balance
        self.initial_balance = balance
        self.initial_lot = initial_lot
        self.lot_mult = lot_mult
        self.max_lot_per_order = max_lot_per_order
        self.max_orders_per_side = max_orders_per_side
        self.max_imbalance_lot = max_imbalance_lot
        self.min_grid_step = min_grid_step
        self.emergency_sl = emergency_sl
        self.be_trigger = be_trigger
        self.be_buffer = be_buffer
        self.trail1_trigger = trail1_trigger
        self.trail1_dist = trail1_dist
        self.trail2_trigger = trail2_trigger
        self.trail2_dist = trail2_dist
        self.basket_target_pct = basket_target_pct
        self.min_basket_money = min_basket_money
        self.pair_target_pct = pair_target_pct
        self.min_pair_money = min_pair_money
        self.soft_dd_pct = soft_dd_pct
        self.hedge_lock_dd_pct = hedge_lock_dd_pct
        self.hard_stop_dd_pct = hard_stop_dd_pct
        self.spread = spread

        self.positions: List[SimPosition] = []
        self.next_ticket = 1
        self.cycle_realized = 0.0
        self.traded_lots = 0.0
        self.cycles_closed = 0
        self.pairs_balanced = 0
        self.sl_moves = 0
        self.hedge_locks = 0
        self.hard_stops = 0
        self.hedge_locked = False
        self.halted = False
        self.peak_equity = balance
        self.max_dd_pct = 0.0
        self.last_buy_step = -999
        self.last_sell_step = -999
        self.trims_executed = 0

    def _norm_lot(self, raw: float) -> float:
        capped = min(raw, self.max_lot_per_order)
        return round(max(0.01, math.floor(capped * 100.0 + 1e-9) / 100.0), 2)

    def _open(self, side: str, vol: float, bid: float, ask: float, step: int, tag: str):
        entry = ask if side == "BUY" else bid
        sl = round(entry - self.emergency_sl, 3) if side == "BUY" else round(entry + self.emergency_sl, 3)
        self.positions.append(SimPosition(self.next_ticket, side, vol, entry, sl, step, tag))
        self.next_ticket += 1
        self.traded_lots += vol
        if side == "BUY":
            self.last_buy_step = step
        else:
            self.last_sell_step = step

    def _close_pos(self, pos: SimPosition, bid: float, ask: float):
        pnl = pos.pnl(bid, ask)
        self.balance += pnl
        self.cycle_realized += pnl
        self.positions.remove(pos)

    def step(self, step_idx: int, bid: float):
        ask = bid + self.spread

        # 0. Trigger SL hits first
        for p in list(self.positions):
            if p.side == "BUY" and bid <= p.sl:
                self._close_pos(p, p.sl, p.sl + self.spread)
            elif p.side == "SELL" and ask >= p.sl:
                self._close_pos(p, p.sl - self.spread, p.sl)

        if not self.positions:
            self.cycle_realized = 0.0
            self.hedge_locked = False

        open_pnl = sum(p.pnl(bid, ask) for p in self.positions)
        equity = self.balance + open_pnl
        if equity > self.peak_equity:
            self.peak_equity = equity
        if self.peak_equity > 0:
            dd = ((self.peak_equity - equity) / self.peak_equity) * 100.0
            self.max_dd_pct = max(self.max_dd_pct, dd)

        if self.halted:
            return

        # 1. Safety Tiers
        basket_dd = (-open_pnl / self.balance) * 100.0 if (self.balance > 0 and open_pnl < 0) else 0.0
        if self.positions and basket_dd >= self.hard_stop_dd_pct:
            for p in list(self.positions):
                self._close_pos(p, bid, ask)
            self.hard_stops += 1
            self.halted = True
            self.cycle_realized = 0.0
            return

        if self.positions and (basket_dd >= self.hedge_lock_dd_pct or self.hedge_locked):
            if not self.hedge_locked:
                self.hedge_locked = True
                self.hedge_locks += 1
            mode = "HEDGE_LOCK"
        elif self.positions and basket_dd >= self.soft_dd_pct:
            mode = "SOFT_DD"
        else:
            mode = "NORMAL"

        # 2. Auto-SL Ratchet (3 stages; wider lock trail when opposite side has >= 2 grid orders)
        buys_cnt = sum(1 for p in self.positions if p.side == "BUY")
        sells_cnt = sum(1 for p in self.positions if p.side == "SELL")
        for p in self.positions:
            opp_in_grid = (sells_cnt >= 2) if p.side == "BUY" else (buys_cnt >= 2)
            t1_dist = self.trail1_dist * (1.8 if opp_in_grid else 1.0)
            t2_dist = self.trail2_dist * (1.8 if opp_in_grid else 1.0)
            if p.side == "BUY":
                prof = bid - p.open_price
                if prof >= self.be_trigger:
                    new_sl = p.open_price + self.spread + self.be_buffer
                    if prof >= self.trail1_trigger:
                        new_sl = max(new_sl, bid - t1_dist)
                    if prof >= self.trail2_trigger:
                        new_sl = max(new_sl, bid - t2_dist)
                    new_sl = round(min(new_sl, bid - 0.05), 3)
                    if new_sl > p.open_price and new_sl >= p.sl + 0.15:
                        p.sl = new_sl
                        self.sl_moves += 1
            else:
                prof = p.open_price - ask
                if prof >= self.be_trigger:
                    new_sl = p.open_price - self.spread - self.be_buffer
                    if prof >= self.trail1_trigger:
                        new_sl = min(new_sl, ask + t1_dist)
                    if prof >= self.trail2_trigger:
                        new_sl = min(new_sl, ask + t2_dist)
                    new_sl = round(max(new_sl, ask + 0.05), 3)
                    if new_sl < p.open_price and new_sl <= p.sl - 0.15:
                        p.sl = new_sl
                        self.sl_moves += 1

        # 3. Order Balancing & Cycle Net Take Profit
        open_pnl = sum(p.pnl(bid, ask) for p in self.positions)
        cycle_net = self.cycle_realized + open_pnl
        basket_target = max(self.min_basket_money, self.balance * self.basket_target_pct / 100.0)
        pair_target = max(self.min_pair_money, self.balance * self.pair_target_pct / 100.0)
        if mode in ("SOFT_DD", "HEDGE_LOCK"):
            basket_target = pair_target

        if self.positions and cycle_net >= basket_target:
            for p in list(self.positions):
                self._close_pos(p, bid, ask)
            self.cycles_closed += 1
            self.cycle_realized = 0.0
            self.hedge_locked = False
            return

        # 3b. Realized-Pool Loser Trimming (use banked cycle profits to delete worst stuck loser early)
        losers = sorted([p for p in self.positions if p.pnl(bid, ask) < 0], key=lambda x: x.pnl(bid, ask))
        if losers and self.cycle_realized > pair_target:
            worst = losers[0]
            if self.cycle_realized + worst.pnl(bid, ask) >= pair_target:
                self._close_pos(worst, bid, ask)
                self.pairs_balanced += 1
                self.trims_executed += 1

        min_pair_req = 2 if mode in ("SOFT_DD", "HEDGE_LOCK") else 3
        if len(self.positions) >= min_pair_req:
            losers = sorted([p for p in self.positions if p.pnl(bid, ask) < 0], key=lambda x: x.pnl(bid, ask))
            winners = sorted([p for p in self.positions if p.pnl(bid, ask) > 0], key=lambda x: x.pnl(bid, ask), reverse=True)
            if losers and winners:
                w1, l1 = winners[0], losers[0]
                if w1.pnl(bid, ask) + l1.pnl(bid, ask) >= pair_target:
                    self._close_pos(w1, bid, ask)
                    self._close_pos(l1, bid, ask)
                    self.pairs_balanced += 1
                elif len(winners) >= 2:
                    w2 = winners[1]
                    if w1.pnl(bid, ask) + w2.pnl(bid, ask) + l1.pnl(bid, ask) >= pair_target:
                        self._close_pos(w1, bid, ask)
                        self._close_pos(w2, bid, ask)
                        self._close_pos(l1, bid, ask)
                        self.pairs_balanced += 1

        if not self.positions:
            self.cycle_realized = 0.0
            self.hedge_locked = False

        # 4. Dual Engine
        buys = [p for p in self.positions if p.side == "BUY"]
        sells = [p for p in self.positions if p.side == "SELL"]
        buy_lot = sum(p.volume for p in buys)
        sell_lot = sum(p.volume for p in sells)
        net_lot = buy_lot - sell_lot

        if mode == "HEDGE_LOCK":
            if abs(net_lot) >= 0.01:
                if net_lot > 0:
                    self._open("SELL", round(net_lot, 2), bid, ask, step_idx, "HLOCK")
                else:
                    self._open("BUY", round(abs(net_lot), 2), bid, ask, step_idx, "HLOCK")
            return

        if not self.positions and mode == "NORMAL":
            self._open("BUY", self.initial_lot, bid, ask, step_idx, "SEED_B")
            self._open("SELL", self.initial_lot, bid, ask, step_idx, "SEED_S")
            return

        # Empty-side reseed (counter-weight: if opposite side has >=2 orders, match half its lot to hedge/recover faster)
        if self.positions:
            if not buys and sells and (step_idx - self.last_buy_step) >= 3:
                reseed_lot = self._norm_lot(max(self.initial_lot, sell_lot * 0.5)) if len(sells) >= 2 else self.initial_lot
                new_net = (buy_lot + reseed_lot) - sell_lot
                if abs(new_net) <= self.max_imbalance_lot or abs(new_net) < abs(net_lot):
                    self._open("BUY", reseed_lot, bid, ask, step_idx, "RESEED_B")
                    return
            if not sells and buys and (step_idx - self.last_sell_step) >= 3:
                reseed_lot = self._norm_lot(max(self.initial_lot, buy_lot * 0.5)) if len(buys) >= 2 else self.initial_lot
                new_net = buy_lot - (sell_lot + reseed_lot)
                if abs(new_net) <= self.max_imbalance_lot or abs(new_net) < abs(net_lot):
                    self._open("SELL", reseed_lot, bid, ask, step_idx, "RESEED_S")
                    return

        if mode != "NORMAL":
            return

        # Grid expansion
        if buys and len(buys) < self.max_orders_per_side and ask <= min(p.open_price for p in buys) - self.min_grid_step:
            lot = self._norm_lot(self.initial_lot * (self.lot_mult ** len(buys)))
            if (buy_lot + lot) - sell_lot <= self.max_imbalance_lot:
                self._open("BUY", lot, bid, ask, step_idx, "GRID_B")
        if sells and len(sells) < self.max_orders_per_side and bid >= max(p.open_price for p in sells) + self.min_grid_step:
            lot = self._norm_lot(self.initial_lot * (self.lot_mult ** len(sells)))
            if abs(buy_lot - (sell_lot + lot)) <= self.max_imbalance_lot:
                self._open("SELL", lot, bid, ask, step_idx, "GRID_S")


def _build_regime_series() -> dict:
    # 1. Sideways oscillation (+-$6 waves)
    sideways = [3650.0 + 6.0 * math.sin(i * 0.25) for i in range(400)]
    # 2. Bull rally with pullbacks (+45 price units)
    bull = [3600.0 + 0.15 * i + 2.5 * math.sin(i * 0.4) for i in range(350)]
    # 3. Sharp Bear Crash (-55 price units)
    bear = [3680.0 - 0.18 * i + 1.5 * math.sin(i * 0.5) for i in range(350)]
    # 4. News whipsaw (+-12 spikes)
    whipsaw = [3640.0 + 12.0 * math.sin(i * 0.7) * math.cos(i * 0.13) for i in range(300)]
    return {"sideways": sideways, "bull": bull, "bear": bear, "whipsaw": whipsaw}


def test_equilibrium_across_all_market_regimes():
    series = _build_regime_series()
    for name, prices in series.items():
        sim = EquilibriumSim(balance=10000.0)
        for idx, p in enumerate(prices):
            sim.step(idx, p)

        # Must generate real volume turnover, Auto-SL moves, and never breach 20% hard DD cap
        assert sim.traded_lots >= 0.20, f"{name}: too little volume {sim.traded_lots}"
        assert sim.sl_moves > 0, f"{name}: Auto-SL never moved"
        assert sim.cycles_closed + sim.pairs_balanced > 0, f"{name}: no cycles or pairs closed"
        assert sim.max_dd_pct <= 21.0, f"{name}: MaxDD exceeded safety cap ({sim.max_dd_pct:.2f}%)"
        assert sim.balance > 7900.0, f"{name}: capital breached 80% preservation floor ({sim.balance:.2f})"


def test_equilibrium_extreme_crash_triggers_circuit_breaker_safely():
    # Straight crash of -$120 without pullbacks with oversized 0.05 lot on 5000 USC
    # Forces Tier-2 Hedge Lock (14%) / Tier-3 Hard Stop (20%) to engage and preserve >= 78% capital
    sim = EquilibriumSim(balance=5000.0, initial_lot=0.05, max_lot_per_order=0.10, max_imbalance_lot=0.25, emergency_sl=200.0)
    for idx in range(250):
        sim.step(idx, 3700.0 - idx * 0.5)

    assert sim.max_dd_pct <= 22.0
    assert sim.balance >= 3900.0
    assert sim.hedge_locks >= 1 or sim.hard_stops >= 1


if __name__ == "__main__":
    for name, prices in _build_regime_series().items():
        sim = EquilibriumSim(balance=10000.0)
        for idx, p in enumerate(prices):
            sim.step(idx, p)
        open_pnl = sum(p.pnl(prices[-1], prices[-1] + sim.spread) for p in sim.positions)
        print(
            f"{name:8s} | Bal={sim.balance:8.2f} Eq={sim.balance+open_pnl:8.2f} "
            f"Lots={sim.traded_lots:5.2f} Cycles={sim.cycles_closed:2d} Pairs={sim.pairs_balanced:2d} "
            f"SLMoves={sim.sl_moves:3d} MaxDD={sim.max_dd_pct:5.2f}% Hedge={sim.hedge_locks} Hard={sim.hard_stops}"
        )
