"""
Unit tests for Safety (Kill-Switch) and Signal Detection modules.
"""
import os
import pytest
from ai_trade.core.safety import is_kill_active, trigger_kill, clear_kill
from ai_trade.signals.detector import SignalDetector
from ai_trade.core.models import MarketContext, EASignal


def test_kill_switch_lifecycle():
    # 1. Clear before test
    clear_kill()
    assert not is_kill_active()

    # 2. Trigger
    p = trigger_kill("Unit test kill")
    assert is_kill_active()
    assert os.path.exists(p)

    # 3. Clear after test
    cleared = clear_kill()
    assert cleared
    assert not is_kill_active()


def test_signal_detector_calculations():
    detector = SignalDetector("XAUUSDm")
    
    # Mock candle data
    mock_candles = [
        {"time": f"2026-11-20 0{i}:00:00", "open": 3580.0, "high": 3585.0, "low": 3575.0, "close": 3582.0, "tick_volume": 100, "spread": 240}
        for i in range(1, 6)
    ]
    # Add 10 more candles to meet min requirement
    for i in range(10):
        mock_candles.append(
            {"time": f"2026-11-20 05:{i*5:02d}:00", "open": 3580.0, "high": 3588.0, "low": 3572.0, "close": 3581.0, "tick_volume": 100, "spread": 240}
        )

    high, low, valid = detector.detect_asian_range(mock_candles)
    assert valid
    assert high == 3588.0
    assert low == 3572.0

    # Ensure previous day's Asian candles are excluded when latest bar is a newer date
    mixed_candles = [
        {"time": "2026-11-19 02:00:00", "open": 3900.0, "high": 3999.0, "low": 3400.0, "close": 3950.0, "tick_volume": 100, "spread": 240}
    ] + mock_candles
    high2, low2, valid2 = detector.detect_asian_range(mixed_candles)
    assert valid2
    assert high2 == 3588.0
    assert low2 == 3572.0

    atr = detector._calculate_atr(mock_candles, 14)
    assert atr > 0.0


def test_runner_auto_breakeven_logic(monkeypatch):
    from ai_trade.runner import TradeRunner
    runner = TradeRunner(
        symbol="XAUUSDm",
        mode="live",
        be_trigger_points=25.0,
        be_buffer_points=3.0,
        trail_trigger_points=50.0,
        trail_distance_points=25.0
    )

    mock_positions = [
        # Position 1: BUY profit = 30 pts (>= 25 trigger), SL is 3570 -> Should move to 3603.0
        {
            "ticket": 101,
            "type": "BUY",
            "symbol": "XAUUSDm",
            "price_open": 3600.0,
            "price_current": 3630.0,
            "sl": 3570.0,
            "tp": 3690.0
        },
        # Position 2: SELL profit = 10 pts (< 25 trigger) -> Should NOT move
        {
            "ticket": 102,
            "type": "SELL",
            "symbol": "XAUUSDm",
            "price_open": 3600.0,
            "price_current": 3590.0,
            "sl": 3630.0,
            "tp": 3540.0
        },
        # Position 3: BUY profit = 60 pts (>= 50 trail trigger) -> Should trail to 3660 - 25 = 3635.0
        {
            "ticket": 103,
            "type": "BUY",
            "symbol": "XAUUSDm",
            "price_open": 3600.0,
            "price_current": 3660.0,
            "sl": 3603.0,
            "tp": 3720.0
        }
    ]

    modified_calls = []
    def mock_positions_func(symbol=""):
        return mock_positions

    def mock_modify_func(ticket, sl, tp):
        modified_calls.append({"ticket": ticket, "sl": sl, "tp": tp})
        return {"success": True}

    monkeypatch.setattr("ai_trade.runner.mt5_positions", mock_positions_func)
    monkeypatch.setattr("ai_trade.runner.mt5_position_modify", mock_modify_func)

    count = runner.manage_open_positions()
    # Position 1 should move to 3603.0, Position 3 should trail to 3635.0
    assert count == 2
    assert len(modified_calls) == 2
    assert modified_calls[0]["ticket"] == 101
    assert modified_calls[0]["sl"] == 3603.0
    assert modified_calls[1]["ticket"] == 103
    assert modified_calls[1]["sl"] == 3635.0


if __name__ == "__main__":
    pytest.main([__file__, "-v"])
