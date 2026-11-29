# Poker Trainer VN (macOS)

Ứng dụng macOS native viết bằng SwiftUI để luyện tập No-Limit Texas Hold'em theo đúng thể thức bàn cash tại Việt Nam:

- **Blinds**: `SB = $5` (100₫) · `BB = $10` (200₫)
- **Buy-in**: `1 Buy-in = 1,000 chip ($1,000) = 20,000 VND (20k)` (`$1 = 20₫`)
- **Bàn Full-Ring**: Chuyển đổi linh hoạt **8, 9, hoặc 10 người** (`UTG`, `UTG+1`, `UTG+2`, `MP`, `LJ`, `HJ`, `CO`, `BTN`, `SB`, `BB`)
- **Trợ Lý AI Poker từng bước**:
  - Hướng dẫn 5 bước chi tiết tại mỗi lượt đánh (Vị trí/SPR, Mặt bài & Outs, Equity vs Range & Pot Odds, Đọc đối thủ, Khuyến nghị & Bảng so sánh EV theo BB và VND)
  - Chấm điểm từng quyết định (`Chuẩn GTO` → `Mất EV nặng`) và phát hiện điểm yếu (`Leak Finder`)
  - Tích hợp trực tiếp **Orca Gemini (`gemini-4-neon-high` qua `agy` CLI)** để phân tích sâu & hỏi đáp tự do, đồng thời chạy mượt offline
  - Bảng Range 13×13 Full-Ring, Lịch sử ván bài, Chốt Sổ Tiền Mặt (VND), và 6 chế độ Drill luyện tập
- **Bot thông minh đa phong cách**: 6 tính cách (`GTO Shark`, `TAG`, `LAG`, `Calling Station`, `Nit`, `Tricky`) tính Equity Monte Carlo theo range trọng số, SPR, MDF, blocker bluff và thích nghi theo HUD người chơi.

## Cách chạy & kiểm thử

Yêu cầu macOS 14+ với Swift 6+ / Command Line Tools:

```bash
cd poker-trainer-macos

# Chạy toàn bộ unit tests & mô phỏng 200+ ván full-ring
make test

# Build & đóng gói PokerTrainer.app (tạo AppIcon.icns + codesign)
make app

# Build và mở thẳng ứng dụng
make run
```
