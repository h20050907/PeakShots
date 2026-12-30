# PeakShots

iOS 18+ manual camera app written in SwiftUI + AVFoundation + CoreImage. Built for single-handed and two-handed shooting with physical-dial controls, real-time style filters, black mist bloom, and automatic horizon orientation.

## Requirements

- iOS 18.0+
- Xcode 16+
- Physical iPhone (camera / motion / Camera Control APIs are not usable in Simulator)

## What's inside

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

## Structure

```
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

## Build & Run

1. Open `ProCamera.xcodeproj` in Xcode.
2. Under **Signing & Capabilities**, select your Apple ID / Team and change the Bundle Identifier if needed (default: `com.user.ProCamera`).
3. Select your connected iPhone and hit Run (`Cmd + R`).
4. On iPhone: trust the developer certificate in **Settings > General > VPN & Device Management** and enable **Developer Mode** under **Privacy & Security** if prompted.

## License

MIT
