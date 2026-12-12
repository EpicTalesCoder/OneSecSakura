# one sec × Bếp Mèo Sakura (`OneSecSakura`)

**Vietnamese / Tiếng Việt** & **English** — Phiên bản tái dựng 1:1 ứng dụng **one sec 6.1.6** bằng SwiftUI/iOS 16+ kết hợp nhận diện thương hiệu **Bếp Mèo Sakura (Sakura Cat Focus)** và hỗ trợ song ngữ **Tiếng Việt + English**.

> **Open Access / Mở khóa toàn bộ — Không quảng cáo, không Pro Paywall**: Toàn bộ tính năng, không giới hạn số ứng dụng mục tiêu, toàn bộ 27 bài tập can thiệp (intervention exercises), mọi chế độ chặn (kể cả Strict Mode), và toàn bộ biểu tượng thay thế (alternate app icons) đều được mở khóa sẵn mặc định — **không quảng cáo (no ads)** và **không yêu cầu mua gói Pro / IAP**.

---

## 1. Giới thiệu & Thiết kế Biểu tượng (Icon Design — Sakura Cat Focus × one sec)

- **Biểu tượng mặc định (`AppIcon` — `SakuraCatFocus`)**:
  - Chú mèo tập trung **Mèo Sakura** giữa khung cảnh hoa anh đào (`#E55C8A` Sakura Pink), kết hợp huy hiệu vòng tròn đứt đoạn đặc trưng của **one sec** (`#52D6EB` OneSec Cyan) trên nền đá xám đậm (`#242933`) với viền hồng anh đào ở góc dưới bên phải.
  - Hỗ trợ đầy đủ chế độ **Default**, **Dark**, và **Tinted** (iOS 18+) tại `OneSecSakura/Resources/Assets.xcassets/AppIcon.appiconset/`.
- **Các biểu tượng thay thế (`CFBundleAlternateIcons`)**:
  - `AppIconSakuraEmblem`: Mèo Sakura với huy chương ánh sáng xanh-hồng ở trung tâm.
  - `AppIconSakuraNight`: Phiên bản đêm hoa anh đào tím chàm dịu mắt.
  - `AppIconOneSecClassic`: Biểu tượng one sec cổ điển.
- **Bảng màu thương hiệu**:
  - **Light Accent (Sakura Pink)**: `#E55C8A`
  - **Dark Accent (OneSec Cyan)**: `#52D6EB`

---

## 2. Kiến trúc Dự án (Architecture)

```text
OneSecSakura/
├── SharedKit/                  # Framework dùng chung giữa App & 9 Extensions (CoreData, AppGroup, Open Access, L10n)
│   ├── SharedConstants.swift   # Bundle IDs, App Groups, CloudKit, URL Schemes, 12 BGTaskIDs
│   ├── Models/                 # OneSecModel.xcdatamodeld (16 entities) + DomainModels.swift
│   ├── Services/               # AppGroupRepository.swift, StoreKitManager.swift (Full Access Unlocked)
│   └── Localization/           # L10n.swift (EN + VI)
├── OneSecSakura/               # Ứng dụng chính SwiftUI (App, Services, Interventions, Features, Resources)
│   ├── App/                    # Entry point, AppDelegate, DeepLink, Theme
│   ├── Services/               # FamilyControls, ManagedSettings, DeviceActivity, HealthKit, NFC, Location, CoreML
│   ├── Interventions/          # 27 bài tập can thiệp mở khóa hoàn toàn (Breathing, 9 Guided Audio, Math, Mirror, Touch Grass...)
│   ├── Features/               # Overview, Block (tối đa 200h), Customize, Stats, Settings
│   └── Resources/              # Assets.xcassets & Localizable.xcstrings (EN + VI)
├── Extensions/                 # Toàn bộ 9 iOS App Extensions (.appex)
├── Config/                     # Info.plist & .entitlements cho Main App, SharedKit và 9 Extensions
├── project.yml                 # Đặc tả XcodeGen tạo OneSecSakura.xcodeproj
└── .github/workflows/          # GitHub Actions CI tự động build file .ipa chuẩn TrollStore (OneSecSakura-6.1.6-trollstore.ipa)
```

### App Groups & CloudKit
- **App Groups**:
  - `group.wtf.onesecsakura.app`
  - `group.wtf.onesecsakura.app.reintervention`
  - `group.wtf.onesecsakura.app.journaling`
- **CloudKit Containers**:
  - `iCloud.wtf.onesecsakura.app`
  - `iCloud.wtf.onesecsakura.journaling`
- **URL Schemes**: `onesec://`, `onesec26://`

---

## 3. Toàn bộ 9 iOS App Extensions (All 9 App Extensions)

| # | Extension | Bundle Identifier | Chức năng chính / Responsibilities |
|---|---|---|---|
| 1 | `DeviceActivityMonitorExtension` | `wtf.onesecsakura.app.DeviceActivityMonitorExtension` | Theo dõi `intervalDidStart`, `intervalDidEnd`, `eventDidReachThreshold` cho Delayed, Always Ask, Re-Intervention, Lịch định kỳ & Buổi sáng không điện thoại; cập nhật `ManagedSettingsStore` & thông báo nhắc nhở. |
| 2 | `OneSecFocusFilterExtension` | `wtf.onesecsakura.app.OneSecFocusFilter` | `SetFocusFilterIntent` đồng bộ iOS Focus Modes (`Block Completely`, `Extra-Long Intervention`, `Standard`, `Allow`) với `AppGroupRepository` và `ManagedSettingsStore`. |
| 3 | `ShieldActionExtension` | `wtf.onesecsakura.app.Shield-Action-Extension` | `ShieldActionDelegate` xử lý nút chính/phụ trên màn hình chặn Screen Time, điều hướng `onesec://intervene` / `onesec://shield-action`, tạm dừng Soft Block & Emergency Bypass. |
| 4 | `ShieldConfigurationExtension` | `wtf.onesecsakura.app.Shield-Configuration-Extension` | `ShieldConfigurationDataSource` hiển thị màn hình chặn mang phong cách Sakura Pink × OneSec Cyan (`SakuraCatFocus` / `OneSecLogo`), lý do chặn, thời gian còn lại. |
| 5 | `DeviceActivityReportExtension` | `wtf.onesecsakura.app.one-sec-Device-Activity-Report-Extension` | `DeviceActivityReportScene` SwiftUI thống kê chi tiết thời gian sử dụng theo từng ứng dụng và danh mục. |
| 6 | `SafariExtension` | `wtf.onesecsakura.app.one-sec-Safari-Extension` | `SafariWebExtensionHandler` + Web Extension (`one-sec.js` Shadow DOM overlay, làm mờ trang, bộ đếm 5 giây `websiteVisibleSecondsDelta`, Re-Intervention, allowlist subdomain/path, `popup.html`). |
| 7 | `ShortcutsIntentExtension` | `wtf.onesecsakura.app.one-sec-Shortcuts-Intent` | `CloseAppIntent`, `OneSecIntent`, `OneSecFocusSessionIntent`, `ResolveTargetAppIntent`, `ExportDataIntent`, `ToggleBlockSessionIntent` + `AppShortcutsProvider`. |
| 8 | `ReadingListShareExtension` | `wtf.onesecsakura.app.one-sec-reading-list` | Share Extension lưu nhanh liên kết web vào CoreData `CDReadingListItem` và danh sách **Healthy Alternatives** trong `AppGroupRepository`. |
| 9 | `WidgetExtension` | `wtf.onesecsakura.app.one-sec-widget` | Home Screen Widgets (Prevented Opens, Active Block), Lock Screen Accessory Widgets, iOS 18 Control Center `ControlWidget`, và `ActivityKit` Live Activity / Dynamic Island countdown timer. |

---

## 4. Hướng dẫn Tạo Project & Build TrollStore `.ipa` (XcodeGen & CI Build)

### Cách 1: Build tự động trên GitHub Actions (macOS Runner)
Workflow `.github/workflows/build-ipa.yml` (**Build TrollStore iOS IPA (OneSecSakura)**) chạy trên `macos-15` và xuất trực tiếp file `.ipa` sẵn sàng cài qua **TrollStore**:
1. Push mã nguồn lên GitHub (nhánh `main` hoặc `master`) hoặc chạy thủ công qua tab **Actions → Build TrollStore iOS IPA (OneSecSakura) → Run workflow**.
2. Runner tự động chọn Xcode phù hợp, chạy `xcodegen generate --spec project.yml`, kiểm tra `Config/`, và thực hiện `xcodebuild archive` (`generic/platform=iOS`, không cần Apple Developer certificate).
3. CI kiểm tra `Info.plist` của ứng dụng chính và toàn bộ `PlugIns/*.appex`, ký `SharedKit.framework`, 9 App Extensions và binary chính bằng `ldid` với bộ TrollStore entitlements (`application-identifier`, `com.apple.security.application-groups`, HealthKit, NFC, Siri, Time-Sensitive Notifications), đóng gói trực tiếp thành **`OneSecSakura-6.1.6-trollstore.ipa`** và tải lên mục **Artifacts** với tên **`OneSecSakura-6.1.6-trollstore-ipa`**.
4. Tải về `OneSecSakura-6.1.6-trollstore.ipa` và cài trực tiếp bằng **TrollStore** trên iPhone/iPad (iOS 16+). Tất cả tính năng, bài tập can thiệp, chế độ chặn và bộ icon đều đã mở khóa sẵn, không quảng cáo và không có Pro paywall.

### Cách 2: Build cục bộ trên macOS bằng XcodeGen & `ldid`
```bash
# 1. Cài đặt XcodeGen và ldid (nếu chưa có)
brew install xcodegen ldid

# 2. Sinh file OneSecSakura.xcodeproj từ project.yml
cd OneSecSakura
xcodegen generate

# 3. Mở bằng Xcode (nếu muốn chạy Simulator hoặc ký bằng Apple Developer Team)
open OneSecSakura.xcodeproj
```

Hoặc archive và đóng gói bản TrollStore `.ipa` qua dòng lệnh (tương tự CI):
```bash
xcodebuild archive \
  -project OneSecSakura.xcodeproj \
  -scheme OneSecSakura \
  -configuration Release \
  -destination "generic/platform=iOS" \
  -archivePath build/OneSecSakura.xcarchive \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  DEVELOPMENT_TEAM="" \
  ENABLE_BITCODE=NO

mkdir -p build/Payload
cp -R build/OneSecSakura.xcarchive/Products/Applications/OneSecSakura.app build/Payload/
# Sau đó dùng ldid ký SharedKit, PlugIns/*.appex và OneSecSakura với TrollStore entitlements
# rồi nén: (cd build && zip -qry OneSecSakura-6.1.6-trollstore.ipa Payload)
```

> **Lưu ý về Entitlements & Trạng thái Mở khóa (Unlocked & Ad-Free)**:
> - **TrollStore IPA (`OneSecSakura-6.1.6-trollstore.ipa`)**: Đã được `ldid` nhúng sẵn entitlements tương thích TrollStore (bao gồm 3 App Groups, HealthKit, NFC, Siri và Time-Sensitive Notifications) và loại bỏ các entitlements phụ thuộc Apple Team/APS/CloudKit để cài đặt trực tiếp trên thiết bị hỗ trợ TrollStore.
> - **Mở khóa hoàn toàn (Full Access Unlocked)**: Không có quảng cáo, không có màn hình Pro Paywall hay lời nhắc IAP; không giới hạn số lượng ứng dụng theo dõi, mở khóa toàn bộ **27 bài tập can thiệp**, mọi **chế độ chặn** (bao gồm **Strict Blocking**), và toàn bộ **4 bộ biểu tượng ứng dụng**.
> - Khi mở trên **iOS Simulator**, ứng dụng vẫn chạy mượt mà với chế độ dự phòng an toàn.
