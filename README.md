# 🏹 Bow Go — Bộ gõ tiếng Việt đa nền tảng

Một monorepo cho bộ gõ tiếng Việt (Telex/VNI) chạy trên **macOS, Windows, Android, iOS**.

Triết lý cốt lõi: **một engine, nhiều bộ gõ native.**

Logic gõ (bỏ dấu, đặt dấu đúng chính tả, gõ lại bỏ dấu, backspace) là phần khó &
giá trị nhất — nó được viết **một lần** thành core Rust (`packages/viet_core`) và mọi
bộ gõ native gọi nó qua C ABI. Phần "chặn phím toàn hệ thống" thì mỗi OS bắt buộc một
công nghệ native riêng (xem bảng bên dưới), nên mỗi nền tảng có một app native bọc
quanh cùng core đó.

---

## 🖼️ Giao diện (macOS)

App cài đặt, menu và các tiện ích dùng chung bộ giao diện **Guildhall** (sáng / tối
theo hệ thống): nền giấy ấm, bo góc, viền mảnh, màu nhấn xanh chanh.

| App Cài đặt (Flutter) | Cấu hình Trợ lý AI |
|---|---|
| ![Trang chính app Cài đặt](apps/settings_ui/docs/home.png) | ![Tab Trợ lý AI](apps/settings_ui/docs/tab-ai.png) |

| Trò chuyện với AI (nhiều lượt + lịch sử) | Kết quả thao tác AI |
|---|---|
| ![Cửa sổ chat AI](apps/macos_ime/docs/ai-chat.png) | ![Popup kết quả AI](apps/macos_ime/docs/ai-result.png) |

> Xem thêm ảnh & chi tiết trong README của từng app:
> [`apps/settings_ui`](apps/settings_ui/README.md) · [`apps/macos_ime`](apps/macos_ime/README.md).

---

## 📁 Cấu trúc dự án

Tổ chức theo Monorepo (giống `monorepo-remote`), Dart workspace cho phần Dart:

```
monorepo-key/
├── packages/
│   ├── viet_core/          # Core gõ Rust + C ABI — engine thật của bộ gõ macOS/Windows
│   └── viet_engine/        # Engine Dart (spec + UI Flutter) + BỘ CA TEST CHUẨN
├── apps/
│   ├── macos_ime/          # macOS — CGEvent tap (Swift) — ✅ chạy được
│   ├── windows_ime/        # Windows — TSF (C++) — 🟨 engine xong, TSF skeleton
│   ├── android_ime/        # Android — InputMethodService (Kotlin) — ⬜ chưa làm
│   ├── ios_keyboard/       # iOS — Keyboard Extension (Swift) — ⬜ chưa làm
│   └── settings_ui/        # Flutter — UI cài đặt (Telex/VNI…) — ✅ chạy được (macOS)
├── pubspec.yaml            # Dart workspace (resolution dùng chung)
└── README.md               # tài liệu này
```

> **Vì sao bộ gõ không viết toàn bộ bằng Flutter/Dart?**
> Một bộ gõ phải chen vào tầng nhập liệu của HĐH để bắt phím cho **mọi ứng dụng khác**.
> Flutter chỉ render trong cửa sổ app của nó nên không làm được việc này. Mỗi OS bắt
> buộc một công nghệ native:
>
> | Nền tảng | Công nghệ bắt buộc | Ngôn ngữ |
> |---|---|---|
> | macOS | CGEvent tap | Swift |
> | Windows | TSF / IMM32 | C++ |
> | Android | `InputMethodService` | Kotlin |
> | iOS | Keyboard Extension | Swift |
>
> Vì vậy Flutter ở đây làm **UI cài đặt** (`apps/settings_ui`), không phải bản thân bộ gõ.

---

## ⚡ Bắt đầu nhanh

Dự án Dart dùng **fvm** (Flutter version đã pin trong `.fvmrc`).

### 1. Engine (Dart) — chạy được mọi nền

```bash
fvm dart pub get                     # resolve workspace (từ thư mục gốc)
fvm dart test packages/viet_engine   # gồm bộ ca chuẩn dùng chung spec/typing_cases.tsv
```

### 2. App macOS (Swift) — bộ gõ thật trên máy

Cần Rust (`brew install rustup && rustup default stable`; rustup của Homebrew là keg-only,
muốn gọi `cargo` trực tiếp thì thêm `/opt/homebrew/opt/rustup/bin` vào PATH — các script
tự thêm). Engine Swift link tĩnh core Rust nên phải build core trước `swift test` (đổi core
thì chạy lại); `build-app.sh` tự build.

```bash
cd apps/macos_ime
bash scripts/build-core.sh       # cargo build core + buộc SwiftPM link lại khi core đổi
swift test                       # test engine + tầng App (chạy trên core Rust)
bash scripts/build-app.sh        # build core + app + ký -> "build/Bow Go.app"
open "build/Bow Go.app"
```

Lần đầu cần cấp **Accessibility** + **Input Monitoring** trong System Settings cho
mục **Bow Go**, rồi mở lại app. Phím tắt **⌃⌥ Space** bật/tắt nhanh.
Chi tiết: [apps/macos_ime/README.md](apps/macos_ime/README.md).

### 3. UI cài đặt (Flutter)

```bash
cd apps/settings_ui
fvm flutter run -d macos          # mở app cài đặt
```

Chọn Telex/VNI, kiểu đặt dấu (hiện đại/cũ), bật/tắt, gõ thử ngay trong app. Mọi
thay đổi **auto-save** ra file JSON dùng chung; bộ gõ Swift đọc & áp **ngay lập tức**
(không cần khởi động lại). Xem mục "Đường dây UI ↔ bộ gõ" bên dưới.

---

## 🧠 Engine chung & "bộ ca test chuẩn"

Engine gõ của bộ gõ native là **core Rust** [`packages/viet_core`](packages/viet_core)
(C ABI: [`include/viet_core.h`](packages/viet_core/include/viet_core.h)). Lớp `VietEngine`
của Swift (macOS) và C++ (Windows) chỉ bọc quanh core này; Android/iOS sẽ gọi đúng
core đó. Engine Dart `packages/viet_engine` giữ vai spec + phục vụ UI Flutter.

Hành vi gõ được khoá bằng **một bộ ca test chung**:
[`packages/viet_engine/spec/typing_cases.tsv`](packages/viet_engine/spec/typing_cases.tsv)
(vd `tieengs → tiếng`, `hoaf → hoà`, `quys → quý`). Core Rust (`cargo test`), engine Dart
và hai lớp bọc Swift/C++ cùng nạp file này; CI (`engine-parity.yml`, `windows-ime.yml`)
đỏ nếu một bản lệch. Thêm ca cho luật gõ thì thêm vào file đó.

Vì sao chọn core Rust: [docs/adr/0002-engine-core-rust.md](docs/adr/0002-engine-core-rust.md).

Tính năng engine đã có:
- Telex + VNI: dấu thanh, mũ, móc, trăng, đ
- Đặt dấu chuẩn chính tả: modern (hoà, quý) + old (hòa, qúy)
- Cụm "ươ" (nướng, được)
- Gõ lại để bỏ/đổi dấu (hoaff→hoaf, hoafs→hoá)
- Kéo dài nguyên âm đúng chu kỳ mũ (aaaa→aaa, chòiiii)
- Backspace bằng cách dựng lại (replay) từ buffer phím thô
- **Gõ tắt / Macro**: `vn`→Việt Nam; nội dung tĩnh + động (ngày/giờ/đếm/ngẫu nhiên)
- **Công cụ chuyển mã**: bỏ dấu, hoa/thường (4 kiểu), NFC↔NFD, TCVN3/VNI-Windows
- **Tự khôi phục tiếng Anh** (heuristic, không từ điển): từ biến dạng & không hợp
  lệ tiếng Việt → trả phím thô (vd "terminäl"→"terminal"). Phím gõ đúp để bỏ dấu không bị
  trả lại ("wworrk" giữ "work"); ca chuẩn ở `packages/viet_engine/spec/restore_cases.tsv`
- **Tự sửa lỗi gõ nhanh**: khi chốt từ, dời dấu thanh đặt sai vị trí + tra từ điển
  tĩnh lỗi phổ biến (vd "giừo"→"giờ", "nhièu"→"nhiều"). Tắt mặc định.
- **Kiểm tra chính tả** tiếng Việt theo luật âm tiết (gạch chân từ sai)
- **Gõ tắt emoji**: gõ `:cry:` → 😢, `:fire:` → 🔥, `:vn:` → 🇻🇳 (bung khi gõ dấu `:`
  đóng). Tái dùng bảng `EmojiShortcodes` + máy trạng thái test được. Tắt mặc định.

---

## 🗺️ Lộ trình

| Phần | Công nghệ | Trạng thái |
|---|---|---|
| Engine gõ | Rust (`viet_core`) + spec Dart (`viet_engine`) | ✅ Bộ ca chung xanh trên Rust, Dart, Swift, C++ |
| macOS IME | Swift + CGEvent tap (bọc core Rust) | ✅ Chạy được |
| Windows IME | C++ + TSF (bọc core Rust) | 🟨 Engine xong; TSF text service mới ở skeleton |
| Android IME | Kotlin + InputMethodService | ⬜ Chưa làm |
| iOS keyboard | Swift + Keyboard Extension | ⬜ Chưa làm |
| UI cài đặt | Flutter (`settings_ui`) | ✅ Chạy được (macOS) |

Hướng mở rộng engine: kiểm tra âm tiết hợp lệ (auto-restore tiếng Anh), bảng mã ngoài
Unicode (TCVN3/VNI-Windows), Smart Switch nhớ bật/tắt theo app.

### 🔌 Đường dây UI ↔ bộ gõ

App UI Flutter và bộ gõ Swift **không gọi nhau trực tiếp** — chúng dùng chung một
file JSON làm "hợp đồng":

```
~/Library/Application Support/BowGo/settings.json
{
  "enabled": true, "method": "telex", "toneStyle": "modern",
  "hotkeyKeyCode": 49, "hotkeyModifiers": ["control","option"],
  "toggleHotkey": "⌃⌥ Space",
  "smartSwitch": false, "perApp": { "com.apple.Terminal": false },

  "autoRestoreEnglish": false,
  "autoCorrect": false,
  "macroEnabled": true,
  "macros": [
    { "keyword": "vn", "content": "Việt Nam" },
    { "keyword": "email", "content": "ban@example.com" },
    { "keyword": "td", "content": "dd/MM/yyyy", "type": "date" }
  ],

  "emojiShortcutsEnabled": false,
  "textTransformEnabled": true,
  "textTransformHotkeyKeyCode": 17, "textTransformHotkeyModifiers": ["control","shift"],
  "symbolPickerEnabled": true,
  "symbolPickerHotkeyKeyCode": 40, "symbolPickerHotkeyModifiers": ["control","shift"],
  "undoExpansionEnabled": true,
  "stickerPickerEnabled": true,
  "stickerPickerHotkeyKeyCode": 38, "stickerPickerHotkeyModifiers": ["control","shift"]
}
```

- **`macros`** — gõ tắt: gõ `keyword` (phím thô ASCII) + space/return/tab → thay bằng
  `content`. `type`: `staticText` (mặc định) · `date` · `time` · `dateTime` · `random`
  (content = "a, b, c") · `counter` (content = tiền tố) · `clipboard` (dán nội dung đang
  copy) · `calc` (content là biểu thức, vd "150000*3" → "450000"). Tắt bằng `macroEnabled:false`.
  Chọn loại ngay trong UI (dialog Thêm/Sửa gõ tắt).
- **`autoRestoreEnglish`** — bật để từ bị biến dạng & không hợp lệ tiếng Việt tự trả về
  phím thô khi chốt từ (heuristic theo luật âm tiết, không cần từ điển).
- **`autoCorrect`** — bật để tự sửa lỗi gõ nhanh khi chốt từ: dời dấu thanh đặt sai vị
  trí + tra từ điển tĩnh các lỗi phổ biến ("giừo"→"giờ", "đừơng"→"đường"). Thêm từ vào
  `AutoCorrectDictionary.words` (từ đúng → tự sinh biến thể-lỗi) hoặc `overrides` (cặp
  lỗi→đúng thủ công) để mở rộng. Có test bất-biến-an-toàn: vế sai KHÔNG được là từ đúng.
  Mặc định tắt.
- **`emojiShortcutsEnabled`** — bật để gõ emoji bằng shortcode kiểu Slack: `:cry:`→😢,
  bung khi gõ dấu `:` đóng. Bảng ở `EmojiShortcodes.table` (có cả TỪ KHOÁ TIẾNG VIỆT
  không dấu: `:khoc:`→😢, `:cuoi:`→😄, `:tim:`→❤️, `:lua:`→🔥). Mặc định tắt.
- **`textTransformEnabled` + `textTransformHotkey…`** — biến đổi văn bản ĐÃ BÔI ĐEN
  (bỏ dấu / IN HOA / thường / Hoa đầu câu / chuyển mã TCVN3·VNI / **Tính** biểu thức
  "5*3+2"→"17" / **Đọc số thành chữ** "123"→"một trăm hai mươi ba" / **định dạng số**
  "1500000"↔"1.500.000" / **Dọn khoảng trắng** gộp space+trim+gộp dòng trống). Phím tắt
  (mặc định ⌃⇧T) mở popup chọn thao tác tại con trỏ; hoặc menu bar → Tính năng. Đọc/ghi
  vùng chọn qua Accessibility, fallback ⌘C→⌘V có khôi phục clipboard. Logic
  `NumberToWords` + `NumberGrouping` + `WhitespaceNormalizer` có test.
- **`countSelectionEnabled` + `countSelectionHotkey…`** — đếm từ/ký tự/dòng vùng ĐÃ BÔI
  ĐEN, hiện toast (vd "12 TỪ · 58 KÝ TỰ · 2 DÒNG"). Phím tắt (mặc định ⌃⇧C) hoặc menu
  bar → Tính năng. CHỈ đọc (AX, fallback ⌘C khôi phục clipboard). Logic `TextStats` có test.
- **Sao lưu / khôi phục cấu hình** (UI, tab Sửa lỗi) — xuất TOÀN BỘ `settings.json` ra
  1 file JSON (bọc `_type: bowgo.settings`, bỏ `perApp` vì riêng máy) rồi nhập lại khi
  đổi máy / cài lại. Round-trip `toJson`↔`fromJson` được test bảo vệ.
- **Thống kê gõ** (UI, tab Thống kê) — đếm cục bộ: số phím, số từ tiếng Việt, phím tiết
  kiệm nhờ gõ tắt/emoji, chuỗi ngày (streak), tỉ lệ Việt/Anh. Bộ gõ đếm trong bộ nhớ,
  flush ra `stats.json` RIÊNG (cùng thư mục settings.json) mỗi ~5s; UI đọc & hiển thị.
  KHÔNG lưu nội dung, KHÔNG gửi đi đâu. Logic `TypingStats` (streak) có test.
- **Bảng gõ nhanh ký tự & emoji** (`symbolPicker…`) — phím tắt (mặc định ⌃⇧K) hoặc menu
  bar mở overlay chọn ký tự đặc biệt (→ ✓ ★ ₫…) & emoji, chèn vào ô đang gõ
  qua clipboard + ⌘V. Dữ liệu `SymbolCatalog` (emoji chung nguồn với gõ tắt). Bật mặc định.
- **Hoàn tác khi bung** (`undoExpansionEnabled`) — ngay sau khi macro/emoji/tự-sửa/tự-
  khôi-phục-Anh bung, nhấn Backspace lập tức để khôi phục chuỗi GỐC (vd "vn " ←
  "Việt Nam ", ":cry:" ← 😢). Chỉ đúng 1 nhịp; phím khác huỷ. Logic `ExpansionUndo`
  (thuần, test). Bật mặc định.
- **Bảng dán sticker** (`stickerPicker…`) — phím tắt (mặc định ⌃⇧J) hoặc menu bar mở
  overlay chọn EMOJI ẢNH (bộ 18 PNG 256×256 ở `assets/emojis`), click → dán ẢNH (thu
  ~72px) vào tin nhắn/ghi chú qua clipboard hình ảnh + ⌘V. Khác bảng ⌃⇧K (chèn text
  Unicode). Ảnh copy vào bundle `Resources/emojis/` lúc build. `StickerCatalog` có test
  (mỗi slug khớp file thật). Bật mặc định.
- **Gần đây (MRU) cho bảng picker** — cả bảng sticker (⌃⇧J) lẫn bảng ký tự/emoji (⌃⇧K)
  nhớ mục hay dùng, hiện hàng "Gần đây" ở đầu. Logic `RecentItems` (thuần, test); lưu
  qua `UserDefaults` (riêng máy, KHÔNG đụng settings.json/stats.json). Không cần cấu hình.
- **Trợ lý AI** (`aiEnabled` + `aiHotkey…` + `aiProvider`/`aiClaudeModel`/`aiOpenAIModel`) —
  bôi đen chữ ở app bất kỳ → phím tắt (mặc định ⌃⇧G) hoặc menu bar → Tính năng → chọn
  thao tác: **Dịch Anh↔Việt · Tóm tắt/giải thích** (kể cả phân tích chat Slack tiếng
  Anh) **· Sửa ngữ pháp/viết lại · Hỏi tự do**. Hỗ trợ CẢ Claude (Anthropic) LẪN OpenAI —
  người dùng chọn hãng + model ở Cài đặt. Kết quả hiện trong POPUP có nút Copy,
  KHÔNG ghi đè văn bản gốc. Logic dựng request/parse thuần ở `AIClient`/`AIProvider`/
  `AIOperation` (VietEngine, có test — 16 case); gọi mạng qua `URLSession` ở
  `AIAssistantService`; popup `AIResultWindow`. **API key lưu Keychain của bộ gõ** (qua
  menu bar → "Nhập API key…"), KHÔNG ghi vào settings.json — hai app ký ad-hoc khác
  bundle không chia sẻ được Keychain nên UI Flutter chỉ chọn hãng/model/phím tắt. Mặc
  định TẮT. Riêng tư: văn bản bôi đen được GỬI tới máy chủ hãng AI đã chọn.

- **Flutter GHI** (auto-save mỗi khi đổi cài đặt) — `settings_ui/lib/src/models/settings.dart`.
- **Swift ĐỌC + watch file** (`DispatchSource`) → áp ngay không cần restart — `macos_ime/App/SettingsStore.swift`.
- **Phím tắt tuỳ biến**: UI "thu" tổ hợp phím → ghi `hotkeyKeyCode` (mã phím macOS) +
  `hotkeyModifiers`; Swift so khớp CHÍNH XÁC tập modifier. `toggleHotkey` chỉ là chuỗi hiển thị.
- **Smart Switch**: bật `smartSwitch` để bộ gõ tự nhớ bật/tắt theo từng app vào `perApp`
  (bundleId → enabled). Swift theo dõi app focus (`NSWorkspace`) và tự khôi phục. UI giữ
  nguyên `perApp` khi ghi để không xoá bộ nhớ.
- Phím tắt (hoặc menu bar) bật/tắt cũng **ghi ngược** `enabled` vào file để UI đồng bộ.
- Các khoá JSON phải KHỚP hai bên; đổi tên một bên phải đổi bên kia.

> **Core dùng chung:** 4 nền tảng dùng *chung một* engine biên dịch — core Rust
> `packages/viet_core` gọi qua FFI (C ABI), không port lại logic sang từng ngôn ngữ.
> Engine Dart đóng vai spec + phục vụ UI Flutter. Xem [ADR 0002](docs/adr/0002-engine-core-rust.md).
