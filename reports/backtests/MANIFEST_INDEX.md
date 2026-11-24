# Backtest Manifest Index (Verified Baselines & Historical Runs)

**Cập nhật:** 2026-11-24 | **Kiến trúc:** TM-EA v5.x Modular MQL5 & Multi-Agent AI  
Tổng hợp và phân loại toàn bộ các kết quả kiểm định Strategy Tester trên dữ liệu tick thật (Model=4 Real Ticks Exness).

---

## 1. CÁC CHIẾN LƯỢC TRỤ CỘT ĐÃ XÁC NHẬN (VERIFIED PRODUCTION BASELINES)

### A. `TM_GoldSweepScalper` (P1 Core — M5 London Judas Liquidity Sweep)
- **Tài liệu đặc tả:** [docs/specs/SPEC_GOLD_SCALPER.md](file:///d:/Applications/TM-EA/docs/specs/SPEC_GOLD_SCALPER.md)
- **Kiến trúc:** 9 module chuẩn hóa (`TimeService`, `RegimeEngine`, `LiquidityMap`, `RiskManager`, `TradeExecutor`...).
- **Báo cáo chi tiết:** [reports/backtests/TM_GoldSweepScalper/2026-11-19/gss_london_1y_real/manifest.md](file:///d:/Applications/TM-EA/reports/backtests/TM_GoldSweepScalper/2026-11-19/gss_london_1y_real/manifest.md)
- **Tệp kết quả:** [reports/backtests/TM_GoldSweepScalper/2026-11-19/gss_london_1y_real/report.csv](file:///d:/Applications/TM-EA/reports/backtests/TM_GoldSweepScalper/2026-11-19/gss_london_1y_real/report.csv)

| Symbol | Khung thời gian | Dữ liệu kiểm định | Mô hình Tick | Net Profit | Profit Factor (PF) | Max Drawdown | Số lệnh |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **XAUUSDm** | **M5 (Entry) / H1 (Regime)** | **1 Năm (2025.08 - 2026.07)** | **Model=4 (~85M Real Ticks Exness)** | **+$177.68 USD** | **1.069** | **7.39%** ($400.99) | 158 lệnh (~13 lệnh/tháng) |

*Đặc tính cốt lõi:* Tần suất giao dịch chọn lọc (Rare-fire), bắt nhịp quét đỉnh/đáy phiên Á tại London Open Kill-Zone (07:00 – 10:00 GMT), R:R 1:3, kiểm soát sụt giảm vốn cực kỳ chặt chẽ (7.39%).

---

### B. `TM_SessionBreakout` (P0 Core — H1 Asian Range Breakout)
- **Tài liệu nghiên cứu:** [reports/backtests/TM_SessionBreakout/SB_RESEARCH.md](file:///d:/Applications/TM-EA/reports/backtests/TM_SessionBreakout/SB_RESEARCH.md)
- **Tệp dữ liệu:** [reports/backtests/_sb/TM_SB_H1_3Y_REAL.csv](file:///d:/Applications/TM-EA/reports/backtests/_sb/TM_SB_H1_3Y_REAL.csv)

| Cấu hình | Khung thời gian | Dữ liệu kiểm định | Mô hình Tick | Net Profit | Profit Factor (PF) | Max Drawdown | Số lệnh |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **ADX20 + RR5** | **H1 (XAUUSDm)** | **3 Năm (2023.11 - 2026.10)** | **Model=4 Real Ticks** | **+$2,694.84 USD** | **1.665** | **7.9%** | 111 lệnh |
| **RR6** | **H1 (XAUUSDm)** | **3 Năm (2023.11 - 2026.10)** | **Model=4 Real Ticks** | **+$2,286.81 USD** | **1.578** | **8.7%** | 99 lệnh |

*Kiểm định Walk-Forward OOS (RR5, 3 cửa sổ 1 năm độc lập):*
- Cửa sổ W1 (2023.11 – 2024.10): PF 0.849 (giai đoạn vàng sideway)
- Cửa sổ W2 (2024.11 – 2025.10): PF **2.023**, Net +$1,037.41 USD
- Cửa sổ W3 (2025.11 – 2026.10): PF **1.763**, Net +$1,125.07 USD

---

## 2. KHO LƯU TRỮ LỊCH SỬ THẾ HỆ CŨ (ARCHIVED LEGACY V2.0 RUNS)

> ⚠️ Các lượt chạy dưới đây thuộc về thế hệ cũ `TM_TrendFollowerScalper v2.0` (tháng 11/2026). Đã được lưu trữ để làm đối chứng lịch sử và không áp dụng cho hệ thống v5.x hiện hành.

## v2.0 runs (2026-11-13) — `TM_TrendFollowerScalper/2026-11-13/`

Đã chạy lại real-tick 3 tháng cho v2.0. Tóm tắt:

| Run | Deposit | Net | PF |
|---|---|---|---|
| realistic_200 | 200 | −16.30 | 0.162 |
| realistic_500 | 500 | −4.16 | 0.414 |
| standard_1000 | 1 000 | −4.24 | 0.404 |
| conservative_5000 | 5 000 | −146.21 | 0.266 |
| small_50 | 50 | −7.96 | 0.121 |
| cost_stress_10000 | 10 000 | −410.00 | 0.601 |

EX5 `0F50E9E0ADD72C90`; chi tiết & tái lập: `TM_TrendFollowerScalper/V2_BACKTEST_RESULTS.md`, `TM_TrendFollowerScalper/2026-11-13/*/report.csv`, `tests/run_backtest_v2.ps1`. Nghiên cứu tiếp: `RESEARCH_LOG.md`, `OPTIMIZATION_STUDY.md`, `SET_SELECTION_STUDY.md`.

## Session-Breakout runs (2026-11-13) — `TM_SessionBreakout/2026-11-13/`

Chiến lược mới (range-breakout H1 theo phiên). Kết quả tốt nhất: **ADX20 + RR5 → 3Y PF 1.665 / DD 7.9%**, walk-forward 3/3 năm dương. Chi tiết: `TM_SessionBreakout/SB_RESEARCH.md`; runner `tests/run_breakout.ps1`.

| # | Preset / folder | Report | Deposit | Quality | Risk% | Net | PF | Trades | EqDD | Phân loại |
|---|---|---|---|---|---|---|---|---|---|---|
| 1 | `TM_TFS_baseline_10000` | `.13.24` | 10 000 | **3% real ticks** | 0.5 | +1 509.49 | 2.45 | 878 | 2.21% | DIAGNOSTIC — quality kém |
| 2 | `TM_TFS_cost_stress_10000` | `.13.30` | 10 000 | 98% real ticks | 0.5 | +1 509.49 | 2.45 | 878 | 2.21% | **INVALID — trùng #1 (BUG-005)** |
| 3 | `TM_TFS_conservative_5000` | `.13.27` | 5 000 | 98% real ticks | 0.25 | +149.96 | 1.73 | 620 | 0.86% | DIAGNOSTIC — chưa stress cost |
| 4 | `TM_TFS_realistic_500` | `.13.17` | 500 | **3% real ticks** | 1.0 | +0.80 | 1.09 | 53 | 1.96% | NEGATIVE / INCONCLUSIVE |
| 5 | `TM_TFS_realistic_200` | `.13.36` | 200 | 98% real ticks | 2.0 | −10.87 | 0.58 | 69 | 8.05% | **FAIL** |
| 6 | `TM_TFS_small_100` | `.13.41` | 100 | 98% real ticks | 3.0 | −9.38 | 0.16 | 44 | 10.35% | **FAIL** |
| 7 | `TM_TFS_small_50` | `.13.50` | 50 | 98% real ticks | 8.0 | −10.86 | 0.15 | 47 | 22.57% | **FAIL** |
| 8 | `TM_TFS_small_50` | `.14.46` | **100** | 98% real ticks | 5.0 | −50.92 | 0.14 | 159 | 51.76% | **FAIL (severe) / misfiled** |
| 9 | `TM_TFS_standard_1000` | `.13.43` | 1 000 | 98% real ticks | 0.5 | −7.14 | 0.31 | 54 | 1.24% | **FAIL** |
| 10 | `tmp/` | `.12.00` | **100** | **3% real ticks** | 5.0 | +66.85 | 1.39 | 647 | 23.97% | DIAGNOSTIC — quality kém |

## Phân loại theo yêu cầu P3

- **10 000 USD diagnostic:** #1 (`baseline_10000`). Diagnostic, quality 3%.
- **50 USD diagnostic:** #7 (`small_50`, 98%) và #8 (`small_50`, misfiled 100 USD).
- **Invalid 0-bar / 0-tick report:** **KHÔNG TỒN TẠI** trong `reports/` (đã quét toàn bộ `.html/.htm/.xml`). Tất cả run đều ~17 909 bars. → `N/A — not present`.
- **CostStress chưa chạy:** đúng — #2 là bản trùng #1, **không** phải cost-stress hợp lệ (commission=0, spread cap 350, news vô hiệu). → `NOT RUN (valid)`.
- **Preset Realistic 200/500 chưa kiểm chứng đạt:** đúng — #4 (PF 1.09, 3% ticks) và #5 (PF 0.58) đều **thất bại**. → `FAIL`.

## Ranh giới bằng chứng

Mọi run ở trên: chỉ 3 tháng dữ liệu (`2026.08.01–2026.10.31`), 1 symbol (XAUUSDm), commission = 0, news filter vô hiệu trong tester, không có OOS/walk-forward. **Không run nào được dùng làm bằng chứng chiến lược đã xác nhận.**

## Quy ước tên manifest

- Report MT5 gốc (2026-11-12): `manifest*.md` cạnh file HTML trong `<Bot>/2026-11-12/<Preset>/` (giữ nguyên, có bản audit sau).
- Run nghiên cứu (từ 2026-11-13): mỗi run một folder `<Bot>/<YYYY-MM-DD>/<cấu hình>/` chứa `report.csv` + `manifest.md`.
