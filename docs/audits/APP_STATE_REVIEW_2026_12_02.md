# TM-EA — Rà soát Toàn bộ Ứng dụng & Trạng thái Hiện tại

**Ngày rà soát:** 2026-12-02
**Phạm vi:** toàn bộ `D:\Applications\TM-EA` (MQL5 EAs, `ai_trade`, cấu hình, báo cáo, tài liệu)
**Phương pháp:** đọc source + đối chiếu trực tiếp `data/results.db` và các manifest trong `reports/`.
**Nguyên tắc:** chỉ ghi `PASS` khi có bằng chứng chạy thật. Không hiệu chỉnh tham số để làm đẹp số liệu.

---

## 0. KẾT LUẬN ĐIỀU HÀNH (TL;DR)

1. **Hạ tầng và kỷ luật báo cáo: tốt.** Có phân tầng tài liệu, preset, manifest, log skip, kill-switch. Đây là điểm mạnh thật.
2. **Edge giao dịch: mỏng và chưa ổn định.** EA tốt nhất (`TM_SessionBreakout`) chỉ đạt PF 1.527 trên bản đã fix (1.666 trên bản trước fix), năm walk-forward yếu nhất chỉ 1.033. `TM_GoldSweepScalper` dương 1 năm nhờ nửa đầu kỳ; quý gần nhất trong chính kỳ đó là âm.
3. **Báo cáo "Forward Demo" đang sai bản chất bằng chứng.** 105 lệnh được quy cho hệ AI nhưng **94/105 lệnh xảy ra TRƯỚC ngày AI runner ghi quyết định đầu tiên**, và **toàn bộ 105 lệnh có `decision_id = 0`** → không lệnh nào truy vết được về một quyết định của AI. Đây là vấn đề nghiêm trọng nhất của đợt rà soát.
4. **Hệ AI đang chạy live trên tài khoản trial với lỗi ghi nhận dữ liệu.** `direction` trong bảng quyết định được suy ra từ *verdict* chứ không phải từ tín hiệu, nên 128/200 bản ghi gần nhất có SL/TP mâu thuẫn với hướng lệnh.
5. **Không có bằng chứng nào cho "bào vốn nhanh".** Mọi nỗ lực tăng tần suất đều làm PF giảm. Kết luận cũ vẫn đúng.

---

## 1. CÁI GÌ ĐANG CHẠY NGAY LÚC RÀ SOÁT

| Thành phần | Trạng thái | Bằng chứng |
|---|---|---|
| `terminal64.exe` (MT5 Exness) | Đang chạy | PID 888, start 2026-12-02 07:58 |
| AI runner `--mode live` | **Đang chạy** | PID 33984, cmd `python -m ai_trade.runner --mode live --symbol XAUUSDm --lot 0.01 --interval 30` |
| MT5 MCP bridge | Đang chạy | PID 33100 |
| Watchdog heartbeat | `RUNNING`, uptime 13,128s, mode `live` | `config/ai/heartbeat.json` (04:37 UTC) |
| Kill-switch | **Không kích hoạt** | cả `config/ai/KILL` và `config/KILL` đều không tồn tại |
| Quyết định AI gần nhất | 2026-12-02 04:15 UTC | `trade_decisions.id = 1030` |

→ Hệ thống đang **gửi lệnh thật lên tài khoản trial**, không phải paper mode.

---

## 2. DANH MỤC EA & CHẤT LƯỢNG BẰNG CHỨNG

| EA | Vai trò | Kết quả tốt nhất có bằng chứng | Trạng thái |
|---|---|---|---|
| `TM_SessionBreakout` | P0 | 3Y real-tick: **PF 1.666 / DD 7.94%** (2026-11-16, 111 lệnh). Bản v4.4 đã fix: **PF 1.527 / DD 10.20%** (2026-11-19, 103 lệnh) | **PASS có điều kiện** |
| `TM_GoldSweepScalper` | P1 | 1Y real-tick: **PF 1.069 / DD 7.395%**, 158 lệnh, +$177.68 | **PASS yếu** |
| `TM_TrendFollowerScalper` | Bỏ | 6/6 vòng OOS âm (PF 0.12–0.60) | **FAIL** |
| `TM_Wonderwhales` | Bỏ | 3Y PF 0.942; trail/BE vẫn < 1, DD 24–80% | **FAIL** |
| `TM_ScopeTB` | Bỏ | PF ~1.0, DD ~30% | **FAIL** |
| `TM_MeanRevert` | Bỏ | PF 0.648–0.855, DD 54–98% | **FAIL** |
| `TM_SweepReversal` | Bỏ | PF 0.845–0.895, DD 49–91% | **FAIL** |
| `TM_KimLa` | Chưa kiểm định | Có source + 4 preset, **không có report nào** | **NOT RUN** |
| `TM_Indicator 2` | P3, chưa làm | — | **NOT RUN (cố ý)** |

### 2.1 Walk-forward của SB (điểm yếu bị che bởi con số 3/3)

| Năm | PF | DD | Nhận xét |
|---|---|---|---|
| W1 | **1.033** | 10.76% | gần như hòa vốn |
| W2 | 2.692 | 6.11% | tốt |
| W3 | 1.503 | 9.41% | khá |

"3/3 năm dương" là đúng về mặt số học, nhưng **năm 1 chỉ 1.033** — chỉ cần trượt nhẹ là thành âm. Không nên trình bày như một edge bền vững.

### 2.2 GSS: lợi nhuận 1 năm đến từ nửa đầu kỳ

| Kỳ | Version | PF | Net |
|---|---|---|---|
| 2025.08–2026.07 (1Y) | v1.2 | 1.069 | +$177.68 |
| 2026.05–2026.07 (3M) | v1.1 | **0.650** | −$282.44 |
| 2026.05–2026.07 (3M) | v1.0 | **0.448** | −$329.00 |

Quý cuối của chính kỳ 1 năm là **âm** ở cả hai bản v1.0/v1.1. **Chưa có run 3 tháng nào cho v1.2** (bản đang ship), nên hiệu suất quý gần nhất của cấu hình đang dùng là **chưa được kiểm chứng**, không phải "đã xác nhận dương".

---

## 3. AI TRADE ORCHESTRATOR — KIỂM TRA BẰNG CHỨNG FORWARD DEMO

### 3.1 Số liệu thô từ `data/results.db`

| Bảng | Số dòng | Ghi chú |
|---|---|---|
| `trade_decisions` | 1,030 | 2026-11-20 → 2026-12-02 |
| `trade_outcomes` | 105 | 2026-10-29 → 2026-11-24 |

Tổng hợp outcome: 69 thắng / 36 thua, **net −$98.96**, PF **0.737**, DD 3.48%, balance cuối $4,901.04.

### 3.2 Phát hiện 1 — Outcome không thuộc về AI (nghiêm trọng)

- Quyết định AI đầu tiên: **2026-11-20 00:28 UTC**.
- Outcome sớm nhất: **2026-10-29**; 99/105 lệnh đóng trước 2026-11-20.
- **Toàn bộ 105 outcome có `decision_id = 0`** → không có liên kết nào tới `trade_decisions`.
- Chỉ **11 outcome** rơi vào cửa sổ runner hoạt động (11-20: 5, 11-23: 3, 11-24: 3).

→ Báo cáo `reports/forward/FORWARD_DEMO_RESULTS.md` gán 105 lệnh của **tài khoản** cho **hệ AI**, trong khi phần lớn là lịch sử giao dịch khác (tay/EA khác) có sẵn trên tài khoản. Con số 65.7% win rate và PF 0.74 mô tả tài khoản, **không mô tả AI**.

### 3.3 Phát hiện 2 — `direction` bị suy ra từ verdict

`ai_trade/storage/db.py`, `record_decision`:

```python
1 if "BUY" in decision.verdict.value else -1,
```

- HOLD, UNDERWEIGHT, SELL đều bị ghi thành `-1`.
- Kiểm tra 200 bản ghi gần nhất: **72 nhất quán / 128 mâu thuẫn** với SL/TP.
- Ví dụ: entry 3595.86, SL 3587.125 (dưới), TP 3622.065 (trên) = cấu trúc **BUY**, nhưng `direction = -1`.

Hệ quả: bảng audit không dùng được để phân tích hiệu suất theo hướng, và mọi vòng "self-evolution" đọc từ bảng này sẽ học sai.

### 3.4 Phát hiện 3 — `r_multiple` là hằng số

`trade_outcomes.r_multiple = 1.0` cho **cả 69 lệnh WIN và 36 lệnh LOSS**. Trường này vô nghĩa; không thể dùng để tính R thực tế.

### 3.5 Phát hiện 4 — Hội đồng gần như luôn trả SELL

| verdict | số lần |
|---|---|
| SELL | 972 |
| BUY | 33 |
| HOLD | 24 |

Trong khi runner **thực thi theo `signal.direction`**, không theo verdict. Nghĩa là hội đồng có thể nói SELL trên một tín hiệu BUY và lệnh vẫn được mở BUY. "Multi-agent committee" hiện **không có quyền phủ quyết thực chất** đối với hướng lệnh — nó chỉ tốn chi phí API.

### 3.6 Phát hiện 5 — Tần suất gọi hội đồng bất thường

| Ngày | Số quyết định |
|---|---|
| 2026-11-23 | **756** |
| 2026-11-20 | 196 |
| các ngày khác | 6–26 |

756 quyết định/ngày ≈ 1 quyết định mỗi 2 phút, mỗi quyết định gọi 7 lượt LLM (3 specialist + 2 debate + 2 rebuttal + chair). Đây là **chi phí thật** và cho thấy dedup theo nến chỉ chặn được việc mở lệnh, không chặn việc gọi hội đồng.

### 3.7 Phát hiện 6 — Báo cáo forward đã cũ

Báo cáo ghi "Tổng số quyết định AI: 28" trong khi DB đã có 1,030. Báo cáo không được cập nhật sau 2026-11-24.

---

## 4. LỆCH TÀI LIỆU (DOC DRIFT)

| Nơi | Ghi | Thực tế |
|---|---|---|
| `README.md:9,40` | MASTER là **v5.0** | MASTER tự khai **v5.2** |
| `docs/MASTER.md:10` | **v5.2**, "14/14 unit tests" | CHANGELOG mới nhất **v5.3**; pytest thực tế **15 passed** |
| `docs/MASTER.md` | SB "đang cứu", GSS là tương lai | GSS đã là P1 core, SB đã xong |
| `config/sets/.../TM_SB_..._v1_0.set` | "PF 1.666, DD 7.9%" | Bản v4.4 đã fix: **PF 1.527, DD 10.20%** |
| `README.md:91` | SB "Win Rate 38%" | Manifest 3Y: **25.24%** |
| `tests/VALIDATION_RESULTS.md` | Ngày 2026-11-12, "không có MT5", toàn bộ P2 `NOT RUN`, BUG-003 mở | Đã có nhiều run real-tick PASS sau đó; registry chưa cập nhật |

Ngoài ra:
- `reports/backtests/_sb`, `_gss`, `_template` là thư mục rỗng còn sót.
- `config/ini/` chứa ~40 file `.ini` của EA bên thứ ba (Wonderwhales, InfiniteRunner, DCA, Grid…) lẫn với ini của dự án.
- `config/sets/TM_KimLa/` có 4 preset nhưng không có report tương ứng.

---

## 5. RỦI RO ĐANG MỞ

| # | Rủi ro | Mức |
|---|---|---|
| R1 | Báo cáo forward quy sai lệnh cho AI → quyết định go-live dựa trên bằng chứng giả | **Cao** |
| R2 | Runner live đang chạy trong khi bảng audit sai hướng lệnh | **Cao** |
| R3 | Hội đồng không có quyền phủ quyết hướng lệnh, nhưng chi phí API thật | Trung bình |
| R4 | GSS quý gần nhất âm, chưa có kiểm chứng cho v1.2 | **Cao** |
| R5 | SB năm W1 chỉ 1.033 — edge mỏng, dễ thành âm khi spread/commission thật | Trung bình |
| R6 | Commission = 0 trong mọi backtest; BUG-004 (news filter không hoạt động trong tester) | Trung bình |
| R7 | Tài liệu vận hành (MASTER) lệch 1 version và mô tả sai giai đoạn | Thấp |

---

## 6. VIỆC NÊN LÀM TIẾP (theo thứ tự)

1. **Sửa cách ghi audit** (`db.py`): lấy `direction` từ `signal.direction`; truyền `decision_id` thật vào `record_outcome`; tính `r_multiple` từ giá. Đây là điều kiện để mọi phân tích sau này có nghĩa.
2. **Đính chính báo cáo forward**: tách "lệnh của tài khoản" khỏi "lệnh do AI mở"; chỉ tính các lệnh có `decision_id` khớp.
3. **Chặn gọi hội đồng theo nến** (dedup trước khi gọi LLM, không chỉ trước khi mở lệnh).
4. **Quyết định rõ vai trò hội đồng**: hoặc verdict phải khớp hướng tín hiệu (nếu lệch → HOLD), hoặc bỏ hẳn để tiết kiệm chi phí.
5. **Chạy GSS v1.2 cho 3 tháng gần nhất** để xác nhận hoặc bác bỏ suy giảm edge.
6. **Đồng bộ tài liệu**: MASTER → v5.3, sửa README, cập nhật `VALIDATION_RESULTS.md`, sửa comment preset SB.
7. Dọn thư mục rỗng và tách `.ini` bên thứ ba ra khỏi `config/ini/`.

---

## 7. NHỮNG GÌ KHÔNG KẾT LUẬN ĐƯỢC TỪ ĐỢT RÀ SOÁT NÀY

- Không xác minh được số dư/equity hiện tại của tài khoản trial: `mt5.initialize()` trả `-10003 IPC initialize failed, Pipe server didn't answer in 60 sec` khi runner đang giữ kết nối. Cần tắt runner hoặc mở terminal riêng để xác nhận.
- Không đánh giá được chất lượng code MQL5 của `TM_KimLa` (chưa build/chưa chạy).
- Không có bằng chứng nào cho thấy bất kỳ chiến lược nào đạt PF ≥ 1.3 với DD < 20% **ngoài** SB.
