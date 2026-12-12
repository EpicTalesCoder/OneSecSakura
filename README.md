# one sec × Bếp Mèo Sakura (`OneSecSakura`)

**Vietnamese / Tiếng Việt** & **English** — Phiên bản tái dựng 1:1 ứng dụng **one sec 6.1.6** bằng SwiftUI/iOS 16+ kết hợp nhận diện thương hiệu **Bếp Mèo Sakura (Sakura Cat Focus)** và hỗ trợ song ngữ **Tiếng Việt + English**.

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
├── SharedKit/                  # Framework dùng chung giữa App & 9 Extensions (CoreData, AppGroup, StoreKit, L10n)
│   ├── SharedConstants.swift   # Bundle IDs, App Groups, CloudKit, URL Schemes, 12 BGTaskIDs
│   ├── Models/                 # OneSecModel.xcdatamodeld (16 entities) + DomainModels.swift
│   ├── Services/               # AppGroupRepository.swift, StoreKitManager.swift
│   └── Localization/           # L10n.swift (EN + VI)
├── OneSecSakura/               # Ứng dụng chính SwiftUI (App, Services, Interventions, Features, Resources)
│   ├── App/                    # Entry point, AppDelegate, DeepLink, Theme
│   ├── Services/               # FamilyControls, ManagedSettings, DeviceActivity, HealthKit, NFC, Location, CoreML
│   ├── Interventions/          # Hơn 25 bài tập can thiệp (Breathing, 9 Guided Audio, Math, Mirror, Touch Grass...)
│   ├── Features/               # Overview, Block (tối đa 200h), Customize, Stats, Settings, Paywall
│   └── Resources/              # Assets.xcassets & Localizable.xcstrings (287 chuỗi EN + VI)
├── Extensions/                 # Toàn bộ 9 iOS App Extensions (.appex)
├── Config/                     # Info.plist & .entitlements cho Main App, SharedKit và 9 Extensions
├── project.yml                 # Đặc tả XcodeGen tạo OneSecSakura.xcodeproj
└── .github/workflows/          # GitHub Actions CI tự động build file .ipa không ký (unsigned)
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

## 4. Hướng dẫn Tạo Project & Build `.ipa` (XcodeGen & CI Build)

### Cách 1: Build tự động trên GitHub Actions (macOS Runner)
Workflow `.github/workflows/build-ipa.yml` chạy trên `macos-15`:
1. Push mã nguồn lên GitHub (nhánh `main` hoặc `master`) hoặc chạy thủ công qua tab **Actions → Build Unsigned iOS IPA (OneSecSakura) → Run workflow**.
2. Runner sẽ tự động chạy `xcodegen generate`, `xcodebuild archive` (không cần Apple Developer certificate để tạo bản unsigned), đóng gói `Payload/OneSecSakura.app` thành `OneSecSakura-6.1.6-unsigned.ipa`, và tải lên mục **Artifacts**.

### Cách 2: Build cục bộ trên macOS bằng XcodeGen
```bash
# 1. Cài đặt XcodeGen (nếu chưa có)
brew install xcodegen

# 2. Sinh file OneSecSakura.xcodeproj từ project.yml
cd OneSecSakura
xcodegen generate

# 3. Mở bằng Xcode (để ký bằng Personal Team / Apple Developer Team và cài lên iPhone)
open OneSecSakura.xcodeproj
```

Hoặc archive bản unsigned qua dòng lệnh:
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
  DEVELOPMENT_TEAM=""

mkdir -p build/Payload
cp -R build/OneSecSakura.xcarchive/Products/Applications/OneSecSakura.app build/Payload/
(cd build && zip -qry OneSecSakura-6.1.6-unsigned.ipa Payload)
```

> **Lưu ý về Entitlements / Capabilities khi cài đặt trên thiết bị thật**:
> Các tính năng Screen Time (`FamilyControls`, `DeviceActivity`, `ManagedSettings`), HealthKit, NFC, CloudKit và App Groups yêu cầu Apple Developer account có quyền tương ứng (hoặc ký lại bằng công cụ ký IPA có hỗ trợ entitlements trên thiết bị của bạn). Khi mở trên **iOS Simulator**, ứng dụng vẫn chạy mượt mà với chế độ dự phòng an toàn.
