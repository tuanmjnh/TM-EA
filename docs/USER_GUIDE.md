# CẨM NANG HƯỚNG DẪN SỬ DỤNG TM-EA & AI TRADE TỪ A - Z

**Dự án:** TM-EA (Quantitative Scalping & Multi-Agent AI Trade Orchestrator)  
**Phiên bản tài liệu:** v5.5 | **Cập nhật:** 2026-12-27  
**Đối tượng:** Người mới bắt đầu, Trader định lượng và Nhà phát triển hệ thống  
**Tài liệu điều hành tối cao:** [docs/MASTER.md](file:///d:/Applications/TM-EA/docs/MASTER.md)  
**Đặc tả hệ thống:** [SPEC_EQUILIBRIUM_EA.md](file:///d:/Applications/TM-EA/docs/specs/SPEC_EQUILIBRIUM_EA.md) | [SPEC_GOLD_SCALPER.md](file:///d:/Applications/TM-EA/docs/specs/SPEC_GOLD_SCALPER.md) | [SPEC_AI_TRADE_MODULE.md](file:///d:/Applications/TM-EA/docs/specs/SPEC_AI_TRADE_MODULE.md)  

---

## MỤC LỤC
1. [Giới thiệu Hệ sinh thái TM-EA v5.0](#1-giới-thiệu-hệ-sinh-thái-tm-ea-v50)
2. [Cấu trúc Thư mục & Vị trí các File Quan trọng](#2-cấu-trúc-thư-mục--vị-trí-các-file-quan-trọng)
   - [2.5. Cài đặt Môi trường Python & Thư viện Ban đầu](#25-cài-đặt-môi-trường-python--thư-viện-ban-đầu)
3. [Hướng dẫn Chạy Backtest Robot MQL5 trên MT5](#3-hướng-dẫn-chạy-backtest-robot-mql5-trên-mt5)
   - 3.1. Robot `TM_GoldSweepScalper` (M5 London KZ Judas Sweep)
   - 3.2. Robot `TM_SessionBreakout` (H1 Asian Range Breakout)
4. [Hướng dẫn Cấu hình & Sử dụng MetaTrader 5 FastMCP Server](#4-hướng-dẫn-cấu-hình--sử-dụng-metatrader-5-fastmcp-server)
   - 4.1. Cơ chế kết nối tự động MCP với MT5 Terminal
   - 4.2. Danh mục 11 công cụ (Tools) chuẩn của MT5 MCP
5. [Hướng dẫn Vận hành Hệ thống AI Trade Orchestrator](#5-hướng-dẫn-vận-hành-hệ-thống-ai-trade-orchestrator)
   - 5.1. Chế độ Paper Trading (Phân tích ảo & Ghi log không vào lệnh)
   - 5.2. Chế độ Live Demo Forward (Khớp lệnh tự động vào Exness MT5)
   - 5.3. Quy trình Hội đồng AI 5 Tác tử & Cơ chế Bầu phiếu
6. [Cơ chế Ngắt Khẩn cấp — Physical Kill-Switch](#6-cơ-chế-ngắt-khẩn-cấp--physical-kill-switch)
   - 6.1. Kích hoạt khẩn cấp qua dòng lệnh CLI
   - 6.2. Kích hoạt thủ công qua File cờ `config/ai/KILL`
   - 6.3. Quy trình tự động đóng sạch lệnh bảo vệ vốn
7. [Tra cứu Dữ liệu & Đánh giá Hiệu suất (SQLite results.db)](#7-tra-cứu-dữ-liệu--đánh-giá-hiệu-suất-sqlite-resultsdb)
8. [Xử lý Sự cố Thường gặp (Troubleshooting)](#8-xử-lý-sự-cố-thường-gặp-troubleshooting)
9. [Checklist Hàng ngày cho Trader (Daily Routine)](#9-checklist-hàng-ngày-cho-trader-daily-routine)
10. [Vòng lặp Tự tiến hóa & Tối ưu hóa Tham số (Phase 3 Self-Evolution Engine)](#10-vòng-lặp-tự-tiến-hóa--tối-ưu-hóa-tham-số-phase-3-self-evolution-engine)
11. [Bảng điều khiển Hiệu suất, Giám sát Watchdog & Quản trị Danh mục (Phase 4)](#11-bảng-điều-khiển-hiệu-suất-giám-sát-watchdog--quản-trị-danh-mục-phase-4)
12. [Bot Chuyên Bào Sàn `TM_Equilibrium`, Chuẩn Tài Khoản & Đòn Bẩy Khuyến Nghị](#12-bot-chuyên-bào-sàn-tm_equilibrium-chuẩn-tài-khoản--đòn-bẩy-khuyến-nghị)
13. [Chạy Nhiều Bot & Mở Nhiều App MT5 Song Song Trên Một Máy](#13-chạy-nhiều-bot--mở-nhiều-app-mt5-song-song-trên-một-máy)

---

## 1. GIỚI THIỆU HỆ SINH THÁI TM-EA v5.0

Hệ thống **TM-EA v5.0** là nền tảng giao dịch định lượng Vàng (`XAUUSD` / `XAUUSDm`) kết hợp giữa **Robot MQL5 tần suất chọn lọc (Rare-fire EA)** và **Hội đồng Trí tuệ Nhân tạo Đa tác tử (Multi-Agent AI Committee)**:

```mermaid
flowchart TD
    A["Thị trường Vàng XAUUSD<br>(MetaTrader 5 Exness)"] -->|FastMCP Bridge| B["Signal Detector<br>(M5 Sweep / H1 Breakout)"]
    B -->|Bắn tín hiệu| C["Hội đồng AI (5 Tác tử)<br>Technical - News - Risk - Bull/Bear - Chair"]
    C -->|Bầu phiếu & Phân xử| D["Chốt chặn An toàn Cứng<br>(Hard RiskGate 6 Lớp)"]
    D -->|Phê duyệt| E["Thực thi Lệnh<br>(mt5_order_send)"]
    D -->|Chặn vi phạm| F["Hủy lệnh / Ghi Log"]
    E --> G[("SQLite Results DB<br>data/results.db")]
    F --> G
    H["File cờ khẩn cấp<br>config/ai/KILL"] -.->|Ngắt tức thì| D
```

### Các Trụ cột Cốt lõi:
1. **Robot MQL5 Kỹ thuật**:
   - **`TM_SessionBreakout` (P0)**: Phá vỡ biên độ phiên Á (Asian Range Breakout) trên khung H1. Đã kiểm chứng 3 năm (PF 1.527 - 1.666).
   - **`TM_GoldSweepScalper` (P1)**: Bắt nhịp quét thanh khoản giả (Judas Liquidity Sweep) phiên London (07:00 – 10:00 GMT) trên khung M5. Đạt kết quả kiểm định 1 năm tick thật Exness dương lợi nhuận: **PF 1.069, Max Drawdown 7.39%**.
2. **Hội đồng AI Thẩm định (AI Committee)**:
   - 5 tác tử độc lập phân tích đa chiều (Kỹ thuật SMC, Tin tức vĩ mô, Biến động ATR, Tranh luận Phe Bò vs Phe Gấu, Chủ tịch Hội đồng phân xử).
   - Ngăn chặn triệt để các lệnh dính tin bão giá (Non-Farm, CPI) hoặc false breakout.
3. **Chốt chặn An toàn Bất biến (Hard RiskGate)**:
   - AI chỉ là bộ lọc, **không bao giờ có quyền nới lỏng rủi ro hay xóa Stop Loss**.
   - Bắt buộc SL hợp lệ, Max Spread <= 350 pts, rủi ro tối đa <= 1% vốn, khối lượng demo an toàn 0.01 lot.
   - Có Kill-Switch vật lý ngắt khẩn cấp ngay tức thì.

---

## 2. CẤU TRÚC THƯ MỤC & VỊ TRÍ CÁC FILE QUAN TRỌNG

```text
D:\Applications\TM-EA\
├── ai_trade/                    # Module Trí tuệ Nhân tạo (Python 3.11 - 3.14)
│   ├── requirements.txt         # Danh sách thư viện Python cần cài đặt
│   ├── bridge/
│   │   └── mt5_mcp_server.py    # MetaTrader 5 FastMCP Server (11 tools chuẩn)
│   ├── committee/               # Hội đồng 5 tác tử (Specialists, Debaters, Chair, Orchestrator)
│   ├── core/
│   │   ├── models.py            # Hợp đồng dữ liệu Pydantic
│   │   ├── provider_router.py   # Bộ định tuyến API đa nhà cung cấp (TokenHarbor, Gemini, OpenAI...)
│   │   ├── risk_gate.py         # Chốt chặn bảo vệ vốn cứng (Hard RiskGate)
│   │   └── safety.py            # Module an toàn & Kill-Switch khẩn cấp
│   ├── signals/
│   │   └── detector.py          # Bộ quét tín hiệu nến real-time M5/H1 từ MT5
│   ├── storage/
│   │   └── db.py                # Quản lý cơ sở dữ liệu SQLite
│   └── runner.py                # File thực thi trung tâm (Paper & Live Trade Runner)
├── config/
│   ├── ai/                      # Toàn bộ cấu hình hệ thống AI
│   │   ├── agents.json          # Thiết lập prompt và phân bổ mô hình cho từng tác tử
│   │   ├── providers.json       # Danh mục các API Provider (TokenHarbor, Gemini, Ollama...)
│   │   └── methods_registry.json# Đăng ký các phương pháp định lượng (ICT/SMC, Wyckoff...)
│   ├── sets/                    # Thư mục chứa các file Preset thông số (.set)
│   │   ├── TM_GoldSweepScalper/ # Presets cho Gold Sweep Scalper M5
│   │   └── TM_SessionBreakout/  # Presets cho Session Breakout H1
│   └── test/                    # Các file cấu hình kiểm thử (.ini)
├── data/
│   └── results.db               # Cơ sở dữ liệu SQLite lưu vết toàn bộ quyết định của AI
├── docs/                        # Toàn bộ tài liệu kỹ thuật, kế hoạch và cẩm nang
│   ├── README.md                # Bản đồ tài liệu tổng quan
│   ├── MASTER.md                # Tài liệu điều hành tối cao
│   ├── USER_GUIDE.md            # Tài liệu này (Hướng dẫn sử dụng từ A-Z)
│   └── CHANGELOG.md             # Nhật ký cập nhật kỹ thuật
├── MQL5/
│   ├── Experts/                 # Mã nguồn EA MQL5 (.mq5 và .ex5)
│   └── Include/TM_EA/           # Các module MQL5 tái sử dụng (.mqh)
├── scripts/                     # Bộ launcher 1-Click + tự nhận diện Python (.ps1, .cmd, .bat)
│   ├── setup_env.ps1 / .cmd     # Khởi tạo .venv động & cài đặt ai_trade/requirements.txt
│   └── _resolve_python.ps1/.cmd # Bộ phân giải Python động (.venv -> .python-version -> PyManager)
├── .python-version              # Phiên bản Python mặc định của dự án (3.11)
└── tests/                       # Bộ kiểm thử tự động (Pytest: 4 files, 15 test cases)
```

---

## 2.5. Cài đặt Môi trường Python & Thư viện Ban đầu

Trước khi chạy `ai_trade.runner`, MT5 FastMCP Server, Dashboard hay `pytest`, bạn cần thiết lập đúng phiên bản Python và cài đặt toàn bộ phụ thuộc từ [ai_trade/requirements.txt](file:///d:/Applications/TM-EA/ai_trade/requirements.txt).

### Bước 1: Yêu cầu Hệ thống & Python Install Manager
- **Hệ điều hành:** Windows 64-bit (`win_amd64`), đã cài đặt **MetaTrader 5 Exness** (`C:\Program Files\MetaTrader 5 EXNESS\terminal64.exe`).
- **Python:** **Python 3.11 – 3.14 (64-bit)**. Khuyên dùng **Python 3.11** (đã khai báo tại [`.python-version`](file:///d:/Applications/TM-EA/.python-version)).
  > ⚠️ **Không dùng Python 3.15+:** Gói `MetaTrader5` trên PyPI hiện mới chỉ phát hành wheel nhị phân cho `cp36` đến `cp314` (Python 3.6 – 3.14) và không có source tarball. Cài đặt trên Python 3.15+ sẽ báo lỗi không tìm thấy phiên bản `MetaTrader5`.
- **Thư mục cài đặt với Python Install Manager (`pymanager`):** Các bản Python được quản lý tập trung tại:
  - `%LOCALAPPDATA%\Python\pythoncore-3.11-64` *(ví dụ: `C:\Users\<user>\AppData\Local\Python\pythoncore-3.11-64`)*
  - `%LOCALAPPDATA%\Python\bin` *(thư mục chứa shim `python.exe`, `python3.11.exe`)*

Kiểm tra các bản Python đang có trên máy bằng PowerShell:
```powershell
py list
# Hoặc xem đường dẫn đầy đủ:
py list -f=table
```
Nếu máy chưa có Python 3.11 (chỉ có 3.15+), cài thêm bằng Python Install Manager:
```powershell
py install 3.11
```

### Bước 2: Cơ chế Cấu hình Động Tự nhận diện Bản Mặc định
Dự án hỗ trợ **tự động phát hiện phiên bản Python phù hợp** (không cần hardcode đường dẫn theo tên người dùng và không bị ảnh hưởng nếu Python toàn cục đang đặt ở `3.15`):
1. **`TM_EA_PYTHON`** (nếu bạn chủ động chỉ định đường dẫn `python.exe`).
2. **`.venv\Scripts\python.exe`** (ưu tiên môi trường ảo cục bộ của dự án nếu đã tạo và hoạt động bình thường).
3. **[`.python-version`](file:///d:/Applications/TM-EA/.python-version)** (`3.11`) -> tự dò `py -3.11`, rồi `%LOCALAPPDATA%\Python\pythoncore-3.11-64\python.exe`.
4. **Fallback tương thích tự động (`3.11` -> `3.12` -> `3.13` -> `3.14`)** qua Python Install Manager, tự bỏ qua `3.15+`.

*(Tùy chọn toàn cục)* Nếu bạn muốn lệnh `python` gõ trực tiếp ở mọi nơi trên Windows cũng mặc định trỏ về `3.11` thay vì `3.15`, tạo file `%AppData%\Python\PyManager.json` với nội dung:
```json
{
  "default_tag": "3.11-64"
}
```
Sau đó chạy `py install --refresh` (hoặc đặt biến môi trường `$env:PYTHON_MANAGER_DEFAULT = "3.11-64"`).

### Bước 3: Khởi tạo `.venv` & Cài đặt Thư viện

#### Cách A — Chạy Script Tự động 1-Click (Khuyên dùng)
Mở PowerShell tại `D:\Applications\TM-EA\`:
```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\setup_env.ps1
```
*(Hoặc nhấp đúp `scripts\setup_env.cmd` trong Windows Explorer. Dùng thêm `-ForceRebuild` nếu muốn xóa `.venv` cũ và tạo lại từ đầu, hoặc `-UseLocalAppData` để tạo trực tiếp tại `%LOCALAPPDATA%\TM-EA\.venv`.)*

> ℹ️ **Tự động xử lý lỗi `Low Mandatory Level` trên ổ `D:\Applications`:** Nếu thư mục dự án bị gắn nhãn `Low Mandatory Level` trên Windows khiến `python.exe` bên trong `.\.venv` lỗi nạp DLL `_ctypes`/`_ssl` ngay từ bước `ensurepip`, `setup_env.ps1` sẽ tự động chuyển sang tạo môi trường ảo sạch tại `%LOCALAPPDATA%\TM-EA\.venv`. Toàn bộ script trong `scripts/` tự động nhận diện cả hai vị trí này.

#### Cách B — Thao tác Thủ công
```powershell
# Nếu .venv cũ bị lỗi (ví dụ báo "No Python at ...Python311\python.exe"), hãy xóa trước:
if (Test-Path .venv) { Remove-Item -Recurse -Force .venv }

# Tạo .venv mới với Python 3.11 từ Python Install Manager
py -3.11 -m venv .venv

# Kích hoạt môi trường ảo
.\.venv\Scripts\Activate.ps1

# Nâng cấp pip và cài toàn bộ thư viện
python -m pip install --upgrade pip
pip install -r ai_trade/requirements.txt
```
*(Nếu PowerShell chặn script `Activate.ps1`, chạy một lần: `Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser`.)*

Các nhóm thư viện trong `ai_trade/requirements.txt` gồm:
- `MetaTrader5>=5.0.0` (tự kéo kèm `numpy`): Kết nối IPC trực tiếp tới MT5 Terminal.
- `fastmcp>=2.0.0`: Khung máy chủ FastMCP cho `ai_trade/bridge/mt5_mcp_server.py`.
- `pydantic>=2.0.0`, `python-dotenv>=1.0.0`: Hợp đồng dữ liệu & nạp biến môi trường.
- `httpx>=0.25.0`, `aiohttp>=3.9.0`: Giao tiếp HTTP/Async.
- `pytest>=7.4.0`, `pytest-asyncio>=0.21.0`: Bộ kiểm thử tự động trong `tests/`.

### Bước 4: Cấu hình Biến môi trường (Tùy chọn)
- **LLM API Key:** Nếu dùng mô hình AI thật trong [config/ai/providers.json](file:///d:/Applications/TM-EA/config/ai/providers.json), đặt biến môi trường `OPENAI_API_KEY` (hoặc `TOKENHARBOR_API_KEY`) trong PowerShell hoặc file `.env`:
  ```powershell
  $env:OPENAI_API_KEY = "sk-..."
  ```
  Nếu chưa có API key, hệ thống tự động fallback sang **Offline Quant Engine** khi chạy Paper Mode.
- **Đường dẫn MT5 tùy chỉnh (nếu không cài ở thư mục mặc định):**
  ```powershell
  $env:MT5_TERMINAL_PATH = "C:\Program Files\MetaTrader 5 EXNESS\terminal64.exe"
  $env:MT5_MAX_LOT_CAP = "0.5"
  ```

### Bước 5: Xác minh sau Cài đặt
```powershell
# Kiểm tra qua bộ phân giải động (tự chọn .venv dự án hoặc %LOCALAPPDATA%\TM-EA\.venv)
powershell -NoProfile -ExecutionPolicy Bypass -Command ". '.\scripts\_resolve_python.ps1'; & $TM_EA_PY --version; & $TM_EA_PY -c 'import MetaTrader5, fastmcp, pydantic; print(\"Core dependencies OK\")'; & $TM_EA_PY -m pytest -v"
```
> 💡 **Lưu ý về `scripts/`:** Mọi file trong `scripts/` (`run_paper.*`, `run_live.*`, `run_dashboard.*`, `emergency_stop.*`, `resume_trading.*`) đều đã tích hợp `_resolve_python.ps1` / `_resolve_python.cmd`, nên sẽ **tự động dùng `.venv` (hoặc `%LOCALAPPDATA%\TM-EA\.venv`, hoặc Python 3.11 từ Python Install Manager)** ngay cả khi không kích hoạt thủ công trước.

---

## 3. HƯỚNG DẪN CHẠY BACKTEST ROBOT MQL5 TRÊN MT5

### Quy trình Chuẩn bị Chung
1. Khởi động phần mềm **MetaTrader 5 Exness**.
2. Nhấn tổ hợp phím **`Ctrl + R`** để mở cửa sổ **Strategy Tester**.
3. Tại giao diện ban đầu, chọn mục **Single** (Kiểm thử đơn kỳ).

---

### 3.1. Kiểm thử Robot `TM_GoldSweepScalper` (Khuyên dùng cho M5)

1. **Thiết lập tại tab Settings:**
   - **Expert**: `TM_GoldSweepScalper.ex5`
   - **Symbol**: `XAUUSDm` (hoặc `XAUUSD` tùy loại tài khoản)
   - **Period**: `M5`
   - **Date**: Chọn khoảng thời gian (Khuyên dùng: `2025.08.01` đến `2026.07.31` để kiểm tra trọn vẹn 1 năm).
   - **Model**: **`Every tick based on real ticks`** (Bắt buộc chọn mô hình này để test chính xác 100% từng tick thật của sàn Exness).
   - **Deposit**: `5000` (hoặc `1000`) USD.
   - **Leverage**: `1:100`.
   - **Optimization**: `Disabled`.
2. **Nạp Preset thông số tại tab Inputs:**
   - Chuyển sang tab **Inputs**.
   - Nhấp chuột phải -> Chọn **Load**.
   - Trỏ tới file: [config/sets/TM_GoldSweepScalper/TM_GSS_XAUUSD_M5_BASELINE_v1_0.set](file:///d:/Applications/TM-EA/config/sets/TM_GoldSweepScalper/TM_GSS_XAUUSD_M5_BASELINE_v1_0.set).
   - Nhấn **Open**.
3. **Bắt đầu chạy:**
   - Nhấn nút **Start** màu xanh.
   - **Kết quả kỳ vọng (Baseline 1 năm tick thật)**:
     - Lợi nhuận ròng: **+177.68 USD**.
     - Profit Factor (PF): **1.069**.
     - Max Equity Drawdown: **7.39%** (Bảo vệ vốn tuyệt đối dưới ngưỡng 8%).
     - Tần suất: ~13 lệnh / tháng (Rare-fire, chọn lọc kỹ).

---

### 3.2. Kiểm thử Robot `TM_SessionBreakout` (H1 Asian Breakout)

1. **Thiết lập tại tab Settings:**
   - **Expert**: `TM_SessionBreakout.ex5`
   - **Symbol**: `XAUUSDm`
   - **Period**: `H1`
   - **Date**: `2023.01.01` đến `2026.01.01` (Kiểm thử 3 năm).
   - **Model**: `Every tick based on real ticks`.
2. **Nạp Preset tại tab Inputs:**
   - Nhấp chuột phải -> **Load** -> Chọn [config/sets/TM_SessionBreakout/TM_SB_XAUUSD_H1_BASELINE_v1_0.set](file:///d:/Applications/TM-EA/config/sets/TM_SessionBreakout/TM_SB_XAUUSD_H1_BASELINE_v1_0.set).
3. **Kết quả kỳ vọng:**
   - Profit Factor: **1.527 – 1.666**.
   - Max Equity Drawdown: **< 8.0%**.
   - Tần suất: ~1 lệnh / ngày giao dịch.

---

## 4. HƯỚNG DẪN CẤU HÌNH & SỬ DỤNG METATRADER 5 FASTMCP SERVER

Hệ thống tích hợp sẵn một máy chủ **FastMCP Server** tại [ai_trade/bridge/mt5_mcp_server.py](file:///d:/Applications/TM-EA/ai_trade/bridge/mt5_mcp_server.py), cho phép AI Agent và IDE giao tiếp trực tiếp với phần mềm MetaTrader 5 đang chạy trên máy.

### 4.1. Cơ chế Hoạt động
- Máy chủ MCP kết nối ngầm với tệp thực thi MT5 tại:  
  `C:\Program Files\MetaTrader 5 EXNESS\terminal64.exe`
- Đã được đăng ký sẵn trong file cấu hình Antigravity toàn cục:  
  `C:\Users\tuanmjnh\.gemini\config\mcp_config.json` và `settings.json`.
- Khối lượng giao dịch tối đa qua MCP được giới hạn cứng ở mức: **`0.5 lot`** (để chống lỗi fat-finger).

### 4.2. Danh mục 11 Công cụ (Tools) Sẵn sàng Gọi

| Tên Tool MCP | Mô tả & Chức năng | Tham số chính |
|---|---|---|
| `mt5_status` | Kiểm tra trạng thái kết nối terminal, số tài khoản, server, số dư và quyền đặt lệnh | Không |
| `mt5_account_info` | Lấy chi tiết số dư (Balance), vốn thực (Equity), Margin, Margin Level, Đòn bẩy | Không |
| `mt5_symbol_info` | Đọc giá Bid/Ask thời gian thực, Spread thực tế, Digits, Point của mã Vàng | `symbol` (ví dụ `"XAUUSDm"`) |
| `mt5_rates` | Lấy dữ liệu nến lịch sử OHLCV đa khung thời gian | `symbol`, `timeframe` (`"M1"` -> `"D1"`), `count` |
| `mt5_ticks` | Lấy luồng tick giá micro-structure và biến động spread sát sao | `symbol`, `count` (1 đến 200) |
| `mt5_positions` | Liệt kê toàn bộ các lệnh đang mở kèm lợi nhuận PnL, giá vào, SL, TP | `symbol` (tùy chọn) |
| `mt5_orders` | Liệt kê các lệnh chờ (Buy Limit, Sell Stop...) đang active | `symbol` (tùy chọn) |
| `mt5_history_deals` | Truy vấn lịch sử các giao dịch đã đóng để tính toán hiệu suất | `days` (mặc định 7 ngày), `symbol` |
| `mt5_order_send` | Đặt lệnh thị trường hoặc lệnh chờ có chốt chặn an toàn (bắt buộc SL) | `symbol`, `action` (`"BUY"`, `"SELL"`), `volume`, `sl`, `tp` |
| `mt5_position_close` | Đóng một vị thế theo mã vé (Ticket) với độ trượt giá quy định | `ticket`, `deviation` |
| `mt5_position_modify` | Điều chỉnh dời Stop Loss (SL) hoặc Take Profit (TP) cho vị thế đang chạy | `ticket`, `sl`, `tp` |

---

## 5. HƯỚNG DẪN VẬN HÀNH HỆ THỐNG AI TRADE ORCHESTRATOR

Module trung tâm `ai_trade.runner` điều phối toàn bộ chu trình thông minh từ quét nến, phân tích hội đồng đến vào lệnh.

### Bộ Kịch bản Vận hành 1-Click (Operational Launcher Suite)
Để thuận tiện tối đa cho việc vận hành hằng ngày mà không cần nhớ cú pháp câu lệnh dài, hệ thống cung cấp sẵn bộ file script trong thư mục `scripts/`:

| Tên kịch bản | File chạy nhanh (`.cmd` / `.bat`) | File PowerShell | Chức năng chính |
|---|---|---|---|
| **Setup Environment (1-Click)** | [scripts/setup_env.cmd](file:///d:/Applications/TM-EA/scripts/setup_env.cmd) | `scripts/setup_env.ps1` | Tự động tìm Python 3.11–3.14 từ Python Install Manager, tạo `.venv` và cài `ai_trade/requirements.txt` |
| **Live Forward Demo** | [scripts/run_live.cmd](file:///d:/Applications/TM-EA/scripts/run_live.cmd) / `.bat` | `scripts/run_live.ps1` | Bật runner giao dịch thật trên Exness Demo (M5 Sweep + H1 Breakout, 0.01 lot, 30s/lần) |
| **Paper Forward Demo** | [scripts/run_paper.cmd](file:///d:/Applications/TM-EA/scripts/run_paper.cmd) / `.bat` | `scripts/run_paper.ps1` | Bật runner phân tích ảo, không vào lệnh, lưu đầy đủ bằng chứng vào database |
| **Go-Live Dashboard** | [scripts/run_dashboard.cmd](file:///d:/Applications/TM-EA/scripts/run_dashboard.cmd) / `.bat` | `scripts/run_dashboard.ps1` | Tự động đồng bộ lịch sử lệnh từ MT5 và đánh giá 5 Cổng Go-Live |
| **Emergency Kill-Switch** | [scripts/emergency_stop.cmd](file:///d:/Applications/TM-EA/scripts/emergency_stop.cmd) / `.bat` | `scripts/emergency_stop.ps1` | Nút dừng khẩn cấp: ngắt AI ngay lập tức và đóng toàn bộ vị thế đang mở bảo vệ vốn |
| **Resume Trading** | [scripts/resume_trading.cmd](file:///d:/Applications/TM-EA/scripts/resume_trading.cmd) / `.bat` | `scripts/resume_trading.ps1` | Xóa cờ ngắt khẩn cấp `config/ai/KILL`, đưa hệ thống về trạng thái sẵn sàng |

Mở terminal PowerShell tại thư mục dự án `D:\Applications\TM-EA\`:

### 5.1. Chế độ Paper Trading (Khuyên dùng khi mới làm quen)
Chế độ này phân tích thị trường thật, triệu tập đầy đủ Hội đồng AI tranh luận nhưng **CHỈ GHI LOG VÀO DATABASE, TUYỆT ĐỐI KHÔNG ĐẶT LỆNH THẬT**.

- **Chạy kiểm nghiệm 1 chu kỳ duy nhất (Single pass) rồi thoát:**
  ```powershell
  python -m ai_trade.runner --once --mode paper
  ```
- **Chạy vòng lặp tự động liên tục (Mặc định quét mỗi 30 giây):**
  ```powershell
  python -m ai_trade.runner --interval 30 --mode paper
  ```
- **Tùy chỉnh mã giao dịch:**
  ```powershell
  python -m ai_trade.runner --symbol XAUUSDm --interval 15 --mode paper
  ```

---

### 5.2. Chế độ Live Demo Forward (Khớp lệnh tự động vào MT5)
Chế độ này sẽ thực sự gửi lệnh vào tài khoản MetaTrader 5 (khuyên dùng trên **Tài khoản Demo Exness**).

- **Lệnh chạy tự động (Khối lượng an toàn cố định 0.01 lot):**
  ```powershell
  python -m ai_trade.runner --interval 30 --mode live --lot 0.01
  ```
- **Cơ chế an toàn tự động áp dụng:**
  - Nếu Hội đồng ra phán quyết `HOLD` hoặc `CANCEL`: **Không vào lệnh**.
  - Nếu Hội đồng ra phán quyết `BUY` hoặc `SELL`: Lệnh chỉ được gửi đi nếu vượt qua 6 lớp kiểm duyệt của **Hard RiskGate**.
  - Nếu vi phạm (ví dụ SL ngược chiều, Spread dãn quá 350 pts): **Lệnh bị hủy ngay lập tức**.

---

### 5.3. Quy trình Hội đồng AI 5 Tác tử Phân tích & Bầu phiếu

Mỗi khi xuất hiện tín hiệu nến (Setup), quy trình sau sẽ diễn ra tự động trong **< 3 giây**:

```text
[Signal Detected: M5 London Judas Sweep]
   │
   ├── 1. Technical Analyst: Đánh giá độ xuyên quét thanh khoản & nến xác nhận SMC.
   ├── 2. News/Sentiment Analyst: Tra cứu lịch kinh tế, đảm bảo không có tin đỏ Mỹ.
   ├── 3. Risk Analyst: Đánh giá spread hiện tại và biến động ATR.
   │
   ├── 4. Vòng Tranh luận (Debate):
   │      - Bull Advocate: Nêu luận điểm mua và phản bác rủi ro.
   │      - Bear Advocate: Nêu luận điểm bán và cảnh báo bẫy giá.
   │
   ├── 5. Chủ tịch Hội đồng (Committee Chair):
   │      - Đưa ra Phán quyết tối cao (5-Tier Verdict):
   │        * STRONG_BUY / BUY (100% volume đề xuất)
   │        * OVERWEIGHT (50% - 70% volume)
   │        * HOLD (Hủy lệnh, đứng ngoài thị trường)
   │        * UNDERWEIGHT (Giảm volume)
   │        * SELL / STRONG_SELL (100% sell volume)
   │
   └── 6. Hard RiskGate: Kiểm tra tính toán học trước khi đẩy ra MT5 Terminal.
```

---

### 5.4. Quản lý Vị thế Tự động — Auto Break-Even & Trailing Stop (Bảo toàn Vốn)

Để giải quyết bài toán lệnh đang thắng lớn nhưng bị thị trường giật ngược dính SL đầy đủ gây mất vốn (hoặc trader phải canh biểu đồ để chốt tay), `ai_trade/runner.py` tích hợp sẵn **Bộ Quản lý Vị thế Tự động (Active Position Manager)** chạy ngầm mỗi chu kỳ quét:

1. **Cơ chế Dời SL về Hòa vốn (Auto Break-Even / SL to Entry):**
   - **Ngưỡng kích hoạt (`--be-trigger`):** Mặc định `25.0` points ($2.5 giá vàng).
   - **Đệm bảo toàn phí (`--be-buffer`):** Mặc định `3.0` points ($0.3 giá vàng).
   - **Hành vi:** Khi lệnh BUY/SELL có lợi nhuận mở $\ge 25.0$ points, robot tự động gọi `mt5_position_modify` để dời Stop Loss về `Entry + 3.0 pts` (với BUY) hoặc `Entry - 3.0 pts` (với SELL). Lệnh chuyển sang trạng thái **Zero Risk (Rủi ro bằng 0)**, đảm bảo ngay cả khi giá quay đầu cũng có lãi nhẹ bù spread/swap.
   - **Mở khóa Hạn ngạch Rủi ro (`PortfolioManager`):** Khi SL đã về điểm hòa vốn, mức rủi ro tiềm tàng của lệnh đó tính theo công thức `max(0, Entry - SL)` trở về 0, giải phóng hạn ngạch 2.0% vốn tổng hợp cho phép hệ thống mở thêm vị thế mới mà không bị chặn.

2. **Cơ chế Bám đuôi Khóa Lãi (Trailing Stop):**
   - **Ngưỡng kích hoạt (`--trail-trigger`):** Mặc định `50.0` points ($5.0 giá vàng).
   - **Khoảng cách bám đuôi (`--trail-dist`):** Mặc định `25.0` points.
   - **Hành vi:** Khi giá tiếp tục bứt phá thuận xu hướng đạt lợi nhuận $\ge 50.0$ points, hệ thống tự động tịnh tiến kéo SL bám sát mức giá hiện tại (`Current Price - 25.0 pts` cho BUY hoặc `Current Price + 25.0 pts` cho SELL), khóa dần lợi nhuận trên bàn đàm phán.

- **Tùy chỉnh thông số qua lệnh CLI:**
  ```powershell
  python -m ai_trade.runner --mode live --be-trigger 20.0 --be-buffer 2.0 --trail-trigger 40.0 --trail-dist 20.0
  ```

---

### 5.5. Vòng lặp Tự tiến hóa & Tối ưu hóa Tham số (Self-Evolution Engine)

Hệ thống cho phép AI tự động đột biến tham số chiến lược trong vùng `AI_MUTATION_ZONE`, tự chạy backtest, tự kiểm định Walk-Forward OOS và tự động Rollback nếu hiệu suất suy giảm:

- **Chạy kiểm nghiệm nhanh 3 chu kỳ tiến hóa (Chế độ mô phỏng nhanh):**
  ```powershell
  python -m ai_trade.evolution.optimizer --cycles 3 --mock
  ```
- **Chạy tiến hóa kết hợp Strategy Tester MT5 trên tick thật:**
  ```powershell
  python -m ai_trade.evolution.optimizer --cycles 1 --strategy TM_GoldSweepScalper
  ```
- **Quay về bản tham số Champion trước đó (Auto-Rollback):**
  ```powershell
  python -m ai_trade.evolution.optimizer --rollback
  ```
- **Cơ chế an toàn cốt lõi:**
  - AI chỉ được phép đột biến trong `AI_MUTATION_ZONE` (ví dụ `Sweep_RR`, `Min_Range_ATR`, `Breakeven_ATR_Mult`).
  - Các khối bảo vệ vốn (`RiskPercentPerTrade`, `Max_Spread_Points`, `Circuit_Breaker_DD_Pct`) **được đóng băng vĩnh viễn (Frozen)**.
  - Nếu Profit Factor của biến thể mới bị suy giảm > 10% so với baseline cũ: **Hệ thống tự động hủy và Rollback về Champion cũ**.
  - Toàn bộ lịch sử tiến hóa được ghi nhận minh bạch tại file [config/ai/lineage_tree.json](file:///d:/Applications/TM-EA/config/ai/lineage_tree.json).

---

## 6. CƠ CHẾ NGẮT KHẨN CẤP — PHYSICAL KILL-SWITCH

Khi thị trường xảy ra thiên nga đen (Black Swan), tin tức chiến tranh bất ngờ, hoặc bạn muốn dừng toàn bộ hoạt động giao dịch ngay lập tức:

### 6.1. Kích hoạt Khẩn cấp qua Dòng lệnh (CLI)
Chạy lệnh sau tại PowerShell:
```powershell
python -m ai_trade.runner --kill
```
**Hệ thống sẽ thực hiện ngay 3 hành động song song:**
1. Tạo lập tức file cờ `config/ai/KILL`.
2. Đóng sạch toàn bộ các vị thế Vàng đang mở trên MT5.
3. Hủy bỏ toàn bộ các lệnh chờ (Pending orders) đang active.

### 6.2. Kích hoạt Thủ công qua File Cờ
Chỉ cần tạo một file trống có tên `KILL` bên trong thư mục [config/ai/](file:///d:/Applications/TM-EA/config/ai/):
- Đường dẫn: `d:\Applications\TM-EA\config\ai\KILL`
- Ngay tại tick quét tiếp theo, Runner sẽ thông báo:
  ```text
  [CRITICAL] 🛑 [KILL-SWITCH ACTIVE] Trading cycle aborted. config/ai/KILL detected.
  ```
  Và tự động từ chối mọi hoạt động giao dịch.

### 6.3. Mở lại Hệ thống Giao dịch Bình thường
Sau khi tình hình thị trường ổn định, để cho phép hệ thống hoạt động trở lại:
- Xóa file `config/ai/KILL` (hoặc file `config/KILL` nếu có).
- Hoặc chạy lệnh Python:
  ```powershell
  python -c "from ai_trade.core.safety import clear_kill; clear_kill()"
  ```

---

## 7. TRA CỨU DỮ LIỆU & ĐÁNH GIÁ HIỆU SUẤT (SQLite RESULTS.DB)

Toàn bộ quá trình ra quyết định của AI và kết quả giao dịch được lưu trữ vĩnh viễn tại tệp cơ sở dữ liệu SQLite:  
`d:\Applications\TM-EA\data\results.db`

### Cách Tra cứu Nhanh qua PowerShell:

1. **Xem 5 quyết định gần nhất của Hội đồng AI:**
   ```powershell
   python -c "
   import sqlite3
   conn = sqlite3.connect('data/results.db')
   c = conn.cursor()
   c.execute('SELECT id, timestamp, symbol, source_setup, verdict, confidence, validation_passed FROM trade_decisions ORDER BY id DESC LIMIT 5')
   for r in c.fetchall():
       print(f'ID #{r[0]} | {r[1]} | {r[2]} | Setup: {r[3]} | Phán quyết: {r[4]} | Tin cậy: {r[5]*100:.0f}% | RiskGate: {bool(r[6])}')
   conn.close()
   "
   ```

2. **Xem chi tiết lập luận của Chủ tịch Hội đồng tại một lệnh cụ thể (Ví dụ ID #10):**
   ```powershell
   python -c "
   import sqlite3
   conn = sqlite3.connect('data/results.db')
   c = conn.cursor()
   c.execute('SELECT id, verdict, chair_reasoning FROM trade_decisions WHERE id=10')
   row = c.fetchone()
   print(f'ID #{row[0]} Phán quyết: {row[1]}\nLý do: {row[2]}')
   conn.close()
   "
   ```

---

## 8. XỬ LÝ SỰ CỐ THƯỜNG GẶP (TROUBLESHOOTING)

| Hiện tượng | Nguyên nhân | Cách khắc phục triệt để |
|---|---|---|
| `MT5 Terminal not connected: False` / `(-10003, "IPC initialize failed...")` | (1) MT5 chưa mở; (2) `.venv` nằm trong thư mục có nhãn `Low Mandatory Level` nên bị Windows chặn nối Named Pipe tới MT5; hoặc (3) đường dẫn MT5 khác mặc định `MetaTrader 5 EXNESS`. | Mở MT5 Exness trước; xóa `.\.venv` nếu bị gắn `Low Mandatory Level` để `scripts/` tự dùng `%LOCALAPPDATA%\TM-EA\.venv` (đã tự hỗ trợ `C:\Program Files\MetaTrader 5\terminal64.exe` và biến `MT5_TERMINAL_PATH`). |
| `OrderSend error 10027 (AutoTrading disabled)` | Chưa bật nút cho phép robot đặt lệnh trên MT5. | Trên thanh công cụ MT5, nhấn bật nút **`Algo Trading`** (biểu tượng chuyển sang màu xanh lá). |
| `Symbol 'XAUUSDm' not found` | Loại tài khoản của bạn dùng ký hiệu khác (ví dụ tài khoản Standard là `XAUUSD`, tài khoản Cent là `XAUUSDc`). | Truyền cờ `--symbol XAUUSD` tương ứng khi chạy lệnh: `python -m ai_trade.runner --symbol XAUUSD`. |
| `BLOCKED BY HARD RISKGATE: SPREAD_EXCEEDED` | Thị trường ban đêm hoặc lúc ra tin có spread dãn vượt ngưỡng 350 pts. | Đây là tính năng bảo vệ vốn tự động. Hệ thống sẽ tự giao dịch trở lại khi spread co hẹp bình thường. |
| `BLOCKED BY HARD RISKGATE: KILL_SWITCH_ACTIVE` | Đang tồn tại file cờ ngắt khẩn cấp `config/ai/KILL`. | Xóa file `config/ai/KILL` để mở lại hệ thống. |
| `ModuleNotFoundError: No module named 'fastmcp'` / `'MetaTrader5'` | Chưa kích hoạt `.venv` hoặc chưa cài đặt đầy đủ gói từ `requirements.txt`. | Kích hoạt `.\.venv\Scripts\Activate.ps1` và chạy `pip install -r ai_trade/requirements.txt`. |
| `No Python at '...Python311\python.exe'` | `.venv` trỏ tới phiên bản Python 3.11 đã bị gỡ hoặc di chuyển khỏi máy. | Xóa `.venv` cũ và tạo lại bằng Python 3.11–3.14 (`py -3.11 -m venv .venv`), sau đó cài lại `pip install -r ai_trade/requirements.txt`. |
| `Could not find a version that satisfies the requirement MetaTrader5` | Đang cài bằng Python 3.15+ (PyPI của `MetaTrader5` chỉ hỗ trợ `cp36`–`cp314`). | Cài đặt Python 3.11 hoặc 3.12 (64-bit) và tạo `.venv` mới theo [Mục 2.5](#25-cài-đặt-môi-trường-python--thư-viện-ban-đầu). |
| Lệnh kiểm thử báo lỗi import DLL `pywintypes` | Xung đột thư viện `pywin32` trên Windows. | Đã được khắc phục trong file `mt5_mcp_server.py` bằng việc ưu tiên import `fastmcp` thuần. |

---

## 9. CHECKLIST HÀNG NGÀY CHO TRADER (DAILY ROUTINE)

- [ ] **Đầu ngày (06:45 GMT / 13:45 VN)**: Bật MT5 Terminal, kiểm tra kết nối tài khoản.
- [ ] **Kiểm tra trạng thái**: Chạy lệnh kiểm tra nhanh `python -m ai_trade.runner --once --mode paper`.
- [ ] **Bật Runner**: Bật chế độ chạy nền `python -m ai_trade.runner --interval 30 --mode live --lot 0.01` trong suốt phiên London (07:00 – 10:00 GMT).
- [ ] **Cuối ngày**: Tra cứu `data/results.db` để kiểm tra các quyết định của AI và đối soát PnL với lịch sử lệnh trên MT5.
- [ ] **Khi có sự cố**: Dùng lệnh `python -m ai_trade.runner --kill` để ngắt khẩn cấp.

---

## 10. VÒNG LẶP TỰ TIẾN HÓA & TỐI ƯU HÓA THAM SỐ (PHASE 3 SELF-EVOLUTION ENGINE)

Hệ sinh thái TM-EA trang bị module tự tiến hóa `ai_trade/evolution/` giúp hệ thống liên tục tinh chỉnh các tham số thích nghi với chế độ thị trường mới mà không can thiệp vào các quy tắc an toàn cốt lõi.

### 10.1. Vùng đột biến an toàn (AI Mutation Zone)
Trong mã nguồn MQL5 (`MQL5/Experts/TM_GoldSweepScalper.mq5` & `TM_SessionBreakout.mq5`), chỉ các tham số nằm giữa hai thẻ sau mới được phép thay đổi:
```mql5
// >>> AI_MUTATION_ZONE_START: Parameters permitted for automated optimization
input int      InpAsianStartHour  = 0;
input int      InpAsianEndHour    = 6;
// ...
// <<< AI_MUTATION_ZONE_END
```
Toàn bộ logic tính Stop Loss, Max Lot, Cooldown và ngắt khẩn cấp nằm trong vùng `[FROZEN SAFETY CODE]` bị đóng băng vĩnh viễn, AI không thể sửa đổi.

### 10.2. Chạy chu kỳ tự tiến hóa bằng CLI
```powershell
# Chạy 3 chu kỳ tối ưu hóa mô phỏng (an toàn, không bật MT5 GUI)
python -m ai_trade.evolution.optimizer --cycles 3 --mock

# Chạy tối ưu hóa thực tế với MT5 Strategy Tester (Headless)
python -m ai_trade.evolution.optimizer --strategy TM_GoldSweepScalper --cycles 1

# Khôi phục (Rollback) về bộ tham số Champion ổn định gần nhất
python -m ai_trade.evolution.optimizer --rollback
```

### 10.3. Tiêu chí sàng lọc Walk-Forward & Monte Carlo
Một bộ tham số mới chỉ được thăng hạng làm Champion khi:
1. **Walk-Forward Analysis (4 cửa sổ x 2)**: Tỷ số hiệu suất Out-of-Sample (OOS) so với In-sample (IS) đạt `WFA Efficiency >= 0.50`.
2. **Monte Carlo 100 Runs**: Mức sụt giảm vốn ở phân vị 95% (`95th Drawdown`) <= 15.0% và rủi ro cháy tài khoản (`Risk of Ruin`) <= 1.0%.
3. **Cơ chế chống suy giảm (Degradation Shield)**: Nếu Profit Factor giảm > 10% so với Champion cũ, hệ thống tự động từ chối và Rollback.

---

## 11. BẢNG ĐIỀU KHIỂN HIỆU SUẤT, GIÁM SÁT WATCHDOG & QUẢN TRỊ DANH MỤC (PHASE 4)

### 11.1. Bảng điều khiển Đánh giá Go-Live (Performance Dashboard)
Trước khi nâng quy mô từ Demo Cent sang tài khoản vốn thật, hãy chạy lệnh thẩm định:
```powershell
python -m ai_trade.reporting.dashboard
```
Hệ thống sẽ đối soát toàn bộ lịch sử trong `data/results.db` và chấm điểm 5 Cổng Go-Live:
- **Gate 1**: Tối thiểu ≥ 50 giao dịch thực tế trên Demo Cent.
- **Gate 2**: Profit Factor (PF) ≥ 1.30.
- **Gate 3**: Maximum Equity Drawdown ≤ 12.0%.
- **Gate 4**: Zero Fatal Safety Violations (0 lần vi phạm SL/RiskGate).
- **Gate 5**: AI Filter Efficiency (Hội đồng lọc bỏ thành công > 10% tín hiệu nhiễu).

### 11.2. Quản trị Danh mục & Phân bổ Vốn (Portfolio Manager)
Module `ai_trade/core/portfolio.py` tự động kiểm soát danh mục:
- **Tỷ trọng mục tiêu**: 60% cho `TM_GoldSweepScalper` (Scalp phiên London) và 40% cho `TM_SessionBreakout` (Breakout phiên Á).
- **Trần rủi ro đồng thời (Aggregate Risk Cap)**: Tổng rủi ro của tất cả các vị thế đang mở trên tài khoản không vượt quá **20.0% Equity** (`MAX_AGGREGATE_PORTFOLIO_RISK_PCT = 20.0`, mặc định chặn mở lệnh ngược chiều `allow_hedging = False`).
- **Hệ số thăm dò Live (Live Probing Multiplier)**: Khi kích hoạt tài khoản thật (`--mode live`), hệ thống tự động nhân hệ số `0.25x` (rủi ro giảm còn 0.25%/lệnh) trong giai đoạn thăm dò ban đầu.

### 11.3. Giám sát Hệ thống (System Watchdog & Heartbeat)
Khi Trade Runner hoạt động, `SystemWatchdog` sẽ liên tục phát xung nhịp vào file `config/ai/heartbeat.json`:
- Cung cấp thông tin trạng thái (`RUNNING`, `CONNECTED`, `HALTED`), mã PID tiến trình, thời gian hoạt động liên tục (uptime) và thông số thị trường.
- Trader hoặc các dịch vụ giám sát bên ngoài (Zabbix, Prometheus, Telegram Bot) có thể đọc file JSON này để kích hoạt cảnh báo nếu heartbeat bị ngắt quá 60 giây.

---

## 12. BOT CHUYÊN BÀO SÀN `TM_Equilibrium`, CHUẨN TÀI KHOẢN & ĐÒN BẨY KHUYẾN NGHỊ

### 12.1. Tổng quan Kiến trúc `TM_Equilibrium`
`TM_Equilibrium` ([MQL5/Experts/TM_Equilibrium.mq5](file:///d:/Applications/TM-EA/MQL5/Experts/TM_Equilibrium.mq5)) là bot MQL5 thuần chạy theo tick (`OnTick`), tách biệt hoàn toàn với nhánh bot đánh xu hướng (`TM_SessionBreakout`, `TM_KimLa`, `TM_GoldSweepScalper`):
* **Đi lệnh 2 đầu (`DualEngine`):** Mở cặp `BUY + SELL` (mặc định `0.01` lot, hỗ trợ `InpAutoScaleLot = true` co giãn theo vốn), reseed phía trống theo tỷ trọng cân bằng, mở lưới theo `ATR(M5)` với trần `MaxOrdersPerSide = 4` và `LotMultiplier = 1.20x` (không Martingale `2x`).
* **Nâng SL tự động 3 nấc (`AutoSLRatchet`):** Stage 1 kéo hòa vốn + spread + buffer (`+$1.20` hoặc `0.8 * ATR`); Stage 2 & 3 trailing tăng tốc (tự nới biên `1.8x` khi phía đối diện đang có `>= 2` lệnh).
* **Cân lệnh chốt lãi (`OrderBalancer`):** Kết hợp Full Cycle Close (`cycleRealized + openFloating >= max(2.5, Balance * 0.04%)`), Realized-Pool Loser Trimming (dùng lãi đã chốt cắt sớm lệnh âm sâu nhất) và Pair Balancing `1v1`/`2v1` (ưu tiên `PositionCloseBy`).
* **Bảo vệ 3 tầng DD (`SafetyGuard`):** Tier 1 (`8%` ngừng nhồi lưới) → Tier 2 (`14%` khóa Hedge cân bằng `NetLot = 0`) → Tier 3 (`20%` đóng sạch lệnh & tạm nghỉ 24h).

### 12.2. Tự động nhận diện Broker 2 chữ số & 3 chữ số
Toàn bộ **9 bot MQL5** (thông qua `SymbolSpecs.mqh`, `Guards.mqh`, `RiskGuard.mqh`, `TrailingEngine.mqh`, `EntryEngine.mqh`, `EquilibriumTypes.mqh`) và **bot Python `ai_trade`** tự động nhận diện cả 2 loại broker:
* **Exness `XAUUSDm` (`Digits = 3`, `Point = 0.001`):** Hệ số quy đổi `1.0x` (`500 pts = $0.50`).
* **MT5 `MetaQuotes-Demo` `XAUUSD` (`Digits = 2`, `Point = 0.01`):** Hệ số quy đổi `0.1x` (`50 pts = $0.50`).

### 12.3. Yêu cầu Chế độ Tài khoản & Đòn bẩy Khuyến nghị
* **Chế độ tài khoản:** `TM_Equilibrium` **bắt buộc chạy trên tài khoản `Hedging`** (`RETAIL_HEDGING`). Bot sẽ tự từ chối khởi tạo nếu gắn vào tài khoản `Netting`.
* **Lưu ý Exness Demo vs Cent:** Exness không cấp Demo cho `Standard Cent`; để mô phỏng chuẩn **`$100` Cent (`10,000 USC`)**, tạo tài khoản **Exness Standard Demo (`Hedging`) với số dư `10,000 USD`** và chạy `0.01` lot.
* **Đòn bẩy ổn định khuyến nghị:**
  * **Exness (Cent `$50–$200` hoặc Standard):** Chọn **`1:2000`** (tối ưu cho `TM_Equilibrium` đánh lưới nhiều lệnh, `0.01` lot Vàng chỉ tốn `~$1.83` margin) hoặc **`1:1000`** (bot đơn lệnh). Tránh chọn `1:50–1:100` trên vốn nhỏ (dễ chạm sàn `Margin Level < 500%`) và tránh phụ thuộc `1:Unlimited` (Exness tự hạ về `1:200` trước tin mạnh và cuối tuần).
  * **MT5 `MetaQuotes-Demo`:** Chọn **`1:500`** với vốn `$5,000 – $10,000`.

---

## 13. CHẠY NHIỀU BOT & MỞ NHIỀU APP MT5 SONG SONG TRÊN MỘT MÁY

Tùy vào việc bạn chạy **nhiều bot trên cùng 1 tài khoản** hay **nhiều tài khoản khác nhau song song**, chọn 1 trong 2 cách sau:

### Cách 1: Chạy nhiều bot trên CÙNG 1 app MT5 (Nhẹ máy nhất — 1 tài khoản)
1. Mở nhiều tab biểu đồ cùng lúc trong 1 cửa sổ MT5 (ví dụ 4 tab `XAUUSDm`):
   * Tab 1 (`M5`): gắn `TM\TM_Equilibrium` (`InpMagicNumber = 888001`)
   * Tab 2 (`H1`): gắn `TM\TM_SessionBreakout` (`MagicNumber = 555001`)
   * Tab 3 (`M5`): gắn `TM\TM_GoldSweepScalper` (`MagicNumber = 777001`)
   * Tab 4 (`M5`): gắn `TM\TM_KimLa` (`InpMagicNumber = 20261113`)
2. **Quy tắc bắt buộc:** Nếu chạy **2 bản cùng một bot** (ví dụ chạy 2 chart `TM_Equilibrium` cho 2 cặp tiền hoặc 2 cấu hình khác nhau), **BẮT BUỘC đổi `MagicNumber` khác nhau** (ví dụ `888001` và `888002`) để mỗi bot chỉ quản lý đúng lệnh của mình.
3. Không tắt chart đang chạy bot; bật nút **Algo Trading** màu xanh lá trên thanh công cụ.

### Cách 2: Mở nhiều App MT5 chạy song song trên 1 máy (Dùng cho nhiều tài khoản)
Mặc định Windows chỉ cho mở 1 cửa sổ MT5 cho cùng 1 thư mục dữ liệu `AppData\Roaming\MetaQuotes\Terminal\...`. Để chạy 2–5 app MT5 độc lập (ví dụ 1 app đăng nhập **Exness Real Cent**, 1 app đăng nhập **Exness Demo**, 1 app đăng nhập **MetaQuotes-Demo**), dùng chế độ **`/portable`**:

1. **Tạo thư mục riêng cho từng app MT5:**
   * Copy toàn bộ thư mục cài đặt `C:\Program Files\MetaTrader 5` thành các thư mục tách biệt, ví dụ:
     * `D:\MT5_Instances\MT5_Exness_Cent\`
     * `D:\MT5_Instances\MT5_Exness_Demo\`
     * `D:\MT5_Instances\MT5_MetaQuotes_Demo\`
2. **Tạo Shortcut khởi chạy với tham số `/portable`:**
   * Chuột phải `terminal64.exe` trong mỗi thư mục → **Create shortcut** → chuột phải vào shortcut → **Properties** → mục **Target** thêm ` /portable` vào cuối dòng:
     ```text
     "D:\MT5_Instances\MT5_Exness_Cent\terminal64.exe" /portable
     ```
   * Với cờ `/portable`, mỗi app MT5 sẽ lưu riêng dữ liệu (`MQL5\`, `config\`, `bases\`) ngay bên trong thư mục của nó, không đụng chạm nhau và mở song song nhiều cửa sổ cùng lúc được.
3. **Đồng bộ toàn bộ 9 bot vào từng Instance:**
   * Copy 2 thư mục `Experts\TM\` và `Include\` (hoặc dùng `junction` bằng `mklink /J`) vào `<Thư_mục_MT5_Instance>\MQL5\`, sau đó đăng nhập từng tài khoản riêng biệt ở mỗi app MT5.
4. **Nếu chạy kèm bot Python (`ai_trade.runner`) — dùng instance riêng `D:\Trading\TM_AI_Trade\`:**
   * Mở `D:\Trading\TM_AI_Trade\Run_TM_AI_Trade.lnk` (giữ `/portable`), đăng nhập tài khoản riêng cho AI Trade và bật **Algo Trading** màu xanh lá (**không cần** gắn thêm EA MQL5 nào vào app này).
   * Tạo/mở file [`.env`](file:///d:/Applications/TM-EA/.env) (copy từ [`.env.example`](file:///d:/Applications/TM-EA/.env.example), đã được chặn trong `.gitignore`), điền API key của bạn (**không dán key vào chat**):
     * **FreeLLMAPI local (cổng `31415`):** `AI_PROVIDER=freellmapi` + `FREELLMAPI_API_KEY=<key>`
     * **Google Gemini API:** `AI_PROVIDER=google_ai` + `AI_MODEL=gemini-2.5-flash` + `GEMINI_API_KEY=<key>`
     * **Các provider khác (chuẩn `tm-platform`):** `openai`, `anthropic` (adapter `/v1/messages`), `deepseek`, `openrouter`, `groq`, `xai`, `mistral`, `ollama`, `lm_studio`, `vllm`...
   * Toàn bộ launcher [run_live.bat](file:///d:/Applications/TM-EA/scripts/run_live.bat), [run_live.cmd](file:///d:/Applications/TM-EA/scripts/run_live.cmd), [run_paper.bat](file:///d:/Applications/TM-EA/scripts/run_paper.bat), [run_paper.cmd](file:///d:/Applications/TM-EA/scripts/run_paper.cmd), [run_live.ps1](file:///d:/Applications/TM-EA/scripts/run_live.ps1), [run_paper.ps1](file:///d:/Applications/TM-EA/scripts/run_paper.ps1) và [run_dashboard.ps1](file:///d:/Applications/TM-EA/scripts/run_dashboard.ps1) đã **mặc định trỏ cứng vào `D:\Trading\TM_AI_Trade\terminal64.exe`** để không bao giờ bắt nhầm sang các app MT5 khác đang mở song song:
     ```powershell
     # Chạy trực tiếp với .env (mặc định dùng D:\Trading\TM_AI_Trade\terminal64.exe):
     .\scripts\run_live.bat
     # Tiết kiệm ~80% token (chỉ gọi 1 lượt Chủ tịch):
     .\scripts\run_live.ps1 -FastAI
     # Chạy lọc quy tắc tức thì không cần API key:
     .\scripts\run_paper.ps1 -NoAI
     # Đồng bộ & xem Dashboard theo đúng vốn/tiền tệ:
     .\scripts\run_dashboard.ps1 -InitialEquity 5000 -Currency USD
     ```
   * **Đồng bộ 9 bot MQL5 sau khi sửa code:** Chạy 1 lệnh [sync_trading_instances.ps1](file:///d:/Applications/TM-EA/scripts/sync_trading_instances.ps1) để tự compile `MetaEditor64` và đẩy `.ex5`/`.mq5` + `Include` sang cả MT5 chính lẫn toàn bộ `D:\Trading\TM_*`.
5. **Tối ưu RAM/CPU khi mở nhiều MT5:**
   * Trong từng MT5: `Tools → Options → Charts` → giảm `Max bars in chart` xuống `5000` (hoặc `10000`), ẩn các cặp tiền không giao dịch trong `Market Watch` (`Hide All` rồi chỉ bật `XAUUSDm` / `XAUUSD`), tắt âm thanh thông báo ở tab `Events`.
