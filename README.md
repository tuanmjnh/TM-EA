# TM-EA (Quantitative Scalping & Multi-Agent AI Trade Orchestrator)

**Dự án:** TM-EA  
**Chiến lược P0:** `TM_SessionBreakout` (H1 Asian Range Breakout)  
**Chiến lược P1:** `TM_GoldSweepScalper` (M5 London KZ Judas Liquidity Sweep - 9 module chuẩn hóa, 1Y real-tick profitable baseline PF 1.069, DD 7.39%)  
**Module AI:** `ai_trade` (Multi-Agent Committee 5 tác tử, Hard RiskGate 6 lớp, FastMCP MT5 Server)  
**Nền tảng:** MetaTrader 5 (Exness) / MQL5 / Python 3.11 – 3.14 (Windows x64)  
**Cẩm nang sử dụng từ A - Z:** [docs/USER_GUIDE.md](file:///d:/Applications/TM-EA/docs/USER_GUIDE.md)  
**Tài liệu điều hành tối cao:** [docs/MASTER.md](file:///d:/Applications/TM-EA/docs/MASTER.md) (v5.3)  
**Báo cáo rà soát hệ thống:** [docs/audits/APP_STATE_REVIEW_2026_12_02.md](file:///d:/Applications/TM-EA/docs/audits/APP_STATE_REVIEW_2026_12_02.md)  

---

## 1. Cấu trúc Dự án (Project Layout)

```text
TM-EA/
├── README.md
├── .python-version              # Phiên bản Python mặc định của dự án (3.11) cho auto-detect
├── ai_trade/                    # Module Trí tuệ Nhân tạo & Giao tiếp MT5 (Python 3.11 - 3.14)
│   ├── requirements.txt         # Danh sách thư viện Python cần cài đặt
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
├── scripts/                     # Bộ launcher 1-Click + tự nhận diện Python (.ps1, .cmd, .bat)
│   ├── setup_env.ps1 / .cmd     # Khởi tạo .venv động & cài đặt ai_trade/requirements.txt
│   └── _resolve_python.ps1/.cmd # Tự động tìm .venv -> .python-version -> Python Install Manager
└── tests/                       # Test suite tự động (Pytest: 4 files, 15 test cases)
```

---

## 2. Cài đặt Môi trường & Thư viện Ban đầu (Initial Setup)

> ⚠️ **Lưu ý quan trọng về phiên bản Python:** Thư viện `MetaTrader5` trên PyPI hiện chỉ hỗ trợ **Windows 64-bit** với **Python 3.11 – 3.14** (chưa có wheel cho Python 3.15+). Nếu máy đang dùng **Python Install Manager**, các bản Python được quản lý tại `%LOCALAPPDATA%\Python\pythoncore-<ver>-64` (ví dụ `...\pythoncore-3.11-64`).

### Cách 1: Khởi tạo Tự động 1-Click (Khuyên dùng)
Dự án đã có sẵn file [`.python-version`](file:///d:/Applications/TM-EA/.python-version) (`3.11`) và bộ script tự động nhận diện Python tương thích từ `.venv`, `%LOCALAPPDATA%\TM-EA\.venv`, hoặc Python Install Manager (`py -3.11` / `%LOCALAPPDATA%\Python\pythoncore-3.11-64`):

```powershell
# Chạy bằng PowerShell tại thư mục gốc D:\Applications\TM-EA\
powershell -ExecutionPolicy Bypass -File .\scripts\setup_env.ps1
# Hoặc nhấp đúp: scripts\setup_env.cmd
```
*(Nếu ổ/thư mục `D:\Applications\TM-EA` có nhãn `Low Mandatory Level` khiến `ensurepip` / `_ctypes` lỗi khi tạo `.venv` tại chỗ, `setup_env.ps1` sẽ tự động tạo `.venv` tại `%LOCALAPPDATA%\TM-EA\.venv` và các script trong `scripts/` sẽ tự động dùng đường dẫn đó.)*

### Cách 2: Cài đặt Thủ công qua PowerShell
```powershell
# 1. Kiểm tra các phiên bản Python Install Manager hiện có (cài 3.11 nếu chưa có: py install 3.11)
py list

# 2. Tạo môi trường ảo .venv bằng Python 3.11 (hoặc 3.12 / 3.14)
# (Nếu thư mục .venv cũ bị lỗi đường dẫn Python, xóa trước: Remove-Item -Recurse -Force .venv)
py -3.11 -m venv .venv

# 3. Kích hoạt môi trường ảo & cài đặt thư viện
.\.venv\Scripts\Activate.ps1
python -m pip install --upgrade pip
pip install -r ai_trade/requirements.txt

# 4. Kiểm tra nhanh & chạy test suite (15 test cases)
python -c "import MetaTrader5, fastmcp, pydantic; print('Imports OK')"
pytest -v
```

> **Cấu hình bản mặc định cho Python Install Manager (Tùy chọn):** Toàn bộ script trong `scripts/` tự động ưu tiên `.venv` -> `.python-version` (`3.11`) -> `3.11..3.14` bất kể bản mặc định toàn cục là `3.15`. Nếu bạn muốn lệnh `python` toàn cục cũng mặc định dùng `3.11`, tạo file `%AppData%\Python\PyManager.json` với nội dung `{"default_tag": "3.11-64"}` rồi chạy `py install --refresh` (hoặc đặt biến môi trường `$env:PYTHON_MANAGER_DEFAULT = "3.11-64"`).

> **Cấu hình API Key (Tùy chọn):** Nếu dùng LLM thật qua OpenAI-compatible endpoint trong [config/ai/providers.json](file:///d:/Applications/TM-EA/config/ai/providers.json), thiết lập `$env:OPENAI_API_KEY` (hoặc `$env:TOKENHARBOR_API_KEY`). Nếu chưa cấu hình API key, hệ thống tự động dùng **Offline Quant Engine** khi chạy Paper Mode.

---

## 3. Hướng dẫn Vận hành Nhanh (Quick Start)

Xem hướng dẫn cài đặt và vận hành chi tiết từng bước tại **[docs/USER_GUIDE.md](file:///d:/Applications/TM-EA/docs/USER_GUIDE.md)**. Các file trong `scripts/` tự động nhận diện `.venv` và Python Install Manager (`3.11`–`3.14`); khi chạy thủ công `python -m ...` trong terminal, nhớ kích hoạt `.\.venv\Scripts\Activate.ps1` trước.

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

## 4. Danh mục Robot Giao dịch (EA Portfolio)

Hệ thống TM-EA hiện tại quản lý danh mục gồm 2 EA chiến lược trụ cột và các EA nghiên cứu định lượng chuyên sâu:

| Robot MQL5 | Vai trò | Khung thời gian & Cặp tiền | Kiểm định & Trạng thái |
| :--- | :--- | :--- | :--- |
| **`TM_GoldSweepScalper`** | **P1 (Core)** | **M5 (XAUUSDm)** | **Kiến trúc 9 module tách rời**. Kiểm định 1 năm tick thật Exness: **PF 1.069, Max Drawdown 7.39%**. Auto GMT offset, dynamic filling, ATR trailing & breakeven. |
| **`TM_SessionBreakout`** | **P0 (Core)** | **H1 (XAUUSDm / Forex)** | Phá vỡ biên độ phiên Á (Asian Range Breakout). Kiểm định 3 năm Walk-Forward: **PF 1.527 (bản fix v4.4) – 1.666 (bản gốc), Win Rate ~25.24% (R:R 1:5)**. |
| **`TM_ScopeTB`** | Nghiên cứu | M15 (EURUSD, XAUUSD) | Scope Asian Range Raid & Trend Breakout. |
| **`TM_MeanRevert`** | Nghiên cứu | M15 / H1 | Bắt nhịp hồi quy về giá trị trung bình (Mean Reversion) khi thị trường quá bán/quá mua. |
| **`TM_SweepReversal`** | Nghiên cứu | M5 (XAUUSD) | Thuật toán chuyên biệt quét râu đảo chiều (Judas Swing). |
| **`TM_Wonderwhales`** | Nghiên cứu | M5 / M15 | Bắt dòng tiền tổ chức (Smart Money / Volume Footprint). |
| **`TM_KimLa`** | Thử nghiệm | Đa khung thời gian | Mô hình chỉ báo định hướng Kim La. |

---

## 5. Ma trận Khắc phục Lỗi Kỹ thuật (Bug Resolution Matrix)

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

## 6. Bằng chứng Vận hành & Tài liệu Kiểm chứng

- **Báo cáo Rà soát Toàn diện (2026-12-02):** [docs/audits/APP_STATE_REVIEW_2026_12_02.md](file:///d:/Applications/TM-EA/docs/audits/APP_STATE_REVIEW_2026_12_02.md) — Đối chiếu thực tế source, SQLite `data/results.db` và các cảnh báo bằng chứng cần xử lý trước khi go-live.
- **Báo cáo Forward Demo Exness MT5 (105 deals tài khoản):** [reports/forward/FORWARD_DEMO_RESULTS.md](file:///d:/Applications/TM-EA/reports/forward/FORWARD_DEMO_RESULTS.md)  
  *Lưu ý kiểm định:* Xem mục 3 của [APP_STATE_REVIEW_2026_12_02.md](file:///d:/Applications/TM-EA/docs/audits/APP_STATE_REVIEW_2026_12_02.md) về việc tách bạch lệnh tài khoản với lệnh AI mở (`decision_id`).
- **Chỉ mục Báo cáo Backtest Real-Tick:** [reports/backtests/MANIFEST_INDEX.md](file:///d:/Applications/TM-EA/reports/backtests/MANIFEST_INDEX.md)  
  *Dữ liệu:* Chi tiết các lần chạy tick thật 1 năm cho `TM_GoldSweepScalper` (PF 1.069) và 3 năm Walk-Forward cho `TM_SessionBreakout` (PF 1.666).
- **Cẩm nang Vận hành từ A - Z:** [docs/USER_GUIDE.md](file:///d:/Applications/TM-EA/docs/USER_GUIDE.md) — Hướng dẫn cài đặt, cấu hình preset, dời hòa vốn tự động và nút dừng khẩn cấp.
- **Tài liệu Điều hành Tối cao:** [docs/MASTER.md](file:///d:/Applications/TM-EA/docs/MASTER.md) — Đặc tả kiến trúc, rào chắn an toàn bất biến và lộ trình phát triển.
