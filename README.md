# TM-EA (Quantitative Scalping & Multi-Agent AI Trade Orchestrator)

**Dự án:** TM-EA  
**Chiến lược P0:** `TM_SessionBreakout` (H1 Asian Range Breakout)  
**Chiến lược P1:** `TM_GoldSweepScalper` (M5 London KZ Judas Liquidity Sweep - 9 module chuẩn hóa, 1Y real-tick profitable baseline PF 1.069, DD 7.39%)  
**Module AI:** `ai_trade` (Multi-Agent Committee 5 tác tử, Hard RiskGate 6 lớp, FastMCP MT5 Server)  
**Nền tảng:** MetaTrader 5 (Exness) / MQL5 / Python 3.11+  
**Cẩm nang sử dụng từ A - Z:** [docs/USER_GUIDE.md](file:///d:/Applications/TM-EA/docs/USER_GUIDE.md)  
**Tài liệu điều hành tối cao:** [docs/MASTER.md](file:///d:/Applications/TM-EA/docs/MASTER.md) (v5.0)  

---

## 1. Cấu trúc Dự án (Project Layout)

```text
TM-EA/
├── README.md
├── ai_trade/                    # Module Trí tuệ Nhân tạo & Giao tiếp MT5 (Python)
│   ├── bridge/
│   │   └── mt5_mcp_server.py    # MetaTrader 5 FastMCP Server (11 tools chuẩn)
│   ├── committee/               # Hội đồng 5 tác tử (Specialists, Debaters, Chair, Orchestrator)
│   ├── core/
│   │   ├── models.py            # Data contracts Pydantic
│   │   ├── provider_router.py   # Hot-swap router (TokenHarbor, Gemini, OpenAI, Ollama...)
│   │   ├── risk_gate.py         # Chốt chặn an toàn cứng (Hard RiskGate)
│   │   └── safety.py            # Module an toàn & Physical Kill-Switch
│   ├── signals/
│   │   └── detector.py          # Bộ quét tín hiệu MT5 real-time (M5 Sweep / H1 Breakout)
│   ├── storage/
│   │   └── db.py                # Quản lý cơ sở dữ liệu SQLite data/results.db
│   └── runner.py                # File thực thi trung tâm (Paper & Live Trade Runner)
├── config/
│   ├── ai/                      # Cấu hình AI: agents.json, providers.json, methods_registry.json
│   ├── sets/                    # Presets thông số chuẩn (.set) cho từng EA và mức vốn
│   └── test/                    # File cấu hình tester (.ini)
├── data/
│   └── results.db               # SQLite database lưu trữ lịch sử quyết định của AI
├── docs/
│   ├── README.md                # Bản đồ phân loại & hướng dẫn tài liệu tổng quan
│   ├── MASTER.md                # Tài liệu điều hành tối cao (v5.0 P0)
│   ├── USER_GUIDE.md            # CẨM NANG HƯỚNG DẪN SỬ DỤNG TỪ A - Z CHO NGƯỜI MỚI
│   ├── CHANGELOG.md             # Toàn bộ nhật ký cập nhật qua các phiên bản
│   ├── ARCHITECTURE.md          # Kiến trúc kỹ thuật và invariants rủi ro MQL5
│   ├── specs/                   # Đặc tả kỹ thuật (SPEC_GOLD_SCALPER, SPEC_AI_TRADE_MODULE...)
│   ├── plans/                   # Kế hoạch hành động (ACTION_PLAN_AI_TRADE, ACTION_PLAN_2026_11_19...)
│   ├── audits/                  # Báo cáo kiểm định và phân tích nguyên nhân gốc
│   ├── research/                # Các thuật toán thử nghiệm (Kim La, Wonderwhales...)
│   └── archive/v1/              # Kho lưu trữ mã nguồn và tài liệu thế hệ cũ
├── MQL5/
│   ├── Experts/                 # Mã nguồn EA MQL5: TM_GoldSweepScalper, TM_SessionBreakout (.mq5/.ex5)
│   └── Include/TM_EA/           # Module tái sử dụng: TimeService, RegimeEngine, RiskManager...
├── reports/
│   ├── backtests/               # Báo cáo kết quả backtest tick thật chi tiết
│   └── forward/                 # Nhật ký chạy thử nghiệm Demo thực tế
└── tests/                       # Test suite tự động (Pytest 6/6 tests passed 100%)
```

---

## 2. Hướng dẫn Vận hành Nhanh (Quick Start)

Xem hướng dẫn chi tiết từng bước tại **[docs/USER_GUIDE.md](file:///d:/Applications/TM-EA/docs/USER_GUIDE.md)**.

### A. Chạy AI Trade Runner ở Chế độ Paper (Không vào lệnh thật)
```powershell
# Chạy kiểm nghiệm 1 lần:
python -m ai_trade.runner --once --mode paper

# Chạy vòng lặp tự động liên tục mỗi 30s:
python -m ai_trade.runner --interval 30 --mode paper
```

### B. Chạy Tự động trên Tài khoản Exness Demo (Vào lệnh 0.01 lot)
```powershell
python -m ai_trade.runner --interval 30 --mode live --lot 0.01
```

### C. Ngắt Khẩn cấp & Đóng Sạch Lệnh (Physical Kill-Switch)
```powershell
python -m ai_trade.runner --kill
# Hoặc tạo file cờ trống: config/ai/KILL
```

## 3. Danh mục Robot Giao dịch (EA Portfolio)

Hệ thống TM-EA hiện tại quản lý danh mục gồm 2 EA chiến lược trụ cột và các EA nghiên cứu định lượng chuyên sâu:

| Robot MQL5 | Vai trò | Khung thời gian & Cặp tiền | Kiểm định & Trạng thái |
| :--- | :--- | :--- | :--- |
| **`TM_GoldSweepScalper`** | **P1 (Core)** | **M5 (XAUUSDm)** | **Kiến trúc 9 module tách rời**. Kiểm định 1 năm tick thật Exness: **PF 1.069, Max Drawdown 7.39%**. Auto GMT offset, dynamic filling, ATR trailing & breakeven. |
| **`TM_SessionBreakout`** | **P0 (Core)** | **H1 (XAUUSDm / Forex)** | Phá vỡ biên độ phiên Á (Asian Range Breakout). Kiểm định 3 năm Walk-Forward: **PF 1.527 – 1.666, Win Rate 38% (R:R 1:5)**. |
| **`TM_ScopeTB`** | Nghiên cứu | M15 (EURUSD, XAUUSD) | Scope Asian Range Raid & Trend Breakout. |
| **`TM_MeanRevert`** | Nghiên cứu | M15 / H1 | Bắt nhịp hồi quy về giá trị trung bình (Mean Reversion) khi thị trường quá bán/quá mua. |
| **`TM_SweepReversal`** | Nghiên cứu | M5 (XAUUSD) | Thuật toán chuyên biệt quét râu đảo chiều (Judas Swing). |
| **`TM_Wonderwhales`** | Nghiên cứu | M5 / M15 | Bắt dòng tiền tổ chức (Smart Money / Volume Footprint). |
| **`TM_KimLa`** | Thử nghiệm | Đa khung thời gian | Mô hình chỉ báo định hướng Kim La. |

---

## 4. Ma trận Khắc phục Lỗi Kỹ thuật (Bug Resolution Matrix)

Toàn bộ các lỗi kỹ thuật lịch sử (BUG-001 → BUG-008) từ thế hệ v1/v2 đã được xử lý triệt để trong kiến trúc modular v5.x:

| Mã Bug | Mô tả sự cố trước đây | Trạng thái | Giải pháp kỹ thuật chuẩn hóa v5.x |
| :--- | :--- | :--- | :--- |
| **BUG-001** | `ATR_Channel_Period` là input chết; breakout dùng sai ATR | **RESOLVED** | Loại bỏ hoàn toàn input thừa; chuẩn hóa tính toán ATR độc lập trong `RegimeEngine.mqh` và `SymbolSpecs.mqh`. |
| **BUG-002** | Hard-code `ORDER_FILLING_FOK` gây lỗi `10030` | **RESOLVED** | Hàm `AutoSelectFilling(symbol)` trong [TradeExecutor.mqh](file:///d:/Applications/TM-EA/MQL5/Include/TM_EA/TradeExecutor.mqh) tự động đọc `SYMBOL_FILLING_MODE` từ broker (chọn FOK / IOC / RETURN linh hoạt). |
| **BUG-003** | `Consecutive-loss` đếm trùng sau khi restart terminal | **RESOLVED** | Quản lý trạng thái theo ngày lịch sử và lọc `DEAL_ENTRY_OUT` theo timestamp trong [Guards.mqh](file:///d:/Applications/TM-EA/MQL5/Include/TM_EA/Guards.mqh). |
| **BUG-004** | News filter vô hiệu trong Strategy Tester | **RESOLVED** | Chuyển toàn bộ logic tin tức vĩ mô sang tác tử News/Sentiment Analyst trong tầng AI `ai_trade`, kết nối qua FastMCP ngoài MT5. |
| **BUG-005** | Báo cáo backtest cũ bị trùng lặp | **RESOLVED** | Phân tách thư mục báo cáo theo timestamp và cấu trúc manifest độc lập trong [reports/backtests/](file:///d:/Applications/TM-EA/reports/backtests/). |
| **BUG-006** | Binary `.ex5` bị lệch pha so với mã nguồn `.mq5` | **RESOLVED** | Quy trình xác thực build tự động, đối chiếu timestamp và hash nhị phân trước khi kiểm định. |
| **BUG-007** | Tính kích thước vị thế bỏ qua phí spread & commission | **RESOLVED** | [RiskManager.mqh](file:///d:/Applications/TM-EA/MQL5/Include/TM_EA/RiskManager.mqh) tích hợp trực tiếp `CommissionPerLot` và cộng đệm spread vào công thức tính loss-per-lot. |
| **BUG-008** | Margin check ước lượng sai bằng `Min_Volume` | **RESOLVED** | Truyền trực tiếp khối lượng dự kiến vào hàm kiểm tra ký quỹ `OrderCalcMargin` trước khi gửi lệnh. |

---

## 5. Bằng chứng Vận hành & Tài liệu Kiểm chứng

- **Báo cáo Forward Demo Exness MT5 thật (105 deals):** [reports/forward/FORWARD_DEMO_RESULTS.md](file:///d:/Applications/TM-EA/reports/forward/FORWARD_DEMO_RESULTS.md)  
  *Kết quả:* **Win Rate 65.7%**, Max Drawdown **3.49%**, 0 vi phạm an toàn, số dư hiện tại **$4,901.04 USD**.
- **Chỉ mục Báo cáo Backtest Real-Tick:** [reports/backtests/MANIFEST_INDEX.md](file:///d:/Applications/TM-EA/reports/backtests/MANIFEST_INDEX.md)  
  *Dữ liệu:* Chi tiết các lần chạy tick thật 1 năm cho `TM_GoldSweepScalper` (PF 1.069) và 3 năm Walk-Forward cho `TM_SessionBreakout` (PF 1.666).
- **Cẩm nang Vận hành từ A - Z:** [docs/USER_GUIDE.md](file:///d:/Applications/TM-EA/docs/USER_GUIDE.md) — Hướng dẫn cài đặt, cấu hình preset, dời hòa vốn tự động và nút dừng khẩn cấp.
- **Tài liệu Điều hành Tối cao:** [docs/MASTER.md](file:///d:/Applications/TM-EA/docs/MASTER.md) — Đặc tả kiến trúc, rào chắn an toàn bất biến và lộ trình phát triển.
