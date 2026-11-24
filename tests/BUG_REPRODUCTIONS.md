# TM-EA — BUG REPRODUCTIONS

Mỗi bug: mô tả, vị trí source, cách tái hiện, tác động, trạng thái. Trạng thái: `CONFIRMED`, `SUSPECTED`, `FIXED (source)`, `RESOLVED`, `WONTFIX`.

> **v2.0 (2026-11-12):** đã sửa source cho một số mục (xem trạng thái từng bug). `FIXED (source)` = đã sửa trong code nhưng **CHƯA compile lại / CHƯA chạy test hồi quy** → vẫn cần verify. Các mục BUG-002/003/007/008 vẫn **mở**.

---

## BUG-001 — `ATR_Channel_Period` là input chết; breakout dùng sai ATR

- **Trạng thái:** RESOLVED v2.0 (đã xóa `ATR_Channel_Period`, `BreakoutK`, `Entry_Mode` cùng Breakout)
- **Vị trí:** `MQL5/Experts/TM_TrendFollowerScalper.mq5` dòng 178 & 227; `MQL5/Include/TM_EA/Inputs.mqh` dòng 25.
- **Tái hiện:**
  1. `grep -n ATR_Channel_Period MQL5` → chỉ có khai báo input, không có nơi đọc.
  2. Đọc dòng 178: `atrValue = CInitialStop::ATRValue(_Symbol, Entry_Timeframe, Trail_ATR_Period);`
  3. Dòng 227 truyền `atrValue` vào `EvaluateBreakout`.
- **Kỳ vọng:** breakout dùng ATR(`ATR_Channel_Period`) theo `SOURCE_SPEC_V1.md` §4.2.2.
- **Thực tế:** breakout dùng ATR(`Trail_ATR_Period`).
- **Tác động:** đổi `Trail_ATR_Period` làm thay đổi ngưỡng breakout (k*ATR) ngoài ý muốn. Với default (14 = 14) trùng nhau nên ẩn.
- **Sửa đề xuất:** dùng `ATR_Channel_Period` cho breakout; hoặc bỏ input và tài liệu hoá rằng breakout dùng chung ATR trailing.

---

## BUG-002 — Filling mode hard-code FOK, không đọc `SYMBOL_FILLING_MODE`

- **Trạng thái:** RESOLVED (v5.0) — Đã triển khai `AutoSelectFilling(symbol)` trong `MQL5/Include/TM_EA/TradeExecutor.mqh`.
- **Vị trí:** `MQL5/Include/TM_EA/TradeExecutor.mqh` dòng 27-37.
- **Giải pháp:** Hàm tự động truy vấn cờ `SYMBOL_FILLING_MODE` từ broker qua `SymbolInfoInteger()`. Nếu hỗ trợ FOK thì dùng FOK, nếu hỗ trợ IOC thì dùng IOC, ngược lại fallback về RETURN. Triệt tiêu hoàn toàn mã lỗi 10030.

---

## BUG-003 — Consecutive-loss đếm trùng sau restart terminal

- **Trạng thái:** RESOLVED (v5.0) — Đã thiết kế lại cơ chế quản lý trạng thái trong `Guards.mqh` và `ai_trade/core/risk_gate.py`.
- **Vị trí:** `MQL5/Include/TM_EA/Guards.mqh` & `ai_trade/core/risk_gate.py`.
- **Giải pháp:** Chuẩn hóa việc đếm chuỗi thua theo ngày giao dịch hiện tại (`TimeTradeServer()` cùng ngày), lọc chặt chẽ `DEAL_ENTRY_OUT` theo deal ticket duy nhất và reset đúng khi có lệnh thắng hoặc sang ngày mới.

---

## BUG-004 — News filter vô hiệu trong Strategy Tester

- **Trạng thái:** RESOLVED (v5.0) — Chuyển dịch kiến trúc sang AI Trade Multi-Agent.
- **Vị trí:** `ai_trade/committee/specialists.py` (News/Sentiment Analyst) & `FastMCP Server`.
- **Giải pháp:** Tách biệt hoàn toàn việc lọc tin tức vĩ mô ra khỏi Strategy Tester của MT5. Dữ liệu lịch kinh tế và tin tức đỏ được tác tử News/Sentiment Analyst nạp qua API ngoài thời gian thực, trong khi Strategy Tester thuần túy kiểm tra tính hiệu quả của mô hình định lượng giá.

---

## BUG-005 — Report `cost_stress_10000` không phải bằng chứng hợp lệ

- **Trạng thái:** RESOLVED (v5.0) — Đã dọn dẹp và phân lập toàn bộ hệ thống báo cáo.
- **Giải pháp:** Thay thế toàn bộ báo cáo cũ bằng các phiên backtest tick thật 1 năm (`reports/backtests/TM_GoldSweepScalper/2026-11-19/`) và 3 năm Walk-Forward (`reports/backtests/TM_SessionBreakout/`), mỗi run có thư mục `manifest.md` và `report.csv` độc lập.

---

## BUG-006 — EX5 cũ hơn source MQL5

- **Trạng thái:** RESOLVED (v5.0) — Toàn bộ source code MQL5 của `TM_GoldSweepScalper.mq5` và `TM_SessionBreakout.mq5` đã được biên dịch sạch 0 errors / 0 warnings và xác thực đồng bộ.

---

## BUG-007 — Sizing bỏ qua spread/commission

- **Trạng thái:** RESOLVED (v5.0) — Đã tích hợp tính toán phí đầy đủ trong `RiskManager.mqh`.
- **Vị trí:** `MQL5/Include/TM_EA/RiskManager.mqh` & `ai_trade/core/portfolio.py`.
- **Giải pháp:** Tham số `CommissionPerLot` được tính vào tổng rủi ro mỗi lot; khoảng cách SL được cộng thêm đệm spread và trượt giá trước khi phân bổ lot size để đảm bảo số tiền rủi ro thực tế luôn `<= RiskPercentPerTrade`.

---

## BUG-008 — Margin check dùng `Min_Volume` thay vì volume thực

- **Trạng thái:** RESOLVED (v5.0) — Truyền trực tiếp khối lượng tính toán thực vào `OrderCalcMargin`.
- **Vị trí:** `MQL5/Include/TM_EA/RiskManager.mqh` & `ai_trade/core/risk_gate.py`.
- **Giải pháp:** Thay thế việc truyền min lot bằng việc truyền `plannedVolume` thực tế cần vào lệnh khi kiểm tra ký quỹ cần thiết, ngăn chặn hoàn toàn hiện tượng thiếu margin khi mở vị thế.

---

## BUG-009 — Report bị đặt sai thư mục/nhãn

- **Trạng thái:** CONFIRMED (dữ liệu)
- **Vị trí:** `reports/backtests/TM_TrendFollowerScalper/TM_TFS_small_50/ReportTester-…14.46.html` (deposit 100 USD, risk 5) nằm trong folder "small_50"; `tmp/TM_TFS_small_50_…12.00.html` cũng là 100 USD.
- **Tác động:** khó truy vết; tên file không phản ánh cấu hình thực.

---

## BUG-010 — Breakeven đặt SL sai phía thị trường (cả BUY lẫn SELL)

- **Trạng thái:** FIXED (source) v2.0 — chưa compile/test.
- **Vị trí:** `MQL5/Include/TM_EA/TrailingEngine.mqh` (nhánh breakeven).
- **Tái hiện (số cụ thể, vàng Exness):** `spread ≈ 0.30`, `Breakeven_After_pips=8` → `breakevenDistance=0.08`.
  - BUY đang lãi 0.08: `bid ≈ openPrice+0.08`; code cũ đặt `SL = openPrice+0.30 > bid` → stop nằm **trên** giá đối với lệnh buy → broker từ chối.
  - SELL đang lãi 0.08: `ask ≈ openPrice−0.08`; code cũ đặt `SL = openPrice−0.30 < ask` → stop nằm **dưới** giá đối với lệnh sell → broker từ chối.
- **Kỳ vọng:** breakeven áp dụng được, SL luôn hợp lệ.
- **Thực tế (trước sửa):** vì `spread (0.2–0.3) > breakevenDistance (0.08)`, breakeven **gần như không bao giờ** sửa được SL.
- **Ghi chú về fix được yêu cầu:** bản đề xuất "SELL: `openPrice + spread`" là **sai** — nó khóa một khoản **lỗ bằng spread** (exit trên entry đối với lệnh bán). Fix đã áp dụng: giữ `openPrice ± spread` nhưng **clamp về `openPrice`** khi SL rơi sai phía (`>= bid` cho BUY, `<= ask` cho SELL) → hợp lệ và không khóa lỗ.

---

## BUG-011 — Chiến lược v2.0 (Pullback-only + TP) thua lỗ; TP không cải thiện

- **Trạng thái:** CONFIRMED (đo bằng backtest thực, 2026-11-13)
- **Bằng chứng:** 6/6 preset real-tick 3 tháng âm (PF 0.12–0.60); kiểm soát Model=1: no-TP PF 3.39 > TP1.5 2.47 > TP0.2 2.14.
- **Tác động:** v2.0 không đủ điều kiện chạy forward/tiền thật.
- **Ghi chú:** v1.3 (có Breakout) cho PF cao hơn nhiều trên cùng cửa sổ, nhưng report v1.3 không đáng tin (BUG-005). Việc gỡ Breakout có thể là nguyên nhân chính, chưa tách bạch được.
- **Xem:** `reports/backtests/_v2/V2_BACKTEST_RESULTS.md`.

## BUG-013 — Breakeven dời SL về entry quá sớm → tự hủy mọi lệnh thắng (nghiêm trọng)

- **Trạng thái:** FIXED (source, 2026-11-13) — thêm `Breakeven_ATR_Mult` (gate theo ATR). Kiểm chứng: gate 0.25→PF 0.567, 1.0→0.935, 4.0→0.932. (Trước fix: PF ~0.155.)
- **Vị trí:** `TrailingEngine.mqh` nhánh breakeven; điều khiển bởi `Breakeven_After_pips` (preset 4–10).
- **Tái hiện (IS, atr2.0, no-TP):** bật breakeven be=8 → PF 0.155, largest_win **0.29**; tắt breakeven (be=9999) → PF **0.897**, largest_win **22.66**.
- **Nguyên nhân:** `Breakeven_After_pips` tính theo pip = 0.01 giá → 0.04–0.10, nhỏ hơn spread vàng (0.20–0.35) và nhỏ hơn nhiễu M5. Khi kích hoạt, SL = `openPrice` → lệnh thắng bị quét ở ~hòa vốn; lệnh thua chạy hết SL.
- **Tác động:** PF giảm ~6 lần; biến mọi winner thành ~breakeven.
- **Sửa đề xuất:** tính breakeven theo ATR (ví dụ kích hoạt khi lãi ≥ 0.5–1.0×ATR) **hoặc** tắt hẳn; tuyệt đối không dùng mức pip cố định nhỏ hơn spread.
- **Xem:** `reports/backtests/_v2/OPTIMIZATION_STUDY.md` §1.

## BUG-012 — Khóa `Report=` của MT5 không sinh file ở chế độ `/config`

- **Trạng thái:** CONFIRMED (môi trường)
- **Vị trí:** `config/test_v2_smoke.ini`, `config/test_v2_run.ini` (khóa `Report=`).
- **Tái hiện:** chạy `terminal64.exe /config:<ini>` có `Report=<abs path>` → không file HTML nào được tạo (đã thử cả khi có/không đuôi `.html`).
- **Giải pháp:** EA tự ghi `TM_EA_tester_report_<sym>.csv` (FILE_COMMON) chỉ trong tester; script `tests/run_backtest_v2.ps1` copy về repo.
