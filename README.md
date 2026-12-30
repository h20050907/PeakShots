# PeakShots

[繁體中文](#繁體中文) | [English](#english)

## 繁體中文

使用 SwiftUI + AVFoundation + CoreImage 開發的 iOS 18+ 手動相機 App。專為單手與雙手拍攝設計，具備實體轉盤手感的參數控制、即時風格濾鏡、黑柔擴散光暈（Black Mist）以及自動水平方向感測。

### 系統需求

- iOS 18.0 以上
- Xcode 16 以上
- 實體 iPhone（模擬器無法使用相機、動作感測與 Camera Control API）

### 主要功能

- **手動曝光與鏡頭控制**
  - 快門速度轉盤（`AUTO`、手動檔位）與曝光補償（EV）轉盤（`-3.0` 至 `+3.0`，每 1/3 EV 一格），附帶觸覺回饋。
  - 實體鏡頭切換（`ULTRA-WIDE`、`WIDE`、`TELEPHOTO`）與等效焦距顯示。
  - 支援 24MP 標準（`STD`）與 48MP 高解析度（`HI-RES`）拍攝，可輸出 HEIF 或 ProRAW。
- **風格濾鏡管線（`STD` / `COLD` / `WARM` / `MUTED` / `MONO` / `CHROME`）**
  - 基於 CoreImage 的濾鏡管線，支援獨立的對比度與飽和度微調（`-5` 至 `+5`，其中 `S-5` 會將飽和度降至黑白）。
  - 黑柔擴散（Black Mist）轉盤（`0%`–`100%`），同時套用於即時預覽與成片拍攝。
  - 僅在套用風格調整時才啟用 Metal 預覽路徑，避免標準拍攝時出現對比度偏移。
- **即時 HUD 與方向感測**
  - 由渲染畫面即時計算的 48 段亮度直方圖。
  - 基於重力感測的水平儀與實體方向監測（`CMMotionManager`），即使開啟 iOS 直向鎖定也能正常運作。
  - 自適應直拍版面：觀景窗會移向動態島側，操作轉盤移向 USB-C 側。
  - 照片拍攝旋轉角度會跟隨實體重力方向，無論手機怎麼拿都能保持地平線朝下。
- **浮水印底欄（`MARK`）**
  - 可選開關，在照片下方附加黑色底欄而不裁切或遮擋原圖像素（左側顯示 Logo 與 App 名稱，右側顯示拍攝時間與 EXIF 資訊）。

### 專案結構

```text
ProCamera/
  ProCameraApp.swift
  Camera/
    CameraManager.swift        # AVCaptureSession、濾鏡、黑柔、EXIF、浮水印、方向感測
    CameraPreviewView.swift    # 預覽圖層 + Metal 風格／黑柔渲染
  Services/
    HapticService.swift        # CoreHaptics / UIFeedbackGenerator 封裝
  Views/
    MainCameraView.swift       # 自適應橫／直拍介面與控制項
    CameraHUDOverlay.swift     # 格線、水平儀、直方圖、重置按鈕、方向監測
    DialWheelView.swift        # 快門／白平衡轉盤
    ExposureDialWheelView.swift# EV／黑柔轉盤
    FocalLengthPickerView.swift# 鏡頭／焦距選擇器 + 相簿縮圖
```

### 建置與執行

1. 使用 Xcode 開啟 `ProCamera.xcodeproj`。
2. 在 **Signing & Capabilities** 中選擇你的 Apple ID / Team，並視需要修改 Bundle Identifier（預設：`com.user.ProCamera`）。
3. 選擇已連接的實體 iPhone，按下 Run（`Cmd + R`）。
4. 在 iPhone 上前往 **設定 > 一般 > VPN 與裝置管理** 信任開發者憑證，若有提示請於 **隱私權與安全性** 開啟 **開發者模式**。

### 授權條款

MIT

---

## English

iOS 18+ manual camera app written in SwiftUI + AVFoundation + CoreImage. Built for single-handed and two-handed shooting with physical-dial controls, real-time style filters, black mist bloom, and automatic horizon orientation.

### Requirements

- iOS 18.0+
- Xcode 16+
- Physical iPhone (camera / motion / Camera Control APIs are not usable in Simulator)

### What's inside

- **Manual exposure & lens controls**
  - Shutter speed wheel (`AUTO`, manual stops) and EV compensation wheel (`-3.0` to `+3.0` in 1/3 EV steps) with haptics.
  - Physical lens switcher (`ULTRA-WIDE`, `WIDE`, `TELEPHOTO`) and equivalent focal length readout.
  - 24MP standard (`STD`) and 48MP high-res (`HI-RES`) capture in HEIF or ProRAW.
- **Style pipeline (`STD` / `COLD` / `WARM` / `MUTED` / `MONO` / `CHROME`)**
  - CoreImage filter pipeline with per-axis contrast and saturation steps (`-5` to `+5`, where `S-5` drops saturation to monochrome).
  - Black mist diffusion wheel (`0%`–`100%`) applied in both live preview and still capture.
  - Metal-backed preview path is only activated when style adjustments are applied, avoiding contrast drift on standard captures.
- **Live HUD & orientation**
  - 48-bin live luminance histogram fed from the rendered frame.
  - Gravity-based horizon level and physical orientation monitor (`CMMotionManager`) that works even when iOS portrait lock is on.
  - Adaptive portrait layout: viewfinder moves toward the Dynamic Island side; wheels move to the USB-C side.
  - Photo capture rotation follows physical gravity so the horizon stays down regardless of how the phone is held.
- **Watermark bar (`MARK`)**
  - Optional toggle that appends a black footer bar below the frame without cropping or overlapping image pixels (logo + app name on the left, timestamp + EXIF on the right).

### Structure

```text
ProCamera/
  ProCameraApp.swift
  Camera/
    CameraManager.swift        # AVCaptureSession, filters, mist, EXIF, watermark, orientation
    CameraPreviewView.swift    # Preview layer + Metal style/mist rendering
  Services/
    HapticService.swift        # CoreHaptics / UIFeedbackGenerator wrapper
  Views/
    MainCameraView.swift       # Adaptive landscape/portrait layout + controls
    CameraHUDOverlay.swift     # Grid, horizon level, histogram, reset buttons, orientation monitor
    DialWheelView.swift        # Shutter / WB dial
    ExposureDialWheelView.swift# EV / black mist dial
    FocalLengthPickerView.swift# Lens / focal length selector + gallery thumbnail
```

### Build & Run

1. Open `ProCamera.xcodeproj` in Xcode.
2. Under **Signing & Capabilities**, select your Apple ID / Team and change the Bundle Identifier if needed (default: `com.user.ProCamera`).
3. Select your connected iPhone and hit Run (`Cmd + R`).
4. On iPhone: trust the developer certificate in **Settings > General > VPN & Device Management** and enable **Developer Mode** under **Privacy & Security** if prompted.

### License

MIT
