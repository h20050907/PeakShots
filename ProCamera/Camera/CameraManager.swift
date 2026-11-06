import Foundation
import AVFoundation
import UIKit
import SwiftUI
import Photos
import ImageIO
import UniformTypeIdentifiers
import CoreImage
import Combine

/// 預設焦段定義
struct FocalPreset: Identifiable, Equatable {
    var id: Int { mm }
    let mm: Int
    let label: String
    let isOptical: Bool // 是否為 iPhone 原生光學 / 感光元件無損裁切焦段
}

/// 實體鏡頭類型 (用於右側焦段欄上方顯示目前實際調用的實體鏡頭名稱)
enum PhysicalLensType: String, CaseIterable, Identifiable {
    case ultraWide = "ULTRA-WIDE"
    case wide      = "WIDE"
    case telephoto = "TELEPHOTO"
    
    var id: String { rawValue }
    
    var displayTitle: String { rawValue }
}

/// 兩種畫素模式設定 (一般 / 超高畫素)
/// 實際輸出畫素依「當下焦段可提供的原生畫素」決定，絕不放大插值 (與原廠相機邏輯一致)：
/// - 一般模式：HEIF 最高 24MP；ProRAW 最高 48MP
/// - 超高畫素：HEIF / ProRAW 皆最高 48MP
enum PhotoQualityMode: String, CaseIterable, Identifiable {
    case standard    = "STD"
    case ultra48MP   = "HI-RES"
    
    var id: String { rawValue }
    
    /// HEIF 最高畫素上限 (MP)
    var heifCapMP: Int {
        switch self {
        case .standard:  return 24
        case .ultra48MP: return 48
        }
    }
    
    var shortBadgeForHEIF: String {
        switch self {
        case .standard:  return "STD HEIF"
        case .ultra48MP: return "48MP HEIF"
        }
    }
    
    var shortBadgeForRAW: String {
        switch self {
        case .standard:  return "RAW"
        case .ultra48MP: return "48MP RAW"
        }
    }
}

// MARK: - 風格濾鏡 (Film Simulation & Picture Styles)
enum CameraFilter: Int, CaseIterable, Identifiable {
    case standard = 0     // 標準原色 (原廠色彩 / 無濾鏡)
    case coolCine = 1     // 電影冷調 (Cold - 青藍冷調、冷冽高對比、現代文藝)
    case warmFilm = 2     // 暖陽膠片 (Warm - Kodak Portra 400 - 金琥珀調、柔和高光、溫潤膠卷感)
    case muted = 3        // 復古褪色 (Muted - 低飽和、微煙燻灰階、日系復古)
    case mono = 4         // 經典黑白 (Mono - Leica Monochrome - 高反差、深邃暗部、純粹光影)
    case chrome = 5       // 鮮豔正片 (Chrome - Fuji Velvia / Kodakchrome - 通透立體、經典正片)
    
    var id: Int { rawValue }
    
    var hudTitle: String {
        switch self {
        case .standard: return "STD"
        case .coolCine: return "COLD"
        case .warmFilm: return "WARM"
        case .muted: return "MUTED"
        case .mono: return "MONO"
        case .chrome: return "CHROME"
        }
    }
    
    var displayName: String {
        switch self {
        case .standard: return "標準原色"
        case .coolCine: return "電影冷調"
        case .warmFilm: return "暖陽膠片"
        case .muted: return "復古褪色"
        case .mono: return "經典黑白"
        case .chrome: return "鮮豔正片"
        }
    }
    
    var accentColor: Color {
        switch self {
        case .standard: return .clear
        case .coolCine: return Color(red: 0.3, green: 0.82, blue: 0.88)
        case .warmFilm: return Color(red: 1.0, green: 0.65, blue: 0.15)
        case .muted: return Color(red: 0.85, green: 0.75, blue: 0.65)
        case .mono: return Color(white: 0.95)
        case .chrome: return Color(red: 0.15, green: 0.85, blue: 0.98)
        }
    }
    
    /// 對 CIImage 套用該濾鏡效果，同時結合使用者的對比度與飽和度微調階梯 (-5 ~ +5)
    func apply(to input: CIImage, contrastStep: Int = 0, saturationStep: Int = 0) -> CIImage {
        let extent = input.extent
        var image = input
        
        switch self {
        case .standard:
            break
            
        case .coolCine:
            if let temp = CIFilter(name: "CITemperatureAndTint") {
                temp.setValue(image, forKey: kCIInputImageKey)
                temp.setValue(CIVector(x: 6500, y: 0), forKey: "inputNeutral")
                temp.setValue(CIVector(x: 7500, y: -8), forKey: "inputTargetNeutral")
                if let out = temp.outputImage?.cropped(to: extent) {
                    image = out
                }
            }
            
        case .warmFilm:
            if let temp = CIFilter(name: "CITemperatureAndTint") {
                temp.setValue(image, forKey: kCIInputImageKey)
                temp.setValue(CIVector(x: 6500, y: 0), forKey: "inputNeutral")
                temp.setValue(CIVector(x: 5700, y: 6), forKey: "inputTargetNeutral")
                if let out = temp.outputImage?.cropped(to: extent) {
                    image = out
                }
            }
            
        case .muted:
            if let fade = CIFilter(name: "CIPhotoEffectFade") {
                fade.setValue(image, forKey: kCIInputImageKey)
                if let out = fade.outputImage?.cropped(to: extent) {
                    image = out
                }
            }
            
        case .mono:
            if let noir = CIFilter(name: "CIPhotoEffectNoir") {
                noir.setValue(image, forKey: kCIInputImageKey)
                if let out = noir.outputImage?.cropped(to: extent) {
                    image = out
                }
            }
            
        case .chrome:
            if let chrome = CIFilter(name: "CIPhotoEffectChrome") {
                chrome.setValue(image, forKey: kCIInputImageKey)
                if let out = chrome.outputImage?.cropped(to: extent) {
                    image = out
                }
            }
        }
        
        // 濾鏡基準係數
        let baseContrast: Double
        let baseSaturation: Double
        let baseBrightness: Double
        
        switch self {
        case .standard:
            baseContrast = 1.00
            baseSaturation = 1.00
            baseBrightness = 0.00
            
        case .coolCine:
            baseContrast = 1.12
            baseSaturation = 0.95
            baseBrightness = 0.00
            
        case .warmFilm:
            baseContrast = 1.04
            baseSaturation = 1.10
            baseBrightness = 0.00
            
        case .muted:
            baseContrast = 0.96
            baseSaturation = 0.82
            baseBrightness = 0.02
            
        case .mono:
            baseContrast = 1.16
            baseSaturation = 0.00
            baseBrightness = -0.02
            
        case .chrome:
            baseContrast = 1.05
            baseSaturation = 0.82 // 降低 Chrome 濾鏡自己的飽和度，避免過豔，更為純淨精緻
            baseBrightness = 0.00
        }
        
        // 對比度階梯：全部變成 1/2 (每階 3%，-5 ... 0 ... +5)
        let contrastMultiplier = 1.0 + Double(contrastStep) * 0.03
        let finalContrast = max(0.5, min(1.8, baseContrast * contrastMultiplier))
        
        // 飽和度階梯：調到最低 (-5) 變純黑白 (saturation = 0.0)
        let finalSaturation: Double
        if self == .mono || saturationStep <= -5 {
            finalSaturation = 0.0
        } else if saturationStep < 0 {
            // -4 ~ -1：從 0.2 ~ 0.8 平滑過渡至 0.0
            let satRatio = Double(5 + saturationStep) / 5.0
            finalSaturation = max(0.0, baseSaturation * satRatio)
        } else {
            // 0 ~ +5：往上提升飽和度 (每階 +8%)
            let satMultiplier = 1.0 + Double(saturationStep) * 0.08
            finalSaturation = max(0.0, min(2.0, baseSaturation * satMultiplier))
        }
        
        // 若無需調整 (標準原色、對比與飽和皆為 1.0 且無亮度偏移)，直接回傳原圖，避免 CIColorControls 重新計算或引起伽瑪轉換
        if finalContrast == 1.0 && finalSaturation == 1.0 && baseBrightness == 0.0 {
            return image
        }
        
        if let cc = CIFilter(name: "CIColorControls") {
            cc.setValue(image, forKey: kCIInputImageKey)
            cc.setValue(finalContrast, forKey: kCIInputContrastKey)
            cc.setValue(finalSaturation, forKey: kCIInputSaturationKey)
            cc.setValue(baseBrightness, forKey: kCIInputBrightnessKey)
            return cc.outputImage?.cropped(to: extent) ?? image
        }
        
        return image
    }
}

final class CameraManager: NSObject, ObservableObject {
    // MARK: - Published UI States
    @Published var isSessionRunning = false
    @Published var permissionGranted = false
    @Published var currentFocalMM: Int = 24
    @Published var selectedPresetMM: Int = 24 // 目前選取的預設焦段 (13, 24, 26, 28, 35, 48, 100, 200)，點擊立即穩定高亮，絕不隨變焦過渡過程閃爍
    @Published var isFocalCountingDown: Bool = false // 數字滾動方向控制 (true: 數值變小向下滾動, false: 數值變大向上滾動)
    @Published var focalStepAnimationDuration: Double = 0.22 // 字符輪軸每步動畫時間
    @Published var pendingFocalMM: Int? = nil // 變焦滑行中的目標焦段
    @Published var activePhysicalLens: PhysicalLensType = .wide // 目前實際調用中的實體鏡頭 (13 UW / 24 W / 100 T)
    @Published var currentISO: Float = 100
    @Published var currentAperture: Float = 1.78
    @Published var currentShutterText: String = "AUTO"
    @Published var currentEVBias: Float = 0.0
    @Published var hardwareEVBias: Float = 0.0 // 僅由實體 Camera Control 改變時觸發 UI 滾輪同步
    @Published var isExposureOutOfRange: Bool = false // 快門優先下是否超出感光元件動態極限 (過曝/欠曝)
    @Published var actualExposureEV: Float = 0.0     // 快門優先下當前實際達到的真實 EV 值
    @Published var isOpticalStepActive: Bool = true
    @Published var isMacroMode: Bool = false // 是否開啟 26mm 超廣角微距 (Macro) 模式
    
    // MARK: - 風格模式 (Style Mode)
    @Published var isStyleMode: Bool = false {
        didSet {
            guard oldValue != isStyleMode else { return }
            if isStyleMode {
                // 開啟風格模式時強制切回 HEIF
                if isProRAWMode {
                    isProRAWMode = false
                }
            }
        }
    }
    
    // 3. 風格濾鏡 (Film Simulation & Picture Styles)
    @Published var activeFilter: CameraFilter = .standard {
        didSet {
            guard oldValue != activeFilter else { return }
            if activeFilter != .standard {
                // 開啟濾鏡強制關閉 RAW 模式
                if isProRAWMode {
                    isProRAWMode = false
                }
            }
        }
    }
    
    // 4. 對比度與飽和度微調階梯 (-5 ... 0 ... +5)
    @Published var activeContrastStep: Int = 0 {
        didSet {
            if activeContrastStep != 0 && isProRAWMode {
                isProRAWMode = false
            }
        }
    }
    @Published var activeSaturationStep: Int = 0 {
        didSet {
            if activeSaturationStep != 0 && isProRAWMode {
                isProRAWMode = false
            }
        }
    }
    
    // 1. 白平衡 (White Balance)
    // 相對色溫檔位：每檔 300K，範圍 ±3000K (-3000 ... ±0 ... +3000)
    static let relativeTempSteps: [Int] = [
        -3000, -2700, -2400, -2100, -1800, -1500, -1200, -900, -600, -300, 0, 300, 600, 900, 1200, 1500, 1800, 2100, 2400, 2700, 3000
    ]
    // 相對色調檔位 (-40 ... ±0 ... +40)
    static let relativeTintSteps: [Int] = [
        -40, -35, -30, -25, -20, -15, -10, -5, 0, 5, 10, 15, 20, 25, 30, 35, 40
    ]
    static let defaultTempIndex: Int = relativeTempSteps.firstIndex(of: 0) ?? 10
    static let defaultTintIndex: Int = relativeTintSteps.firstIndex(of: 0) ?? 8
    
    @Published var isAutoWhiteBalance: Bool = true
    @Published var currentWhiteBalanceKelvin: Int = 5200 // 絕對色溫 (例如 5200K)
    @Published var currentWhiteBalanceTint: Int = 0      // 絕對色調 (例如 +4)
    @Published var relativeTempOffset: Int = 0           // 相對色溫偏移 (例如 +200, -400, 0)
    @Published var relativeTintOffset: Int = 0           // 相對色調偏移 (例如 +5, -10, 0)
    @Published var relativeTempIndex: Int = CameraManager.defaultTempIndex // 對應 relativeTempSteps (預設 0 的 index = 10)
    @Published var relativeTintIndex: Int = CameraManager.defaultTintIndex // 對應 relativeTintSteps (預設 0 的 index = 8)
    
    // 2. 黑柔濾鏡 (Black Mist Diffusion)
    @Published var blackMistIntensity: Int = 0           // 0..100 (%)
    @Published var blackMistIndex: Int = 0               // 0..10 (default 0 = 0%)
    
    private var lastSceneWBCheckTime: Double = 0.0
    
    // 白平衡 Bias 引擎狀態 (僅限 sessionQueue 存取，不使用 @Published，避免背景執行緒發佈與無謂的 SwiftUI 重繪)
    private enum WBPhase { case auto, biased }
    private var wbPhase: WBPhase = .auto
    private var wbSnapshotDeviceID: String? = nil
    private var wbAutoGains: AVCaptureDevice.WhiteBalanceGains? = nil      // 進入 Bias 當下，原廠 AWB 的增益快照
    private var wbReferenceGray: AVCaptureDevice.WhiteBalanceGains? = nil  // 同一時刻的 Gray World 場景統計參考
    private var wbTrackedGains: AVCaptureDevice.WhiteBalanceGains? = nil   // 隨場景平滑追蹤的「等效 AWB」增益
    private var wbTempOffsetQ: Float = 0
    private var wbTintOffsetQ: Float = 0
    private var lastHUDKelvin: Int = 0
    private var isWBRamping: Bool = false
    private var wbTransitionToken: Int = 0
    // 中性白平衡基準儲存庫：各實體鏡頭在真實收斂狀態下的純淨 AWB 增益快照，防止手動色溫偏置污染基準
    private var neutralAWBGains: [String: AVCaptureDevice.WhiteBalanceGains] = [:]
    private var lastAWBUnlockTime: Double = 0.0
    
    // 黑柔觀景窗即時預覽 (由 CameraPreviewView 註冊，在主執行緒接收合成後的影像)
    var mistPreviewHandler: ((CGImage?) -> Void)?
    /// UI 的 100% 強度 = 前一版 100% 的 1.4 倍 (0.7 × 1.4 = 0.98)，演算法不變，僅放大強度係數
    static let mistMaxStrength: CGFloat = 0.98
    private var lastMistPreviewTime: Double = 0.0
    
    // 4. 浮水印 (照片下方黑色資訊條：左下 Logo + App 名稱，右下時間與 EXIF)
    @Published var isWatermarkEnabled: Bool = UserDefaults.standard.bool(forKey: "PeakShots.watermarkEnabled") {
        didSet { UserDefaults.standard.set(isWatermarkEnabled, forKey: "PeakShots.watermarkEnabled") }
    }
    
    // 直向 UI 版面 (由實體重力感測決定)：直向時觀景窗旋轉角度需額外 +90°
    private var isPortraitLayoutActive: Bool = false
    private var mistPreviewActive: Bool = false
    private var isAppActiveForGPU: Bool = true
    
    @Published var displayedMegapixels: Int = 24 // HUD 抬頭穩定解析度顯示，變焦滑行中鎖定目標值，100% 零閃爍
    @Published var lastCapturedImage: UIImage? = nil
    @Published var lastCapturedFormatBadge: String = "24MP HEIF"
    @Published var photoLibraryRevision: Int = 0 // 每次新照片寫入相簿時遞增，通知相簿瀏覽器即時刷新
    @Published var isCapturing: Bool = false
    @Published var focusPoint: CGPoint? = nil
    @Published var isPointFocusActive: Bool = false
    @Published var isControlsFullscreen: Bool = false
    
    // 對焦模式：true = AF-C 連續自動對焦, false = AF-S 單次對焦
    @Published var isContinuousAF: Bool = true {
        didSet {
            applyFocusMode()
        }
    }
    

    
    // 拍攝格式：false = HEIF, true = Apple ProRAW
    @Published var isProRAWMode: Bool = false {
        didSet {
            guard oldValue != isProRAWMode else { return }
            if isProRAWMode {
                photoQualityMode = .ultra48MP
                // 開啟 RAW 強制關掉風格模式、自動切回自動白平衡、效果與濾鏡全關
                if isStyleMode {
                    isStyleMode = false
                }
                resetWhiteBalanceToAuto()
                resetBlackMist()
                if activeFilter != .standard {
                    activeFilter = .standard
                }
                activeContrastStep = 0
                activeSaturationStep = 0
            } else {
                photoQualityMode = .standard
            }
            updateDisplayedMegapixels()
            handleQualityOrFormatChange()
        }
    }
    @Published var isProRAWSupported: Bool = false
    
    // 兩種畫素模式：預設為「一般模式 (HEIF 24MP / ProRAW 48MP)」，超高畫素為「HI-RES 48MP」
    @Published var photoQualityMode: PhotoQualityMode = .standard {
        didSet {
            guard oldValue != photoQualityMode else { return }
            updateDisplayedMegapixels()
            handleQualityOrFormatChange()
        }
    }
    
    // 即時曝光直方圖 (48 階亮度分佈 0.0 ~ 1.0) 與高光/暗部溢出警告
    @Published var showHistogram: Bool = true
    @Published var histogramBins: [Float] = Array(repeating: 0.05, count: 48)
    @Published var isShadowClipped: Bool = false
    @Published var isHighlightClipped: Bool = false
    
    // 快門速度選單
    static let shutterSpeeds: [(title: String, duration: Double?)] = [
        ("AUTO",   nil),
        ("1/8000", 1.0 / 8000.0),
        ("1/4000", 1.0 / 4000.0),
        ("1/2000", 1.0 / 2000.0),
        ("1/1000", 1.0 / 1000.0),
        ("1/500",  1.0 / 500.0),
        ("1/250",  1.0 / 250.0),
        ("1/125",  1.0 / 125.0),
        ("1/60",   1.0 / 60.0),
        ("1/30",   1.0 / 30.0),
        ("1/15",   1.0 / 15.0),
        ("1/8",    1.0 / 8.0),
        ("1/4",    1.0 / 4.0),
        ("1/2",    1.0 / 2.0),
        ("1s",     1.0)
    ]
    
    // 預設焦段按鈕列 (實體相機控制鍵也同步只在這 7 個焦段間切換)
    @Published var focalPresets: [FocalPreset] = [
        FocalPreset(mm: 13,  label: "13",  isOptical: true),
        FocalPreset(mm: 24,  label: "24",  isOptical: true),
        FocalPreset(mm: 28,  label: "28",  isOptical: false),
        FocalPreset(mm: 35,  label: "35",  isOptical: false),
        FocalPreset(mm: 48,  label: "48",  isOptical: true),
        FocalPreset(mm: 100, label: "100", isOptical: true),
        FocalPreset(mm: 200, label: "200", isOptical: true)
    ]
    
    private(set) var opticalStops: Set<Int> = [13, 24, 48, 100, 120, 200]
    
    // 實體相機控制鍵對應的焦段列表 (順序：26mm Macro, 13, 24, 28, 35, 48, 100, 200)
    private var hardwareFocalPresetMMs: [Int] = [26, 13, 24, 28, 35, 48, 100, 200]
    
    let session = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
    private let videoDataOutput = AVCaptureVideoDataOutput()
    private var videoDeviceInput: AVCaptureDeviceInput?
    private var currentDevice: AVCaptureDevice?
    
    // 快取三顆獨立實體光學鏡頭 (.builtInUltraWideCamera / .builtInWideAngleCamera / .builtInTelephotoCamera)
    // 100% 支援 .custom 1/8000s~1.0s 真實手動快門、原生 48MP (8064x6048) 滿血輸出、0ms 切換零閃爍！
    private var physicalUltraWideDevice: AVCaptureDevice?
    private var physicalWideDevice: AVCaptureDevice?
    private var physicalTeleDevice: AVCaptureDevice?
    
    // 實體鏡頭等效焦距基準 (mm)
    private(set) var ultraWideBaseMM: CGFloat = 13.0
    private(set) var wideBaseMM: CGFloat = 24.0
    private(set) var teleBaseMM: CGFloat = 100.0
    
    // 記錄自動測光基準曝光量 (秒 * ISO)，讓手動快門在任意環境下都能精準對應測光計算 ISO
    private var autoMeteredExposureProduct: Double = 1.0
    
    // 支援的照片解析度尺寸清單
    private var dim12MP: CMVideoDimensions = CMVideoDimensions(width: 4032, height: 3024)
    private var dim24MP: CMVideoDimensions = CMVideoDimensions(width: 5712, height: 4284)
    private var dim48MP: CMVideoDimensions = CMVideoDimensions(width: 8064, height: 6048)
    
    // Metal 硬體加速影像處理 Context (用於 24MP / 48MP 高畫素重建與縮圖正規化)
    private let ciContext = CIContext(options: [
        .useSoftwareRenderer: false,
        .highQualityDownsample: true
    ])
    private static let sRGBColorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    private static let deviceRGBColorSpace = CGColorSpaceCreateDeviceRGB()
    private var latestRenderedPreviewCGImage: CGImage? = nil
    
    // iOS 17+ 畫面與拍照水平方向協調器
    private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
    private var previewRotationObservation: NSKeyValueObservation?
    private var captureRotationObservation: NSKeyValueObservation?
    private var zoomObservation: NSKeyValueObservation?
    private var zoomInRampObservation: NSKeyValueObservation?
    private weak var boundPreviewLayer: AVCaptureVideoPreviewLayer?
    private weak var previewContainerView: UIView?
    private var snapshotOverlayView: UIImageView?
    private let pixelBufferLock = NSLock()
    private var latestPixelBuffer: CVPixelBuffer?
    private var isAwaitingNewLensFirstFrame: Bool = false
    private var awaitingNewLensDeviceID: String? = nil
    private var isLensSwitchInProgress: Bool = false
    private var newLensWarmupFramesRemaining: Int = 0
    private var pendingPostSwitchAction: (() -> Void)? = nil
    
    // iOS 18+ iPhone 實體「相機控制 (Camera Control)」按鍵控制項
    private var focalLengthControlPicker: AVCaptureIndexPicker?
    private var evControlSlider: AVCaptureSlider?
    
    private let sessionQueue = DispatchQueue(label: "com.procamera.sessionQueue")
    private let histogramQueue = DispatchQueue(label: "com.procamera.histogramQueue", qos: .userInteractive)
    private var lastHistogramTime: CFTimeInterval = 0
    private var statusTimer: Timer?
    private var autoFocusResetTimer: Timer?
    private var focusBoxHideTimer: Timer?
    private var lastHapticMM: Int = 24
    
    // 記錄當前拍下的目標畫素 (12 / 24 / 48)
    private var pendingCaptureTargetMP: Int = 24
    
    // ---- 只在 sessionQueue 上讀寫的狀態 (避免與主執行緒 UI 狀態互相競爭導致鏡頭亂跳) ----
    /// session 端目前目標焦段 (不受 KVO 變焦過程中的中間值影響)
    private var sessionTargetFocalMM: Int = 24
    /// session 端目前實際套用的快門索引 (0 = AUTO)
    private var sessionShutterIndex: Int = 0
    /// session 端目前是否處於 26mm 超廣角微距模式
    private var sessionIsMacroMode: Bool = false
    
    // ---- 指令合併 (連續快速切換時只執行最後一個指令) ----
    private let requestLock = NSLock()
    private var latestFocalRequestID: Int = 0
    private var latestShutterRequestID: Int = 0
    
    // 三顆實體鏡頭的原生最高畫素 (用於依焦段裁切比例計算可輸出的最高畫素)
    private var lensNativeMaxPixels: [PhysicalLensType: Double] = [
        .ultraWide: 8064 * 6048,
        .wide:      8064 * 6048,
        .telephoto: 8064 * 6048
    ]
    
    // 快取最新相簿照片 (供圖庫點擊開啟時 0 延遲無閃爍立即顯示)
    @Published var cachedGalleryAssets: [PHAsset] = []
    
    func preloadRecentPhotos() {
        PHPhotoLibrary.requestAuthorization(for: .readWrite) { status in
            guard status == .authorized || status == .limited else { return }
            DispatchQueue.global(qos: .userInitiated).async {
                let options = PHFetchOptions()
                options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
                options.fetchLimit = 250
                let result = PHAsset.fetchAssets(with: .image, options: options)
                var list: [PHAsset] = []
                list.reserveCapacity(result.count)
                result.enumerateObjects { asset, _, _ in
                    list.append(asset)
                }
                DispatchQueue.main.async {
                    self.cachedGalleryAssets = list
                }
            }
        }
    }
    
    @Published var selectedShutterIndex: Int = 0 {
        didSet {
            guard oldValue != selectedShutterIndex else { return }
            applyShutterSpeed(index: selectedShutterIndex)
        }
    }
    
    private func nextFocalRequestID() -> Int {
        requestLock.lock(); defer { requestLock.unlock() }
        latestFocalRequestID += 1
        return latestFocalRequestID
    }
    
    private func isLatestFocalRequest(_ id: Int) -> Bool {
        requestLock.lock(); defer { requestLock.unlock() }
        return id == latestFocalRequestID
    }
    
    private func nextShutterRequestID() -> Int {
        requestLock.lock(); defer { requestLock.unlock() }
        latestShutterRequestID += 1
        return latestShutterRequestID
    }
    
    private func isLatestShutterRequest(_ id: Int) -> Bool {
        requestLock.lock(); defer { requestLock.unlock() }
        return id == latestShutterRequestID
    }
    
    override init() {
        super.init()
        checkPermissions()
        loadLatestThumbnailFromLibrary()
        // 背景時 iOS 禁止提交 GPU 工作，黑柔預覽需在離開前景時停止，避免被系統終止
        let nc = NotificationCenter.default
        nc.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.isAppActiveForGPU = false
            self?.mistPreviewHandler?(nil)
        }
        nc.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.isAppActiveForGPU = true
        }
    }
    
    deinit {
        statusTimer?.invalidate()
        autoFocusResetTimer?.invalidate()
    }
    
    // MARK: - 相簿最新縮圖載入
    
    func loadLatestThumbnailFromLibrary() {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        if status == .authorized || status == .limited {
            fetchNewestAssetThumbnail()
        } else if status == .notDetermined {
            PHPhotoLibrary.requestAuthorization(for: .readWrite) { [weak self] newStatus in
                if newStatus == .authorized || newStatus == .limited {
                    self?.fetchNewestAssetThumbnail()
                }
            }
        }
    }
    
    private func fetchNewestAssetThumbnail() {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let fetchOptions = PHFetchOptions()
            fetchOptions.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
            fetchOptions.fetchLimit = 1
            let assets = PHAsset.fetchAssets(with: .image, options: fetchOptions)
            guard let newest = assets.firstObject else { return }
            
            let reqOptions = PHImageRequestOptions()
            reqOptions.deliveryMode = .highQualityFormat
            reqOptions.resizeMode = .exact
            reqOptions.isNetworkAccessAllowed = true
            reqOptions.isSynchronous = false
            
            PHImageManager.default().requestImage(
                for: newest,
                targetSize: CGSize(width: 360, height: 270),
                contentMode: .aspectFill,
                options: reqOptions
            ) { [weak self] image, _ in
                guard let self = self, let image = image else { return }
                let normalized = self.renderNormalizedPreviewImage(from: image)
                DispatchQueue.main.async {
                    if self.lastCapturedImage == nil {
                        self.lastCapturedImage = normalized
                    }
                }
            }
        }
    }
    
    // MARK: - 權限與初始化
    
    func checkPermissions() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            self.permissionGranted = true
            setupSession()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    self?.permissionGranted = granted
                    if granted {
                        self?.setupSession()
                    }
                }
            }
        default:
            self.permissionGranted = false
        }
    }
    
    private func setupSession() {
        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            
            // 探索三顆獨立實體光學鏡頭
            self.physicalUltraWideDevice = AVCaptureDevice.default(.builtInUltraWideCamera, for: .video, position: .back)
            self.physicalWideDevice = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
            self.physicalTeleDevice = AVCaptureDevice.default(.builtInTelephotoCamera, for: .video, position: .back)
            
            // 記錄三顆實體鏡頭各自的原生最高畫素
            let lensPairs: [(PhysicalLensType, AVCaptureDevice?)] = [
                (.ultraWide, self.physicalUltraWideDevice),
                (.wide, self.physicalWideDevice),
                (.telephoto, self.physicalTeleDevice)
            ]
            for (lens, dev) in lensPairs {
                guard let dev = dev else { continue }
                var maxPixels: Double = 0
                for fmt in dev.formats {
                    for d in fmt.supportedMaxPhotoDimensions {
                        maxPixels = max(maxPixels, Double(d.width) * Double(d.height))
                    }
                }
                if maxPixels > 0 {
                    self.lensNativeMaxPixels[lens] = maxPixels
                }
            }
            
            // 校準三顆實體鏡頭等效焦距基準 (13mm / 24mm / 100mm)
            self.calibratePhysicalLenses()
            
            // 鎖定超廣角鏡頭 Geometric Distortion Correction (GDC) 為穩定開啟，防止變焦時畸變校正網格晃動
            if let uw = self.physicalUltraWideDevice, uw.isGeometricDistortionCorrectionSupported {
                do {
                    try uw.lockForConfiguration()
                    uw.isGeometricDistortionCorrectionEnabled = true
                    uw.unlockForConfiguration()
                } catch {
                    print("[ProCamera] Failed to lock GDC on UW: \(error)")
                }
            }
            
            print("[CAMERA_MAX_ZOOM] uw=\(self.physicalUltraWideDevice?.maxAvailableVideoZoomFactor ?? -1) wide=\(self.physicalWideDevice?.maxAvailableVideoZoomFactor ?? -1) tele=\(self.physicalTeleDevice?.maxAvailableVideoZoomFactor ?? -1)")
            
            // 初始鏡頭：使用 48MP 主廣角實體鏡頭 (支援 24MP HEIF、48MP HEIF、48MP ProRAW 與手動曝光)
            guard let videoDevice = self.physicalWideDevice ?? self.physicalUltraWideDevice else {
                print("No back camera found.")
                return
            }
            
            self.currentDevice = videoDevice
            
            self.session.beginConfiguration()
            self.session.sessionPreset = .photo
            
            do {
                let input = try AVCaptureDeviceInput(device: videoDevice)
                if self.session.canAddInput(input) {
                    self.session.addInput(input)
                    self.videoDeviceInput = input
                }
                
                // 1. 照片輸出 (設定最高品質優先權、Apple ProRAW 與 24MP 延遲交付支援)
                if self.session.canAddOutput(self.photoOutput) {
                    self.session.addOutput(self.photoOutput)
                    self.photoOutput.maxPhotoQualityPrioritization = .quality
                    
                    if self.photoOutput.isAppleProRAWSupported {
                        self.photoOutput.isAppleProRAWEnabled = true
                    }
                    self.photoOutput.isAutoDeferredPhotoDeliveryEnabled = false
                }
                
                // 2. 鎖定鏡頭最大支援尺寸 (5712x4284 或 8064x6048) 與 ProRAW 管線
                self.configureBestFormatAndDimensions(for: videoDevice)
                
                // 3. 即時影像資料流輸出 (即時曝光直方圖 Histogram 與黑柔預覽)
                self.videoDataOutput.alwaysDiscardsLateVideoFrames = true
                self.videoDataOutput.videoSettings = [
                    kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_420YpCbCr8BiPlanarFullRange)
                ]
                if self.videoDataOutput.automaticallyConfiguresOutputBufferDimensions {
                    self.videoDataOutput.automaticallyConfiguresOutputBufferDimensions = false
                    self.videoDataOutput.deliversPreviewSizedOutputBuffers = true
                }
                self.videoDataOutput.setSampleBufferDelegate(self, queue: self.histogramQueue)
                if self.session.canAddOutput(self.videoDataOutput) {
                    self.session.addOutput(self.videoDataOutput)
                }
                if let conn = self.videoDataOutput.connection(with: .video) {
                    if conn.isVideoStabilizationSupported {
                        conn.preferredVideoStabilizationMode = .off
                    }
                }
                
                self.session.commitConfiguration()
                self.configureHardwareCameraControlsOnSessionQueue()
                
                // 設定初始 24mm 焦段與對焦模式
                let defaultMM = Int(round(self.wideBaseMM))
                self.sessionTargetFocalMM = defaultMM
                self.applyZoomAndFocusOnCurrentDevice(forMM: defaultMM, smoothRamp: false)
                
                self.session.startRunning()
                
                self.applyZoomAndFocusOnCurrentDevice(forMM: defaultMM, smoothRamp: false)
                self.observeZoomFactor(for: videoDevice)
                self.setupSessionLifecycleObservers()
                self.updateActivePhysicalLensIndicator(for: videoDevice)
                self.preloadRecentPhotos()
                
                DispatchQueue.main.async {
                    self.isSessionRunning = self.session.isRunning
                    self.currentAperture = videoDevice.lensAperture
                    if let layer = self.boundPreviewLayer {
                        self.setupRotationCoordinator(for: videoDevice, previewLayer: layer)
                    }
                    self.startStatusObserver()
                }
            } catch {
                print("Error setting up camera session: \(error)")
                self.session.commitConfiguration()
            }
        }
    }
    
    /// 監聽 App 返回前景或相機 Session 重啟事件，自動恢復至當前焦段與快門設定
    private func setupSessionLifecycleObservers() {
        NotificationCenter.default.removeObserver(self, name: UIApplication.didBecomeActiveNotification, object: nil)
        NotificationCenter.default.removeObserver(self, name: AVCaptureSession.didStartRunningNotification, object: session)
        
        NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self = self else { return }
            self.sessionQueue.async {
                if !self.session.isRunning {
                    self.session.startRunning()
                }
                self.setFocalLengthOnSessionQueue(mm: self.sessionTargetFocalMM, smoothRamp: false, fromHardwareSlider: false)
                if self.sessionShutterIndex > 0 {
                    self.applyShutterSpeedOnSessionQueue(index: self.sessionShutterIndex)
                }
            }
        }
        
        NotificationCenter.default.addObserver(
            forName: AVCaptureSession.didStartRunningNotification,
            object: session,
            queue: nil
        ) { [weak self] _ in
            guard let self = self else { return }
            self.sessionQueue.async {
                self.setFocalLengthOnSessionQueue(mm: self.sessionTargetFocalMM, smoothRamp: false, fromHardwareSlider: false)
                if self.sessionShutterIndex > 0 {
                    self.applyShutterSpeedOnSessionQueue(index: self.sessionShutterIndex)
                }
            }
        }
    }
    
    /// 為指定鏡頭選取支援原生 48MP (8064x6048) 與手動曝光的最佳 4:3 Format，並同步 ProRAW 與最高輸出解析度
    private func configureBestFormatAndDimensions(for device: AVCaptureDevice) {
        let proRawSupported = self.photoOutput.isAppleProRAWSupported
        if proRawSupported && !self.photoOutput.isAppleProRAWEnabled {
            self.photoOutput.isAppleProRAWEnabled = true
        }
        // 關閉延遲交付 (Deferred Photo Delivery)，直接由硬體輸出完整原生解析度，避免相簿暫存為 12MP 代理圖
        self.photoOutput.isAutoDeferredPhotoDeliveryEnabled = false
        
        // 核心關鍵修正：遍歷實體鏡頭支援的所有 Format，優先選取支援 8064x6048 (48MP) 的原生最高畫質 Format！
        // 若未顯式鎖定支援 48MP 的 format，AVCaptureSession 會預設回退至 12MP (4032x3024) 像素合併格式！
        var bestFormat: AVCaptureDevice.Format? = nil
        for fmt in device.formats {
            if fmt.supportedMaxPhotoDimensions.contains(where: { $0.width >= 8000 && $0.height >= 6000 }) {
                bestFormat = fmt
                break
            }
        }
        
        if let targetFormat = bestFormat {
            do {
                try device.lockForConfiguration()
                if device.activeFormat != targetFormat {
                    device.activeFormat = targetFormat
                }
                // 鎖定 GDC (Geometric Distortion Correction) 為穩定開啟，防止切換 Format 後網格晃動
                if device.isGeometricDistortionCorrectionSupported {
                    device.isGeometricDistortionCorrectionEnabled = true
                }
                device.unlockForConfiguration()
            } catch {
                print("[ProCamera] Failed to lock activeFormat for 48MP: \(error)")
            }
        }
        
        let dims = device.activeFormat.supportedMaxPhotoDimensions
        let maxSupported = dims.max(by: { (Int($0.width) * Int($0.height)) < (Int($1.width) * Int($1.height)) }) ?? CMVideoDimensions(width: 8064, height: 6048)
        let minSupported = dims.min(by: { (Int($0.width) * Int($0.height)) < (Int($1.width) * Int($1.height)) }) ?? maxSupported
        
        self.dim12MP = minSupported
        self.dim24MP = maxSupported
        self.dim48MP = maxSupported
        
        for d in dims {
            let mp = (Int(d.width) * Int(d.height)) / 1_000_000
            if mp >= 40 {
                self.dim48MP = d
                self.dim24MP = d
            } else if mp >= 10 {
                self.dim12MP = d
            }
        }
        
        // 鎖定輸出管線之最高解析度上限為 48MP (8064x6048)
        self.photoOutput.maxPhotoDimensions = self.dim48MP
        print("[PHOTO_OUTPUT] device=\(device.deviceType.rawValue) maxPhotoDimensions=\(self.photoOutput.maxPhotoDimensions.width)x\(self.photoOutput.maxPhotoDimensions.height), autoDeferred=\(self.photoOutput.isAutoDeferredPhotoDeliveryEnabled), proRaw=\(self.photoOutput.isAppleProRAWEnabled)")
        
        DispatchQueue.main.async {
            self.isProRAWSupported = proRawSupported
        }
    }
    
    private func calibratePhysicalLenses() {
        if #available(iOS 26.0, *) {
            if let uw = self.physicalUltraWideDevice, uw.nominalFocalLengthIn35mmFilm > 0 {
                self.ultraWideBaseMM = CGFloat(uw.nominalFocalLengthIn35mmFilm)
            }
            if let w = self.physicalWideDevice, w.nominalFocalLengthIn35mmFilm > 0 {
                self.wideBaseMM = CGFloat(w.nominalFocalLengthIn35mmFilm)
            }
            if let t = self.physicalTeleDevice, t.nominalFocalLengthIn35mmFilm > 0 {
                self.teleBaseMM = CGFloat(t.nominalFocalLengthIn35mmFilm)
            }
        }
        
        let uwMM = Int(round(self.ultraWideBaseMM))
        let wMM = Int(round(self.wideBaseMM))
        let w2xMM = wMM * 2
        let tMM = Int(round(self.teleBaseMM))
        let t2xMM = tMM * 2
        
        self.opticalStops = [uwMM, wMM, w2xMM, tMM, t2xMM]
        self.hardwareFocalPresetMMs = [26, uwMM, wMM, 28, 35, w2xMM, tMM, t2xMM]
        
        let updatedPresets: [FocalPreset] = [
            FocalPreset(mm: uwMM,  label: "\(uwMM)",  isOptical: true),
            FocalPreset(mm: wMM,   label: "\(wMM)",   isOptical: true),
            FocalPreset(mm: 28,    label: "28",       isOptical: false),
            FocalPreset(mm: 35,    label: "35",       isOptical: false),
            FocalPreset(mm: w2xMM, label: "\(w2xMM)", isOptical: true),
            FocalPreset(mm: tMM,   label: "\(tMM)",   isOptical: true),
            FocalPreset(mm: t2xMM, label: "\(t2xMM)", isOptical: true)
        ]
        
        DispatchQueue.main.async {
            self.focalPresets = updatedPresets
        }
    }
    
    // MARK: - 鏡頭選擇與零延遲切換
    
    /// 決定在指定焦段下應使用的 AVCaptureDevice：
    /// - 13mm 超廣角：physicalUltraWideDevice
    /// - 24mm ~ 48mm 廣角段：physicalWideDevice (原生支援 24MP HEIF、48MP HEIF、48MP ProRAW 與手動曝光)
    /// - 100mm ~ 200mm 長焦段：physicalTeleDevice (原生 48MP 感光元件，支援 24MP/48MP)
    /// 在 24mm~48mm 內切換 STD ↔ HI-RES 或 HEIF ↔ RAW 皆鎖定同一個實體廣角鏡頭，100% 達成 0ms 零閃爍！
    private func desiredCameraDevice(forMM mm: Int) -> AVCaptureDevice? {
        // 微距模式：強制調用超廣角鏡頭 (physicalUltraWideDevice) 進行 2.0x 數位裁切
        if (self.isMacroMode || self.sessionIsMacroMode) && mm == 26 {
            return self.physicalUltraWideDevice ?? self.physicalWideDevice
        }
        let wMM = Int(round(wideBaseMM))
        let tMM = Int(round(teleBaseMM))
        if mm < wMM {
            return self.physicalUltraWideDevice ?? self.physicalWideDevice
        } else if mm < tMM {
            return self.physicalWideDevice
        } else {
            return self.physicalTeleDevice ?? self.physicalWideDevice
        }
    }
    
    /// 當格式 (HEIF ↔ ProRAW) 或畫質模式 (STD ↔ HI-RES) 變更時，即時無縫切換合適硬體管線
    func handleQualityOrFormatChange() {
        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            let targetMM = self.sessionTargetFocalMM
            guard let targetDev = self.desiredCameraDevice(forMM: targetMM) else { return }
            
            if targetDev != self.currentDevice {
                let initialZoom = self.zoomFactor(forMM: CGFloat(targetMM), on: targetDev)
                self.switchCameraDeviceOnSessionQueue(to: targetDev, initialZoom: initialZoom)
                _ = self.applyZoomAndFocusOnCurrentDevice(forMM: targetMM, smoothRamp: false)
                if self.sessionShutterIndex > 0 {
                    self.applyShutterSpeedOnSessionQueue(index: self.sessionShutterIndex)
                }
            } else {
                self.configureBestFormatAndDimensions(for: targetDev)
            }
            
            self.updateUIStateAfterFocalChange(targetMM: targetMM, isOptical: self.opticalStops.contains(targetMM), didStartRamp: false)
        }
    }
    
    /// 計算指定焦段在特定實體鏡頭上的目標 videoZoomFactor (感光元件數位放大倍率)
    private func zoomFactor(forMM mm: CGFloat, on device: AVCaptureDevice) -> CGFloat {
        switch device.deviceType {
        case .builtInUltraWideCamera:
            // 26mm 微距：倍率完全精準為 2.0x，達到 48MP 感光元件 videoZoomFactorUpscaleThreshold 滿血 12MP 1:1 光學級採樣畫質
            return max(1.0, mm / max(1.0, ultraWideBaseMM))
        case .builtInWideAngleCamera:
            return max(1.0, mm / max(1.0, wideBaseMM))
        case .builtInTelephotoCamera:
            return max(1.0, mm / max(1.0, teleBaseMM))
        default:
            return 1.0
        }
    }
    
    /// 從當前實體鏡頭的 videoZoomFactor 反推等效 mm
    private func focalMM(forZoomFactor zoom: CGFloat, on device: AVCaptureDevice) -> Int {
        let rawMM: CGFloat
        switch device.deviceType {
        case .builtInUltraWideCamera:
            rawMM = ultraWideBaseMM * zoom
        case .builtInWideAngleCamera:
            rawMM = wideBaseMM * zoom
        case .builtInTelephotoCamera:
            rawMM = teleBaseMM * zoom
        default:
            rawMM = wideBaseMM * zoom
        }
        return Int(round(rawMM))
    }
    
    /// 若目標鏡頭與目前 Session 綁定的鏡頭不同，無縫切換 AVCaptureDeviceInput
    @discardableResult
    private func switchCameraDeviceIfNeededOnSessionQueue(forMM mm: Int) -> Bool {
        guard let targetDevice = desiredCameraDevice(forMM: mm) else { return false }
        guard targetDevice != currentDevice else { return false }
        let initialZoom = zoomFactor(forMM: CGFloat(mm), on: targetDevice)
        switchCameraDeviceOnSessionQueue(to: targetDevice, initialZoom: initialZoom)
        return true
    }
    
    /// 將指定鏡頭的曝光完全恢復為自動測光曝光 (AUTO)
    private func resetDeviceExposureToAuto(device: AVCaptureDevice) {
        do {
            try device.lockForConfiguration()
            device.activeVideoMinFrameDuration = .invalid
            device.activeVideoMaxFrameDuration = .invalid
            device.activeMaxExposureDuration = .invalid
            if device.isExposureModeSupported(.continuousAutoExposure) {
                device.exposureMode = .continuousAutoExposure
            }
            if device.isExposurePointOfInterestSupported {
                device.exposurePointOfInterest = CGPoint(x: 0.5, y: 0.5)
            }
            device.unlockForConfiguration()
        } catch {
            print("[ProCamera] Failed to reset exposure to auto: \(error)")
        }
    }
    
    /// 將指定鏡頭的白平衡完全恢復為自動連續白平衡 (AUTO)
    private func resetDeviceWhiteBalanceToAuto(device: AVCaptureDevice) {
        do {
            try device.lockForConfiguration()
            if device.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
                device.whiteBalanceMode = .continuousAutoWhiteBalance
            }
            device.unlockForConfiguration()
        } catch {
            print("[ProCamera] Failed to reset white balance to auto: \(error)")
        }
    }
    
    /// 底層切換 AVCaptureDeviceInput 並在同一 configuration 區塊內完成交接視野定位
    private func switchCameraDeviceOnSessionQueue(to targetDevice: AVCaptureDevice, initialZoom: CGFloat, onFirstFrameReady: (() -> Void)? = nil) {
        guard targetDevice != currentDevice else {
            onFirstFrameReady?()
            return
        }
        
        self.isLensSwitchInProgress = true
        self.newLensWarmupFramesRemaining = 6
        
        zoomObservation?.invalidate()
        zoomObservation = nil
        
        // 若鏡頭光圈發生變化，按通光量平方比 (F_new / F_old)^2 等效縮放標準測光積，防止切換鏡頭瞬間 EV 暴衝
        let oldAperture = currentDevice?.lensAperture ?? 0
        let newAperture = targetDevice.lensAperture
        if oldAperture > 0 && newAperture > 0 && abs(oldAperture - newAperture) > 0.05 {
            let apertureRatio = Double(newAperture / oldAperture)
            self.autoMeteredExposureProduct *= (apertureRatio * apertureRatio)
        }
        
        // 註冊即將接收的新鏡頭 uniqueID 與第一幀回呼 (注意：先不開 isAwaitingNewLensFirstFrame，等 commit 完成才開)
        self.awaitingNewLensDeviceID = targetDevice.uniqueID
        self.pendingPostSwitchAction = onFirstFrameReady
        self.isAwaitingNewLensFirstFrame = false
        
        // 0.50 秒安全超時保險，確保即便極端情況下硬體未產生第一幀也不會永久卡死遮罩
        let requestID = self.latestFocalRequestID
        sessionQueue.asyncAfter(deadline: .now() + 0.50) { [weak self] in
            guard let self = self, self.isLatestFocalRequest(requestID), self.isAwaitingNewLensFirstFrame else { return }
            self.isAwaitingNewLensFirstFrame = false
            self.awaitingNewLensDeviceID = nil
            self.isLensSwitchInProgress = false
            self.newLensWarmupFramesRemaining = 0
            self.dismissFreezeOverlay()
            let action = self.pendingPostSwitchAction
            self.pendingPostSwitchAction = nil
            action?()
        }
        
        do {
            let newInput = try AVCaptureDeviceInput(device: targetDevice)
            
            // 讀取切換前舊鏡頭當下的精準色溫與色調 (即定格快照遮罩之色彩基準)
            var preSwitchTT: AVCaptureDevice.WhiteBalanceTemperatureAndTintValues? = nil
            if let oldDevice = self.videoDeviceInput?.device {
                let currentGains = oldDevice.deviceWhiteBalanceGains
                if self.wbValid(currentGains) {
                    preSwitchTT = oldDevice.temperatureAndTintValues(for: currentGains)
                }
            }
            if preSwitchTT == nil, self.lastHUDKelvin > 0 {
                preSwitchTT = AVCaptureDevice.WhiteBalanceTemperatureAndTintValues(
                    temperature: Float(self.lastHUDKelvin),
                    tint: Float(self.currentWhiteBalanceTint)
                )
            }
            
            var preLockedGains: AVCaptureDevice.WhiteBalanceGains? = nil
            
            // 在同一個 configuration 區塊內完成：換鏡頭 + 選格式 + 預先定位倍率 + 預先鎖定截圖白平衡
            // → 只觸發一次 Session 重組，且新鏡頭第一幀就是正確焦段與截圖白平衡 (零黑屏、零閃爍)
            session.beginConfiguration()
            if let oldInput = self.videoDeviceInput {
                session.removeInput(oldInput)
                // 若當前鏡頭要被卸下，確保若處於 AUTO 快門狀態時恢復其曝光
                if self.sessionShutterIndex == 0 {
                    self.resetDeviceExposureToAuto(device: oldInput.device)
                }
                // 卸下舊鏡頭前，務必將其硬體白平衡恢復為連續自動白平衡，防止換回時硬體殘留手動鎖定
                self.resetDeviceWhiteBalanceToAuto(device: oldInput.device)
            }
            if session.canAddInput(newInput) {
                session.addInput(newInput)
                self.videoDeviceInput = newInput
                self.currentDevice = targetDevice
            } else if let oldInput = self.videoDeviceInput, session.canAddInput(oldInput) {
                session.addInput(oldInput)
            }
            
            if self.currentDevice == targetDevice {
                self.configureBestFormatAndDimensions(for: targetDevice)
                if let _ = try? targetDevice.lockForConfiguration() {
                    let minZoom = targetDevice.minAvailableVideoZoomFactor
                    let maxZoom = min(targetDevice.maxAvailableVideoZoomFactor, 16.0)
                    targetDevice.videoZoomFactor = max(minZoom, min(maxZoom, initialZoom))
                    if targetDevice.isGeometricDistortionCorrectionSupported {
                        targetDevice.isGeometricDistortionCorrectionEnabled = true
                    }
                    
                    // 核心關鍵：在新鏡頭加入 Session 前，先強制將其硬體白平衡鎖定在截圖當下的精準色溫與色調！
                    // 確保新鏡頭送出的第一幀與定格截圖遮罩 100% 零色差、無閃爍無延遲！
                    if let tt = preSwitchTT, targetDevice.isWhiteBalanceModeSupported(.locked) {
                        let raw = targetDevice.deviceWhiteBalanceGains(for: tt)
                        if let locked = self.wbNormalize(raw, maxGain: targetDevice.maxWhiteBalanceGain) {
                            targetDevice.setWhiteBalanceModeLocked(with: locked, completionHandler: nil)
                            preLockedGains = locked
                        }
                    }
                    
                    // 關鍵：新鏡頭加入時立即同步曝光模式與 EV 補償，避免未設置 bias 導致測光跳動
                    if self.sessionShutterIndex == 0 {
                        if targetDevice.isExposureModeSupported(.continuousAutoExposure) {
                            targetDevice.exposureMode = .continuousAutoExposure
                        }
                        let minEV = targetDevice.minExposureTargetBias
                        let maxEV = targetDevice.maxExposureTargetBias
                        let clampedEV = max(minEV + 0.01, min(maxEV - 0.01, self.currentEVBias))
                        targetDevice.setExposureTargetBias(clampedEV, completionHandler: nil)
                    } else {
                        let item = CameraManager.shutterSpeeds[self.sessionShutterIndex]
                        if let requestedSeconds = item.duration {
                            let format = targetDevice.activeFormat
                            let minDurSeconds = CMTimeGetSeconds(format.minExposureDuration)
                            let maxDurSeconds = CMTimeGetSeconds(format.maxExposureDuration)
                            let minISO = format.minISO
                            let maxISO = format.maxISO
                            let clampedSeconds = max(minDurSeconds * 1.01, min(maxDurSeconds * 0.995, requestedSeconds))
                            let safeDuration = CMTimeMakeWithSeconds(clampedSeconds, preferredTimescale: 1_000_000_000)
                            let standardProduct = max(0.00001, self.autoMeteredExposureProduct)
                            let targetProduct = standardProduct * pow(2.0, Double(self.currentEVBias))
                            let desiredISO = Float(targetProduct / clampedSeconds)
                            let safeISO = max(minISO + 0.5, min(maxISO - 0.5, desiredISO))
                            if targetDevice.isExposureModeSupported(.custom) {
                                targetDevice.setExposureModeCustom(duration: safeDuration, iso: safeISO, completionHandler: nil)
                            }
                        }
                    }
                    targetDevice.unlockForConfiguration()
                }
            }
            session.commitConfiguration()
            
            guard self.currentDevice == targetDevice else {
                self.isAwaitingNewLensFirstFrame = false
                self.awaitingNewLensDeviceID = nil
                self.isLensSwitchInProgress = false
                self.newLensWarmupFramesRemaining = 0
                self.dismissFreezeOverlay()
                return
            }
            
            // 新鏡頭已成功加入 Session！現在開啟等待新鏡頭的第一幀
            self.isAwaitingNewLensFirstFrame = true
            
            // 啟動鏡頭白平衡交接：以 preLockedGains 輸出與截圖遮罩 100% 零色差的第一幀，並確保新鏡頭白平衡基準純淨
            if let initialLocked = preLockedGains, let tt = preSwitchTT {
                self.startWhiteBalanceTransitionAfterLensSwitch(on: targetDevice, initialLockedGains: initialLocked, fromTT: tt)
            } else {
                let currentTempOffset = Float(self.relativeTempOffset)
                let currentTintOffset = Float(self.relativeTintOffset)
                self.wbApplyOnSessionQueue(tempOffset: currentTempOffset, tintOffset: currentTintOffset)
            }
            
            self.observeZoomFactor(for: targetDevice)
            self.updateActivePhysicalLensIndicator(for: targetDevice)
            
            DispatchQueue.main.async {
                if let layer = self.boundPreviewLayer {
                    self.setupRotationCoordinator(for: targetDevice, previewLayer: layer)
                }
            }
        } catch {
            print("[ProCamera] Failed to switch camera device: \(error)")
            session.commitConfiguration()
            self.isAwaitingNewLensFirstFrame = false
            self.awaitingNewLensDeviceID = nil
            self.isLensSwitchInProgress = false
            self.newLensWarmupFramesRemaining = 0
            self.dismissFreezeOverlay()
        }
    }
    
    // MARK: - 實體鏡頭切換防黑屏快照凍結遮罩
    
    /// 從即時 VideoDataOutput 取出最新一幀並轉為 UIImage (同步套用風格濾鏡與黑柔光暈效果，確保切換鏡頭與變焦時效果不中斷)
    private func captureCurrentPreviewSnapshot() -> UIImage? {
        pixelBufferLock.lock()
        guard let pb = self.latestPixelBuffer else {
            pixelBufferLock.unlock()
            return nil
        }
        
        let mistFraction = CGFloat(self.blackMistIntensity) / 100.0 * CameraManager.mistMaxStrength
        let filter = self.activeFilter
        let isCustomRenderActive = (filter != .standard || self.activeContrastStep != 0 || self.activeSaturationStep != 0 || mistFraction > 0)
        if isCustomRenderActive, let previewCG = self.renderRealtimePreview(from: pb, filter: filter, fraction: mistFraction) {
            pixelBufferLock.unlock()
            return UIImage(cgImage: previewCG)
        }
        
        let ciImage = CIImage(cvPixelBuffer: pb)
        pixelBufferLock.unlock()
        
        let targetColorSpace = ciImage.colorSpace ?? CGColorSpace(name: CGColorSpace.itur_709) ?? CameraManager.deviceRGBColorSpace
        guard let cgImage = self.ciContext.createCGImage(ciImage, from: ciImage.extent, format: .BGRA8, colorSpace: targetColorSpace) else {
            return nil
        }
        return UIImage(cgImage: cgImage)
    }
    
    /// 顯示靜態快照遮罩，精準覆蓋切換鏡頭時的全部黑屏時間
    private func showFreezeOverlay() {
        self.isLensSwitchInProgress = true
        self.newLensWarmupFramesRemaining = 6
        guard let snapshot = captureCurrentPreviewSnapshot() else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self = self, let container = self.previewContainerView else { return }
            
            self.snapshotOverlayView?.layer.removeAllAnimations()
            self.snapshotOverlayView?.removeFromSuperview()
            
            let overlay = UIImageView(image: snapshot)
            overlay.frame = container.bounds
            overlay.contentMode = .scaleAspectFit
            overlay.clipsToBounds = true
            overlay.alpha = 1.0
            overlay.transform = .identity // 遮罩完全靜止，不進行任何變焦位移，純粹覆蓋黑屏
            
            container.addSubview(overlay)
            self.snapshotOverlayView = overlay
        }
    }
    
    /// 當新鏡頭真正啟動並送出第一幀畫面時，淡出並移除定格遮罩
    private func dismissFreezeOverlay() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self, let overlay = self.snapshotOverlayView else { return }
            UIView.animate(
                withDuration: 0.16,
                delay: 0.02,
                options: [.curveEaseOut, .beginFromCurrentState],
                animations: {
                    overlay.alpha = 0.0
                },
                completion: { _ in
                    overlay.removeFromSuperview()
                    if self.snapshotOverlayView === overlay {
                        self.snapshotOverlayView = nil
                    }
                }
            )
        }
    }
    
    /// 更新動態島上方的「目前實際調用實體鏡頭」三圓圈指示器 (13 UW / 24 W / 100 T)
    private func updateActivePhysicalLensIndicator(for device: AVCaptureDevice) {
        let lensType: PhysicalLensType
        switch device.deviceType {
        case .builtInUltraWideCamera:
            lensType = .ultraWide
        case .builtInTelephotoCamera:
            lensType = .telephoto
        default:
            lensType = .wide
        }
        DispatchQueue.main.async {
            if self.activePhysicalLens != lensType {
                self.activePhysicalLens = lensType
            }
        }
    }
    
    private func observeZoomFactor(for device: AVCaptureDevice) {
        zoomObservation?.invalidate()
        
        zoomObservation = device.observe(\.videoZoomFactor, options: [.new]) { [weak self] dev, _ in
            guard let self = self else { return }
            guard !self.isAwaitingNewLensFirstFrame, self.pendingPostSwitchAction == nil else { return }
            
            let mm = self.focalMM(forZoomFactor: dev.videoZoomFactor, on: dev)
            let isOptical = self.opticalStops.contains(mm) || (self.sessionIsMacroMode && mm == 26)
            let isRamping = dev.isRampingVideoZoom
            self.updateActivePhysicalLensIndicator(for: dev)
            
            // 變焦滑行進行中：由 setFocalLength 統一驅動單次平滑數值滾動動畫，避免每幀高頻覆寫導致數字錯亂
            guard !isRamping else { return }
            
            DispatchQueue.main.async {
                self.pendingFocalMM = nil
                self.updateDisplayedMegapixels(forMM: mm)
                self.isOpticalStepActive = isOptical
                if isOptical && self.lastHapticMM != mm {
                    HapticService.shared.opticalDetent()
                    self.lastHapticMM = mm
                }
            }
        }
    }
    
    // MARK: - 畫面方向與 RotationCoordinator
    
    func bindPreviewLayer(_ previewLayer: AVCaptureVideoPreviewLayer, containerView: UIView? = nil) {
        self.boundPreviewLayer = previewLayer
        if let container = containerView {
            self.previewContainerView = container
        }
        if let conn = previewLayer.connection {
            if conn.isVideoStabilizationSupported {
                conn.preferredVideoStabilizationMode = .off
            }
        }
        if let device = currentDevice {
            setupRotationCoordinator(for: device, previewLayer: previewLayer)
        }
    }
    
    private func setupRotationCoordinator(for device: AVCaptureDevice, previewLayer: AVCaptureVideoPreviewLayer) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            let coordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: previewLayer)
            self.rotationCoordinator = coordinator
            
            self.applyPreviewRotation(angle: coordinator.videoRotationAngleForHorizonLevelPreview, previewLayer: previewLayer)
            self.applyCaptureRotation(angle: coordinator.videoRotationAngleForHorizonLevelCapture)
            
            self.previewRotationObservation = coordinator.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.new]) { [weak self] coord, _ in
                guard let self = self, let layer = self.boundPreviewLayer else { return }
                self.applyPreviewRotation(angle: coord.videoRotationAngleForHorizonLevelPreview, previewLayer: layer)
            }
            
            self.captureRotationObservation = coordinator.observe(\.videoRotationAngleForHorizonLevelCapture, options: [.new]) { [weak self] coord, _ in
                self?.applyCaptureRotation(angle: coord.videoRotationAngleForHorizonLevelCapture)
            }
        }
    }
    
    private func applyPreviewRotation(angle rawAngle: CGFloat, previewLayer: AVCaptureVideoPreviewLayer) {
        guard let connection = previewLayer.connection else { return }
        // 直向版面：整個介面在橫向視窗內旋轉 -90°，因此觀景窗畫面需額外 +90° 才能維持地平線水平
        let angle = isPortraitLayoutActive ? (rawAngle + 90).truncatingRemainder(dividingBy: 360) : rawAngle
        if connection.isVideoRotationAngleSupported(angle) {
            connection.videoRotationAngle = angle
        }
        // 即時影像串流 (videoDataOutput) 的旋轉角度必須 100% 鎖定與觀景窗 PreviewLayer 一致！
        // 這樣從 pixelBuffer 截取的即時快照定格才能與肉眼在螢幕上看到的畫面方向完美重合，
        // 不論使用者拿直（Portrait）、拿橫、或倒著拿，定格遮罩都絕不會轉錯邊！
        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            if let videoConn = self.videoDataOutput.connection(with: .video),
               videoConn.isVideoRotationAngleSupported(angle) {
                videoConn.videoRotationAngle = angle
            }
        }
    }
    
    private func applyCaptureRotation(angle: CGFloat) {
        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            // 照片方向一律以實體重力方向為準 (不受系統直向鎖定影響)，確保地平線永遠朝下
            let physicalAngle = PhysicalOrientationMonitor.shared.captureRotationAngle
            if let photoConn = self.photoOutput.connection(with: .video),
               photoConn.isVideoRotationAngleSupported(physicalAngle) {
                photoConn.videoRotationAngle = physicalAngle
            }
        }
    }
    
    /// 切換直向 / 橫向版面時呼叫：重新套用觀景窗與即時串流旋轉角度
    func setPortraitLayout(_ portrait: Bool) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self, self.isPortraitLayoutActive != portrait else { return }
            self.isPortraitLayoutActive = portrait
            if let layer = self.boundPreviewLayer, let coord = self.rotationCoordinator {
                self.applyPreviewRotation(angle: coord.videoRotationAngleForHorizonLevelPreview, previewLayer: layer)
            }
        }
    }
    
    // MARK: - iPhone 實體「相機控制 (Camera Control)」按鍵整合 (僅在右側 7 個預設焦段間切換)
    
    private func configureHardwareCameraControlsOnSessionQueue() {
        guard session.supportsControls else { return }
        
        for control in session.controls {
            session.removeControl(control)
        }
        
        // 1. 焦段選擇器：依序包含 26mm Macro, 13mm, 24mm, 28mm, 35mm, 48mm, 100mm, 200mm
        let titles = hardwareFocalPresetMMs.enumerated().map { (idx, mm) in
            (idx == 0 && mm == 26) ? "26mm Macro" : "\(mm)mm"
        }
        let focalPicker = AVCaptureIndexPicker("Lens", symbolName: "camera.aperture", localizedIndexTitles: titles)
        if self.isMacroMode || self.sessionIsMacroMode {
            focalPicker.selectedIndex = 0
        } else if let initialIdx = hardwareFocalPresetMMs.enumerated().dropFirst().min(by: { abs($0.element - currentFocalMM) < abs($1.element - currentFocalMM) })?.offset {
            focalPicker.selectedIndex = initialIdx
        }
        
        focalPicker.setActionQueue(sessionQueue) { [weak self] index in
            guard let self = self, index >= 0, index < self.hardwareFocalPresetMMs.count else { return }
            let targetMM = self.hardwareFocalPresetMMs[index]
            let isTargetMacro = (index == 0 && targetMM == 26)
            
            DispatchQueue.main.async {
                let oldMM = self.currentFocalMM
                self.selectedPresetMM = targetMM
                self.isMacroMode = isTargetMacro
                if oldMM != targetMM {
                    self.pendingFocalMM = targetMM
                    self.animateSteppedFocalLength(from: oldMM, to: targetMM)
                }
            }
            // 指令合併：快速滑動相機控制鍵時只執行最後停下的焦段
            let requestID = self.nextFocalRequestID()
            self.sessionQueue.async {
                guard self.isLatestFocalRequest(requestID) else { return }
                self.sessionIsMacroMode = isTargetMacro
                self.setFocalLengthOnSessionQueue(mm: targetMM, smoothRamp: true, fromHardwareSlider: true)
            }
        }
        
        if session.canAddControl(focalPicker) {
            session.addControl(focalPicker)
            self.focalLengthControlPicker = focalPicker
        }
        
        // 2. 曝光補償 EV 滑桿
        let evSlider = AVCaptureSlider("Exposure", symbolName: "plusminus.circle", in: -3.0...3.0, step: 0.1)
        evSlider.localizedValueFormat = "%@ EV"
        evSlider.prominentValues = [-2.0, -1.0, 0.0, 1.0, 2.0]
        evSlider.value = currentEVBias
        
        evSlider.setActionQueue(sessionQueue) { [weak self] newEV in
            self?.setExposureCompensationOnSessionQueue(ev: newEV, fromHardwareSlider: true)
        }
        
        if session.canAddControl(evSlider) {
            session.addControl(evSlider)
            self.evControlSlider = evSlider
        }
        
        session.setControlsDelegate(self, queue: sessionQueue)
    }
    
    // MARK: - 即時 ISO / 光圈 / 快門 / 實體鏡頭狀態監控
    
    private func startStatusObserver() {
        statusTimer?.invalidate()
        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self = self, let device = self.currentDevice else { return }
            
            // 鏡頭切換中、變焦動畫進行中或新鏡頭前幾幀測光尚未收斂，保持現有 UI 狀態，絕不讀取未收斂的浮動數據
            guard !self.isLensSwitchInProgress && self.newLensWarmupFramesRemaining == 0 else { return }
            if device.isRampingVideoZoom { return }
            
            let iso = device.iso
            let durationSeconds = CMTimeGetSeconds(device.exposureDuration)
            let aperture = device.lensAperture
            let isAuto = (self.selectedShutterIndex == 0)
            
            if isAuto && durationSeconds > 0 && iso > 0 {
                let format = device.activeFormat
                let minISO = format.minISO
                let maxISO = format.maxISO
                let minDur = CMTimeGetSeconds(format.minExposureDuration)
                let maxDur = CMTimeGetSeconds(format.maxExposureDuration)
                
                let offset = device.exposureTargetOffset
                let targetEV = self.currentEVBias
                
                // 感光元件當前相對於 0.0 標準測光的真實 EV 值 = targetEV + offset
                let actualEV = targetEV + offset
                
                // 只有在 offset 仍在合理測光範圍內時，才更新標準 0.0 測光曝光積
                if abs(offset) < 3.5 {
                    self.autoMeteredExposureProduct = durationSeconds * Double(iso) * pow(2.0, -Double(actualEV))
                }
                
                // 核心關鍵：在 AUTO 模式下，相機具備連續自動曝光 (AE)，會動態調節快門與 ISO。
                // 只有當相機達到硬體極限 (快門或 ISO 達到上限/下限) 且依然無法達到目標曝光時，才是真正的太暗或太亮！
                // 徹底杜絕切換鏡頭或變焦過程中 AE 正在平滑收斂時，因暫態 offset 誤判為過曝/欠曝而造成 EV 數字亂跳！
                let isHitDarkCeiling = (iso >= maxISO * 0.90 || durationSeconds >= maxDur * 0.70) && offset < -0.45
                let isHitBrightFloor = (iso <= minISO * 1.15 || durationSeconds <= minDur * 1.30) && offset > 0.45
                let outOfRange = isHitDarkCeiling || isHitBrightFloor
                
                if self.isExposureOutOfRange != outOfRange {
                    self.isExposureOutOfRange = outOfRange
                }
                
                // 若無法維持手動設定的 EV，顯示感光元件相對於 0.0 的真實實際 EV；若在範圍內，顯示使用者設定值
                let displayEV = outOfRange ? actualEV : targetEV
                if abs(self.actualExposureEV - displayEV) >= 0.1 {
                    self.actualExposureEV = displayEV
                }
            } else if !isAuto && durationSeconds > 0 {
                // 快門優先模式：定期在 sessionQueue 上動態校正 ISO 並計算實際 EV
                self.sessionQueue.async { [weak self] in
                    guard let self = self, let dev = self.currentDevice, self.sessionShutterIndex > 0 else { return }
                    self.adjustExposureInShutterPriority(on: dev)
                }
            }
            
            self.updateActivePhysicalLensIndicator(for: device)
            
            // 只有數值真正發生有意義變化 (>= 2.0 ISO) 才發布，避免微小感光雜訊頻繁引起畫面重新佈局
            if iso > 0, abs(self.currentISO - iso) >= 2.0 {
                self.currentISO = iso
            }
            if aperture > 0, abs(self.currentAperture - aperture) >= 0.05 {
                self.currentAperture = aperture
            }
            if isAuto && durationSeconds > 0 {
                let text: String
                if durationSeconds < 0.8 {
                    let denom = max(1, Int(round(1.0 / durationSeconds)))
                    text = "1/\(denom)"
                } else {
                    text = String(format: "%.1fs", durationSeconds)
                }
                if self.currentShutterText != text {
                    self.currentShutterText = text
                }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        statusTimer = timer
    }
    
    /// 快門優先 (S-PRI) 模式：動態根據環境測光調整 ISO，並偵測是否過曝或欠曝 (超出感光元件動態極限)
    private func adjustExposureInShutterPriority(on device: AVCaptureDevice) {
        guard self.sessionShutterIndex > 0, device.exposureMode == .custom else { return }
        guard !self.isLensSwitchInProgress && self.newLensWarmupFramesRemaining == 0 else { return }
        if device.isRampingVideoZoom { return }
        
        let format = device.activeFormat
        let minISO = format.minISO
        let maxISO = format.maxISO
        let currentISO = device.iso
        let currentDur = max(0.00001, CMTimeGetSeconds(device.exposureDuration))
        let offset = device.exposureTargetOffset
        let targetEV = self.currentEVBias
        
        // 若測光在有效範圍內，動態更新標準 0.0 測光曝光積
        if abs(offset) < 3.5 {
            let currentActualFromMeter = targetEV + offset
            self.autoMeteredExposureProduct = (currentDur * Double(currentISO)) * pow(2.0, -Double(currentActualFromMeter))
        }
        
        let standardProduct = max(0.00001, self.autoMeteredExposureProduct)
        let targetProduct = standardProduct * pow(2.0, Double(targetEV))
        
        // 計算維持 targetEV 所需要的 idealISO
        let idealISO = Float(targetProduct / currentDur)
        let safeISO = max(minISO, min(maxISO, idealISO))
        
        // 感光元件在 safeISO 與 currentDur 下實際達成的曝光積
        let actualProduct = currentDur * Double(safeISO)
        // 感光元件相對於 0.0 標準測光的真實實際 EV
        let actualEV = Float(log2(max(0.00001, actualProduct / standardProduct)))
        
        // 判斷是否無法維持在使用者設定的 EV 值:
        // 在快門優先下，只有當 idealISO 超出感光元件的上限或下限時，才視為超限！
        let isUnderExposed = idealISO > maxISO * 1.08
        let isOverExposed = idealISO < minISO * 0.92
        let outOfRange = isUnderExposed || isOverExposed
        
        if abs(safeISO - currentISO) >= 2.0 {
            do {
                try device.lockForConfiguration()
                device.setExposureModeCustom(duration: AVCaptureDevice.currentExposureDuration, iso: safeISO, completionHandler: nil)
                device.unlockForConfiguration()
            } catch {
                print("[ProCamera S-PRI] Failed to update ISO: \(error)")
            }
        }
        
        DispatchQueue.main.async {
            if self.isExposureOutOfRange != outOfRange {
                self.isExposureOutOfRange = outOfRange
            }
            let displayEV = outOfRange ? actualEV : targetEV
            if abs(self.actualExposureEV - displayEV) >= 0.1 {
                self.actualExposureEV = displayEV
            }
            if abs(self.currentISO - safeISO) >= 2.0 {
                self.currentISO = safeISO
            }
        }
    }
    
    // MARK: - 焦段、微距與實體鏡頭鎖定控制
    
    /// 切換超廣角 26mm 微距 (Macro) 模式
    func toggleMacroMode(smoothRamp: Bool = true) {
        let uwMM = Int(round(self.ultraWideBaseMM))
        if self.isMacroMode {
            // 退出微距 -> 平滑縮回 13mm 超廣角
            self.isMacroMode = false
            self.selectedPresetMM = uwMM
            self.sessionQueue.async { [weak self] in
                self?.sessionIsMacroMode = false
            }
            self.setFocalLength(mm: uwMM, smoothRamp: smoothRamp)
        } else {
            // 進入微距 -> 超廣角鏡頭平滑放大至 26mm 裁切 (2.0x 光學級微距，最高 12MP)
            self.isMacroMode = true
            self.selectedPresetMM = 26
            self.sessionQueue.async { [weak self] in
                self?.sessionIsMacroMode = true
            }
            self.setFocalLength(mm: 26, smoothRamp: smoothRamp)
        }
    }
    
    /// 處理右側焦段按鈕點擊：13mm 再次點擊可在 13mm ↔ 26mm 微距之間無縫切換
    func handleFocalPresetTap(_ preset: FocalPreset, smoothRamp: Bool = true) {
        let uwMM = Int(round(self.ultraWideBaseMM))
        if preset.mm == uwMM {
            if (self.selectedPresetMM == uwMM && !self.isMacroMode) || (self.selectedPresetMM == 26 && self.isMacroMode) {
                // 已在 13mm 或 26mm 微距時點擊 -> 切換微距與超廣角
                self.toggleMacroMode(smoothRamp: true)
            } else if self.isMacroMode {
                // 在微距模式下點擊超廣角 -> 切回 13mm
                self.toggleMacroMode(smoothRamp: true)
            } else {
                // 從其他焦段切換至 13mm 超廣角
                self.isMacroMode = false
                self.selectedPresetMM = uwMM
                self.sessionQueue.async { [weak self] in self?.sessionIsMacroMode = false }
                self.setFocalLength(mm: uwMM, smoothRamp: smoothRamp)
            }
        } else {
            // 點擊其他焦段 (例如 24, 28, 35, 48, 100, 200) -> 退出微距並切換
            if self.isMacroMode {
                self.isMacroMode = false
                self.sessionQueue.async { [weak self] in self?.sessionIsMacroMode = false }
            }
            self.selectedPresetMM = preset.mm
            self.setFocalLength(mm: preset.mm, smoothRamp: true)
        }
    }
    
    private var focalStepTask: Task<Void, Never>? = nil
    
    /// 依使用者反饋精準計算過渡步進：
    /// 約每 15~25mm 一步，最多 2~3 個過渡步，最後停在目標值。
    /// 徹底解決「13到100只有百位數變/1不變」與「100到200只改百位數」的問題，
    /// 同時消除 1mm 過於密集的雜亂感，完美結合字符輪軸的機械滾動美學。
    private func calculateFocalSteps(from start: Int, to end: Int) -> [Int] {
        let diff = end - start
        let absDiff = abs(diff)
        guard absDiff > 0 else { return [end] }
        
        let numSteps: Int
        if absDiff <= 8 {
            // 小跨度 (例如 24->28mm)：直接 1 步到達
            numSteps = 1
        } else if absDiff <= 20 {
            // 中小跨度 (例如 13->24, 24->13, 13->26, 26->13, 28->35, 35->48)：
            // 1 個中間步 + 目標 (共 2 步，每步約 6~12mm)
            numSteps = 2
        } else if absDiff <= 55 {
            // 中等跨度 (例如 24->48, 48->24, 48->100)：
            // 2 個中間步 + 目標 (共 3 步，每步約 15~20mm)
            numSteps = 3
        } else {
            // 大跨度 (例如 13->100, 100->200, 24->100, 13->200)：
            // 3 個中間步 + 目標 (最多 3 個過渡步，共 4 步，每步約 25~30mm)
            numSteps = 4
        }
        
        var steps: [Int] = []
        for i in 1..<numSteps {
            let progress = Double(i) / Double(numSteps)
            let val = Int(round(Double(start) + Double(diff) * progress))
            if let last = steps.last {
                if (diff > 0 && val > last) || (diff < 0 && val < last) {
                    steps.append(val)
                }
            } else if val != start {
                steps.append(val)
            }
        }
        if steps.last != end {
            steps.append(end)
        }
        return steps
    }
    
    /// 驅動字符輪軸依 1~3 個順暢過渡步滾動至目標值
    func animateSteppedFocalLength(from startMM: Int, to endMM: Int) {
        focalStepTask?.cancel()
        
        let isCountingDown = (endMM < startMM)
        self.isFocalCountingDown = isCountingDown
        
        guard startMM != endMM else {
            self.currentFocalMM = endMM
            return
        }
        
        let steps = calculateFocalSteps(from: startMM, to: endMM)
        let stepCount = steps.count
        
        let stepDuration: Double
        let stepIntervalNs: UInt64
        
        switch stepCount {
        case 1:
            stepDuration = 0.22
            stepIntervalNs = 220_000_000
        case 2:
            stepDuration = 0.12
            stepIntervalNs = 125_000_000
        case 3:
            stepDuration = 0.09
            stepIntervalNs = 95_000_000
        default:
            stepDuration = 0.075
            stepIntervalNs = 78_000_000
        }
        
        self.focalStepAnimationDuration = stepDuration
        
        if stepCount == 1 {
            self.currentFocalMM = endMM
            return
        }
        
        focalStepTask = Task { @MainActor [weak self] in
            for (idx, target) in steps.enumerated() {
                if Task.isCancelled { break }
                self?.currentFocalMM = target
                if idx < stepCount - 1 {
                    try? await Task.sleep(nanoseconds: stepIntervalNs)
                }
            }
            guard !Task.isCancelled else { return }
            self?.currentFocalMM = endMM
            self?.focalStepTask = nil
        }
    }
    
    func setFocalLength(mm: Int, smoothRamp: Bool = true) {
        let oldMM = self.currentFocalMM
        if smoothRamp && oldMM != mm {
            if Thread.isMainThread {
                self.pendingFocalMM = mm
                self.animateSteppedFocalLength(from: oldMM, to: mm)
            } else {
                DispatchQueue.main.async {
                    self.pendingFocalMM = mm
                    self.animateSteppedFocalLength(from: oldMM, to: mm)
                }
            }
        } else if !smoothRamp {
            self.focalStepTask?.cancel()
            if Thread.isMainThread {
                self.pendingFocalMM = nil
                self.currentFocalMM = mm
            } else {
                DispatchQueue.main.async {
                    self.pendingFocalMM = nil
                    self.currentFocalMM = mm
                }
            }
        }
        // 指令合併：連續快速點擊多個焦段時，只執行「最後一次」的指令，不會把中間的每一個都依序做完
        let requestID = nextFocalRequestID()
        sessionQueue.async { [weak self] in
            guard let self = self, self.isLatestFocalRequest(requestID) else { return }
            self.setFocalLengthOnSessionQueue(mm: mm, smoothRamp: smoothRamp, fromHardwareSlider: false)
        }
    }
    
    private func applyZoomAndFocusOnCurrentDevice(forMM clampedMM: Int, smoothRamp: Bool) -> Bool {
        guard let device = currentDevice else { return false }
        let rawZoom = zoomFactor(forMM: CGFloat(clampedMM), on: device)
        var didStartRamp = false
        
        do {
            try device.lockForConfiguration()
            
            let minZoom = device.minAvailableVideoZoomFactor
            let maxZoom = min(device.maxAvailableVideoZoomFactor, 16.0)
            let targetZoom = max(minZoom, min(maxZoom, rawZoom))
            
            if smoothRamp && abs(device.videoZoomFactor - targetZoom) > 0.02 {
                // 變焦速率設定為 3.8：0.22~0.28 秒內平滑無縫變焦到位，硬體 60fps 滿幀零卡頓，兼顧數字滾動動畫
                let rate: Float = 3.8
                device.ramp(toVideoZoomFactor: targetZoom, withRate: rate)
                didStartRamp = true
            } else {
                device.cancelVideoZoomRamp()
                device.videoZoomFactor = targetZoom
            }
            
            if device.isGeometricDistortionCorrectionSupported && !device.isGeometricDistortionCorrectionEnabled {
                device.isGeometricDistortionCorrectionEnabled = true
            }
            
            if self.isContinuousAF && device.isFocusModeSupported(.continuousAutoFocus) {
                if device.focusMode != .continuousAutoFocus {
                    device.focusMode = .continuousAutoFocus
                }
            } else if !self.isContinuousAF && device.isFocusModeSupported(.autoFocus) {
                if device.focusMode != .autoFocus {
                    device.focusMode = .autoFocus
                }
            }
            
            // 若目前是 AUTO 快門模式，但硬體感光元件處於 custom 手動曝光殘留狀態，立即強制重設回連續自動曝光！
            if self.sessionShutterIndex == 0 && device.exposureMode == .custom {
                device.activeVideoMinFrameDuration = .invalid
                device.activeVideoMaxFrameDuration = .invalid
                device.activeMaxExposureDuration = .invalid
                if device.isExposureModeSupported(.continuousAutoExposure) {
                    device.exposureMode = .continuousAutoExposure
                }
            }
            
            if abs(self.currentEVBias) > 0.01 {
                let minEV = device.minExposureTargetBias
                let maxEV = device.maxExposureTargetBias
                let clampedEV = max(minEV + 0.01, min(maxEV - 0.01, self.currentEVBias))
                device.setExposureTargetBias(clampedEV, completionHandler: nil)
            }
            
            device.unlockForConfiguration()
        } catch {
            print("[ProCamera] Failed to apply zoom/focus: \(error)")
        }
        
        return didStartRamp
    }
    
    private func setFocalLengthOnSessionQueue(mm: Int, smoothRamp: Bool, fromHardwareSlider: Bool) {
        let minMM = Int(round(ultraWideBaseMM))
        let maxMM = Int(round(teleBaseMM * 2.0))
        let clampedMM = max(minMM, min(maxMM, mm))
        let isOptical = opticalStops.contains(clampedMM) || (self.sessionIsMacroMode && clampedMM == 26)
        self.sessionTargetFocalMM = clampedMM
        
        // 若使用者從實體按鍵滾輪轉動離開 26mm，自動解除微距標記
        if fromHardwareSlider && self.sessionIsMacroMode && clampedMM != 26 {
            self.sessionIsMacroMode = false
            DispatchQueue.main.async {
                self.isMacroMode = false
                self.selectedPresetMM = clampedMM
            }
        }
        
        if !fromHardwareSlider, let picker = focalLengthControlPicker {
            if self.sessionIsMacroMode && clampedMM == 26 {
                if picker.selectedIndex != 0 { picker.selectedIndex = 0 }
            } else if let closestIdx = hardwareFocalPresetMMs.enumerated().dropFirst().min(by: { abs($0.element - clampedMM) < abs($1.element - clampedMM) })?.offset {
                if picker.selectedIndex != closestIdx {
                    picker.selectedIndex = closestIdx
                }
            }
        }
        
        guard let currentDev = self.currentDevice,
              let targetDev = desiredCameraDevice(forMM: clampedMM) else { return }
        
        let isDifferentLens = (targetDev != currentDev)
        
        let requestID = self.latestFocalRequestID
        
        if !isDifferentLens {
            // 同一顆鏡頭內 (包含超廣角 13mm ↔ 26mm 微距，或實體廣角 24mm~48mm)：
            // 全程直接硬體連續平滑 ramp，60fps 零卡頓、零凍結、零 Session 重建，動畫 100% 完整放大到位銜接！
            let didStartRamp = applyZoomAndFocusOnCurrentDevice(forMM: clampedMM, smoothRamp: smoothRamp)
            updateUIStateAfterFocalChange(targetMM: clampedMM, isOptical: isOptical, didStartRamp: didStartRamp)
            if didStartRamp {
                let currentZoom = currentDev.videoZoomFactor
                let rawZoom = zoomFactor(forMM: CGFloat(clampedMM), on: currentDev)
                let logRatio = abs(log2(max(0.01, Double(rawZoom / max(0.01, currentZoom)))))
                let rampDuration = max(0.20, logRatio / 3.8)
                self.sessionQueue.asyncAfter(deadline: .now() + rampDuration + 0.08) { [weak self] in
                    guard let self = self, self.isLatestFocalRequest(requestID) else { return }
                    self.updateUIStateAfterFocalChange(targetMM: clampedMM, isOptical: isOptical, didStartRamp: false)
                }
            }
            return
        }
        
        // 跨不同實體鏡頭連續變焦過渡 (Multi-Camera Continuous Zoom Transition)
        let currentMM = focalMM(forZoomFactor: currentDev.videoZoomFactor, on: currentDev)
        let isZoomingIn = (clampedMM > currentMM)
        
        if smoothRamp {
            if isZoomingIn {
                // 【拉近變焦 Zoom In】：例如 13mm -> 24mm，或 24mm/48mm -> 100mm
                // 1. 先在當前廣角鏡頭流暢推鏡放大，讓使用者清楚看到完整的拉近縮放動畫！
                let startZoom = currentDev.videoZoomFactor
                let zoomRatio = CGFloat(clampedMM) / CGFloat(max(1, currentMM))
                let rampTarget = min(currentDev.maxAvailableVideoZoomFactor, startZoom * zoomRatio)
                print("[ZOOM_IN_DEBUG] dev=\(currentDev.deviceType.rawValue) currentMM=\(currentMM) clampedMM=\(clampedMM) startZoom=\(startZoom) rampTarget=\(rampTarget) maxZoom=\(currentDev.maxAvailableVideoZoomFactor)")
                
                let logRatio = log2(max(1.0, Double(rampTarget / max(0.01, startZoom))))
                // 變焦速率設定在硬體最佳區間 (5.0 ~ 7.5)，確保大跨度推鏡 (如 13mm -> 100mm) 與小跨度皆俐落流暢到位
                let rampRate = min(7.5, Float(max(5.0, logRatio / 0.35)))
                
                // 清理先前的 ramp 監聽
                self.zoomInRampObservation?.invalidate()
                self.zoomInRampObservation = nil
                
                var hasHandledCompletion = false
                
                let finishZoomInTransition: () -> Void = { [weak self, weak currentDev] in
                    guard let self = self, !hasHandledCompletion, self.isLatestFocalRequest(requestID) else { return }
                    hasHandledCompletion = true
                    self.zoomInRampObservation?.invalidate()
                    self.zoomInRampObservation = nil
                    
                    // 關鍵修正：等待 0.08 秒 (約 3~4 幀)，讓感光元件將已 100% 到達目標視野 (24mm/100mm) 的影格完整輸出至 latestPixelBuffer
                    self.sessionQueue.asyncAfter(deadline: .now() + 0.08) { [weak self] in
                        guard let self = self, self.isLatestFocalRequest(requestID) else { return }
                        
                        // 縮放動畫完全抵達目標視野，截取定格遮罩 (絕對 1:1 精準對齊 24mm/100mm 視野，絕不縮小回 20mm)
                        self.showFreezeOverlay()
                        
                        let initialZoomOnTarget = self.zoomFactor(forMM: CGFloat(clampedMM), on: targetDev)
                        self.switchCameraDeviceOnSessionQueue(to: targetDev, initialZoom: initialZoomOnTarget) { [weak self] in
                            guard let self = self, self.isLatestFocalRequest(requestID) else { return }
                            _ = self.applyZoomAndFocusOnCurrentDevice(forMM: clampedMM, smoothRamp: false)
                            if self.sessionShutterIndex > 0 { self.applyShutterSpeedOnSessionQueue(index: self.sessionShutterIndex) }
                            self.updateUIStateAfterFocalChange(targetMM: clampedMM, isOptical: isOptical, didStartRamp: false)
                        }
                    }
                }
                
                if abs(startZoom - rampTarget) > 0.03 {
                    // 核心關鍵：透過 KVO 監聽 isRampingVideoZoom，直到硬體真正抵達目標倍率才交接，不再使用盲猜的提早計時器，且絕不調用 cancelVideoZoomRamp 中途截斷！
                    self.zoomInRampObservation = currentDev.observe(\.isRampingVideoZoom, options: [.new]) { [weak self] dev, _ in
                        guard let self = self else { return }
                        if !dev.isRampingVideoZoom {
                            self.sessionQueue.async {
                                finishZoomInTransition()
                            }
                        }
                    }
                    
                    do {
                        try currentDev.lockForConfiguration()
                        currentDev.ramp(toVideoZoomFactor: rampTarget, withRate: rampRate)
                        currentDev.unlockForConfiguration()
                    } catch {
                        print("[ProCamera ZoomRamp] error: \(error)")
                    }
                    
                    // 保險防護計時器：給予足夠餘裕 (最少 0.90 秒)，保證絕不在大跨度變焦 (如 13mm -> 100mm) 中途誤觸發截斷
                    let estimatedDuration = Double(logRatio / Double(rampRate))
                    let safetyTimeout = max(0.90, estimatedDuration * 1.5 + 0.35)
                    self.sessionQueue.asyncAfter(deadline: .now() + safetyTimeout) {
                        finishZoomInTransition()
                    }
                } else {
                    finishZoomInTransition()
                }
                
                updateUIStateAfterFocalChange(targetMM: clampedMM, isOptical: isOptical, didStartRamp: true)
                return
            } else {
                // 【拉遠變焦 Zoom Out】：例如 100mm/200mm -> 24mm/48mm，或 24mm -> 13mm
                // 1. 先截取當前長焦/廣角畫面並定格遮罩 (遮罩完全靜止)，遮蓋整個切換黑屏週期
                self.showFreezeOverlay()
                
                let matchingZoomOnTarget = self.zoomFactor(forMM: CGFloat(currentMM), on: targetDev)
                let finalZoom = self.zoomFactor(forMM: CGFloat(clampedMM), on: targetDev)
                
                // 2. 切換至目標廣角鏡頭，初始倍率定位在與長焦相同的交接視野 (matchingZoom)
                self.switchCameraDeviceOnSessionQueue(to: targetDev, initialZoom: matchingZoomOnTarget) { [weak self, weak targetDev] in
                    guard let self = self, let targetDev = targetDev, self.isLatestFocalRequest(requestID) else { return }
                    
                    // 3. 在新鏡頭第一幀送達 (黑屏遮罩淡出) 的瞬間，在 sessionQueue 上流暢執行拉遠 rampDown 到目標廣角焦段
                    let logRatio = log2(max(1.0, Double(matchingZoomOnTarget / max(0.01, finalZoom))))
                    let rampRate = min(7.5, Float(max(4.5, logRatio / 0.35)))
                    
                    do {
                        try targetDev.lockForConfiguration()
                        targetDev.ramp(toVideoZoomFactor: finalZoom, withRate: rampRate)
                        if self.isContinuousAF && targetDev.isFocusModeSupported(.continuousAutoFocus) {
                            targetDev.focusMode = .continuousAutoFocus
                        }
                        targetDev.unlockForConfiguration()
                    } catch {
                        print("[ProCamera ZoomRamp] error: \(error)")
                    }
                    if self.sessionShutterIndex > 0 { self.applyShutterSpeedOnSessionQueue(index: self.sessionShutterIndex) }
                    
                    // 估算 rampDown 耗時，安全設置回呼保證 UI 最終焦段狀態與按鍵選取 100% 同步
                    let rampTime = max(0.20, Double(logRatio / Double(rampRate)))
                    self.sessionQueue.asyncAfter(deadline: .now() + rampTime + 0.15) { [weak self] in
                        guard let self = self, self.isLatestFocalRequest(requestID) else { return }
                        self.updateUIStateAfterFocalChange(targetMM: clampedMM, isOptical: isOptical, didStartRamp: false)
                    }
                }
                
                self.updateUIStateAfterFocalChange(targetMM: clampedMM, isOptical: isOptical, didStartRamp: true)
                return
            }
        } else {
            self.showFreezeOverlay()
            let finalZoom = zoomFactor(forMM: CGFloat(clampedMM), on: targetDev)
            switchCameraDeviceOnSessionQueue(to: targetDev, initialZoom: finalZoom) { [weak self] in
                guard let self = self, self.isLatestFocalRequest(requestID) else { return }
                _ = self.applyZoomAndFocusOnCurrentDevice(forMM: clampedMM, smoothRamp: false)
                if self.sessionShutterIndex > 0 { self.applyShutterSpeedOnSessionQueue(index: self.sessionShutterIndex) }
                self.updateUIStateAfterFocalChange(targetMM: clampedMM, isOptical: isOptical, didStartRamp: false)
            }
            updateUIStateAfterFocalChange(targetMM: clampedMM, isOptical: isOptical, didStartRamp: false)
        }
    }
    
    private func updateUIStateAfterFocalChange(targetMM: Int, isOptical: Bool, didStartRamp: Bool) {
        if let dev = self.currentDevice {
            self.updateActivePhysicalLensIndicator(for: dev)
        }
        DispatchQueue.main.async {
            self.updateDisplayedMegapixels(forMM: targetMM)
            if didStartRamp {
                self.pendingFocalMM = targetMM
            } else {
                self.pendingFocalMM = nil
                if self.focalStepTask == nil && self.currentFocalMM != targetMM {
                    self.currentFocalMM = targetMM
                }
                self.isOpticalStepActive = isOptical
                if isOptical && self.lastHapticMM != targetMM {
                    HapticService.shared.opticalDetent()
                    self.lastHapticMM = targetMM
                }
            }
        }
    }
    
    // MARK: - 快門速度控制 (綁定實體光學鏡頭，支援真正 1/8000s ~ 1s 手動快門，亮暗環境皆不受限)
    
    func applyShutterSpeed(index: Int) {
        // 指令合併：滑動快門滾輪時只套用最後停下的快門值，避免一路切換造成鏡頭來回跳動
        let requestID = nextShutterRequestID()
        sessionQueue.async { [weak self] in
            guard let self = self, self.isLatestShutterRequest(requestID) else { return }
            self.applyShutterSpeedOnSessionQueue(index: index)
        }
    }
    
    private func applyShutterSpeedOnSessionQueue(index: Int) {
        guard index >= 0, index < CameraManager.shutterSpeeds.count else { return }
        let item = CameraManager.shutterSpeeds[index]
        let wasManual = self.sessionShutterIndex > 0
        self.sessionShutterIndex = index
        let targetMM = self.sessionTargetFocalMM
        
        // 若切回 AUTO 快門，先將當前實體鏡頭恢復為自動曝光再切回虛擬三鏡頭
        if item.duration == nil, wasManual {
            if let prevDev = self.currentDevice {
                self.resetDeviceExposureToAuto(device: prevDev)
            }
            // 預防性重設所有已註冊的實體鏡頭，確保換鏡頭時不殘留手動曝光設定
            if let uw = self.physicalUltraWideDevice { self.resetDeviceExposureToAuto(device: uw) }
            if let w = self.physicalWideDevice { self.resetDeviceExposureToAuto(device: w) }
            if let t = self.physicalTeleDevice { self.resetDeviceExposureToAuto(device: t) }
        }
        
        // 只有 AUTO ↔ 手動 之間切換時才需要換鏡頭 (手動快門值之間切換不會換鏡頭)，
        // 且一律以 session 端的目標焦段為準，不會被變焦過程中的中間焦段帶偏
        let didSwitch = switchCameraDeviceIfNeededOnSessionQueue(forMM: targetMM)
        if didSwitch {
            _ = applyZoomAndFocusOnCurrentDevice(forMM: targetMM, smoothRamp: false)
        }
        
        guard let device = currentDevice else { return }
        
        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }
            
            if let requestedSeconds = item.duration {
                let format = device.activeFormat
                let minDurSeconds = CMTimeGetSeconds(format.minExposureDuration)
                let maxDurSeconds = CMTimeGetSeconds(format.maxExposureDuration)
                let minISO = format.minISO
                let maxISO = format.maxISO
                
                guard minDurSeconds > 0, maxDurSeconds > minDurSeconds, maxISO > minISO else { return }
                
                let clampedSeconds = max(minDurSeconds * 1.01, min(maxDurSeconds * 0.995, requestedSeconds))
                let rawCMTime = CMTimeMakeWithSeconds(clampedSeconds, preferredTimescale: 1_000_000_000)
                let safeDuration = CMTimeMinimum(CMTimeMaximum(rawCMTime, format.minExposureDuration), format.maxExposureDuration)
                
                // 解除預設 30fps / 60fps 的幀率鎖定，允許感光元件在慢速快門 (1/15s ~ 1s) 自動降低幀率以完整曝光 1 秒
                device.activeVideoMinFrameDuration = .invalid
                device.activeVideoMaxFrameDuration = .invalid
                
                // 根據場景測光量與 EV 補償計算目標 ISO (明確傳入數值，絕不使用 autoISO 避免被限制在 1/120s)
                let currentDur = max(0.00001, CMTimeGetSeconds(device.exposureDuration))
                let currentISOVal = max(minISO, min(maxISO, device.iso))
                let offset = max(-4.0, min(4.0, device.exposureTargetOffset))
                // 若當前曝光偏移仍在可量測範圍內，以實時測光動態更新基準曝光量
                // (切換鏡頭中或剛換上的鏡頭尚未完成測光，沿用等效縮放後的測光值)
                if !didSwitch && abs(offset) < 3.5 && !self.isLensSwitchInProgress && self.newLensWarmupFramesRemaining == 0 {
                    let currentActualFromMeter = self.currentEVBias + offset
                    self.autoMeteredExposureProduct = (currentDur * Double(currentISOVal)) * pow(2.0, -Double(currentActualFromMeter))
                }
                
                let standardProduct = max(0.00001, self.autoMeteredExposureProduct)
                let targetProduct = standardProduct * pow(2.0, Double(self.currentEVBias))
                let desiredISO = Float(targetProduct / clampedSeconds)
                let safeISO = max(minISO, min(maxISO, desiredISO))
                
                let actualProduct = clampedSeconds * Double(safeISO)
                // 感光元件相對於 0.0 標準測光的真實實際 EV
                let actualEV = Float(log2(max(0.00001, actualProduct / standardProduct)))
                let isUnderExposed = desiredISO > maxISO * 1.08
                let isOverExposed = desiredISO < minISO * 0.92
                let outOfRange = isUnderExposed || isOverExposed
                let displayEV = outOfRange ? actualEV : self.currentEVBias
                
                if device.isExposureModeSupported(.custom) {
                    device.setExposureModeCustom(duration: safeDuration, iso: safeISO) { _ in
                        let actualSec = CMTimeGetSeconds(device.exposureDuration)
                        print("[ProCamera CustomShutter] Requested=\(requestedSeconds)s Actual=\(actualSec)s ISO=\(device.iso)")
                    }
                }
                
                DispatchQueue.main.async {
                    self.currentShutterText = item.title
                    self.currentISO = safeISO
                    self.isExposureOutOfRange = outOfRange
                    self.actualExposureEV = displayEV
                }
            } else {
                // AUTO 快門模式
                device.activeVideoMinFrameDuration = .invalid
                device.activeVideoMaxFrameDuration = .invalid
                device.activeMaxExposureDuration = .invalid
                if device.isExposureModeSupported(.continuousAutoExposure) {
                    device.exposureMode = .continuousAutoExposure
                }
                
                DispatchQueue.main.async {
                    self.currentShutterText = "AUTO"
                    self.isExposureOutOfRange = false
                    self.actualExposureEV = self.currentEVBias
                }
            }
        } catch {
            print("Failed to set shutter speed: \(error)")
        }
    }
    
    // MARK: - 曝光補償
    
    func setExposureCompensation(ev: Float) {
        sessionQueue.async { [weak self] in
            self?.setExposureCompensationOnSessionQueue(ev: ev, fromHardwareSlider: false)
        }
    }
    
    private func setExposureCompensationOnSessionQueue(ev: Float, fromHardwareSlider: Bool) {
        guard let device = currentDevice else { return }
        let minEV = device.minExposureTargetBias
        let maxEV = device.maxExposureTargetBias
        let clampedEV = max(minEV + 0.01, min(maxEV - 0.01, ev))
        
        if !fromHardwareSlider, let slider = evControlSlider {
            slider.value = max(-3.0, min(3.0, clampedEV))
        }
        
        do {
            try device.lockForConfiguration()
            device.setExposureTargetBias(clampedEV, completionHandler: nil)
            device.unlockForConfiguration()
            
            DispatchQueue.main.async {
                self.currentEVBias = clampedEV
                if fromHardwareSlider {
                    self.hardwareEVBias = clampedEV
                }
            }
            
            // 若目前處於手動快門模式，根據新的 EV 補償同步微調 ISO
            if self.sessionShutterIndex > 0 {
                self.applyShutterSpeedOnSessionQueue(index: self.sessionShutterIndex)
            }
        } catch {
            print("Failed to set EV bias: \(error)")
        }
    }
    
    // MARK: - 風格模式：白平衡與黑柔濾鏡調節
    
    // MARK: - 風格濾鏡切換控制 (在風格模式下左右滑動切換)
    
    // MARK: - 風格濾鏡切換控制 (在風格模式下左右滑動切換)
    
    /// 往右切換到下一個濾鏡 (在風格模式下手指往左滑)
    func nextFilter() {
        let all = CameraFilter.allCases
        guard let idx = all.firstIndex(of: activeFilter), idx < all.count - 1 else { return }
        setFilter(all[idx + 1])
        HapticService.shared.opticalDetent()
    }
    
    /// 往左切換到上一個濾鏡 (在風格模式下手指往右滑，一路滑回最左邊回到標準顏色)
    func previousFilter() {
        let all = CameraFilter.allCases
        guard let idx = all.firstIndex(of: activeFilter), idx > 0 else { return }
        let target = all[idx - 1]
        setFilter(target)
        if target == .standard {
            HapticService.shared.buttonTap()
        } else {
            HapticService.shared.opticalDetent()
        }
    }
    
    func setFilter(_ filter: CameraFilter) {
        guard self.activeFilter != filter else { return }
        if filter != .standard && self.isProRAWMode {
            self.isProRAWMode = false
        }
        self.activeFilter = filter
    }
    
    func resetFilter() {
        self.setFilter(.standard)
    }
    
    // MARK: - 對比度與飽和度微調控制 (預覽窗左側飽和度 / 右側對比度上下滑動)
    
    func increaseContrast() {
        guard activeContrastStep < 5 else { return }
        activeContrastStep += 1
        HapticService.shared.opticalDetent()
    }
    
    func decreaseContrast() {
        guard activeContrastStep > -5 else { return }
        activeContrastStep -= 1
        HapticService.shared.opticalDetent()
    }
    
    func increaseSaturation() {
        guard activeSaturationStep < 5 else { return }
        activeSaturationStep += 1
        HapticService.shared.opticalDetent()
    }
    
    func decreaseSaturation() {
        guard activeSaturationStep > -5 else { return }
        activeSaturationStep -= 1
        HapticService.shared.opticalDetent()
    }
    
    /// 重設對比度與飽和度為 0 (共用回復按鈕)
    func resetToneAdjustments() {
        guard activeContrastStep != 0 || activeSaturationStep != 0 else { return }
        activeContrastStep = 0
        activeSaturationStep = 0
        HapticService.shared.buttonTap()
    }
    
    func setRelativeTemperatureOffset(offset: Int, index: Int) {
        self.relativeTempOffset = offset
        self.relativeTempIndex = index
        self.updateWhiteBalanceMode()
    }
    
    func setRelativeTintOffset(offset: Int, index: Int) {
        self.relativeTintOffset = offset
        self.relativeTintIndex = index
        self.updateWhiteBalanceMode()
    }
    
    func resetWhiteBalanceToAuto() {
        self.relativeTempOffset = 0
        self.relativeTintOffset = 0
        self.relativeTempIndex = CameraManager.defaultTempIndex
        self.relativeTintIndex = CameraManager.defaultTintIndex
        self.updateWhiteBalanceMode()
    }
    
    private func updateWhiteBalanceMode() {
        let dT = Float(self.relativeTempOffset)
        let dTint = Float(self.relativeTintOffset)
        let isAuto = (self.relativeTempOffset == 0 && self.relativeTintOffset == 0)
        if self.isAutoWhiteBalance != isAuto {
            self.isAutoWhiteBalance = isAuto
        }
        sessionQueue.async { [weak self] in
            self?.wbApplyOnSessionQueue(tempOffset: dT, tintOffset: dTint)
        }
    }
    
    // MARK: 白平衡 Bias 引擎 (以原廠 AWB 為基準的相對偏移)
    //
    // 設計重點：
    // 1. 進入 Bias 時先「快照」原廠 AWB 增益 (G_auto)，之後所有調整都是 G_auto 的乘法偏移，
    //    不再經過「增益 → 色溫/色調 → 增益」的來回換算，因此色調不會自己亂跑，也不會產生正回饋振盪。
    // 2. 色溫 / 色調偏移以「比值」施加：G = G_tracked × g(T+ΔT, tint+Δtint) / g(T, tint)。
    // 3. 場景變化以 Gray World 統計的「相對變化量」(阻尼 + 限幅 + 低通) 追蹤，不讀取已套用增益的畫面。
    // 4. 所有裝置操作都在 sessionQueue，進入 lockForConfiguration 前一律做增益範圍檢查，避免例外或卡死。
    
    private func wbValid(_ g: AVCaptureDevice.WhiteBalanceGains) -> Bool {
        return g.redGain.isFinite && g.greenGain.isFinite && g.blueGain.isFinite &&
               g.redGain > 0.0001 && g.greenGain > 0.0001 && g.blueGain > 0.0001
    }
    
    /// 正規化：最小通道 = 1.0，並限制於 [1, maxGain]
    private func wbNormalize(_ g: AVCaptureDevice.WhiteBalanceGains, maxGain: Float) -> AVCaptureDevice.WhiteBalanceGains? {
        guard wbValid(g) else { return nil }
        let m = min(g.redGain, min(g.greenGain, g.blueGain))
        var out = AVCaptureDevice.WhiteBalanceGains()
        out.redGain = max(1.0, min(maxGain, g.redGain / m))
        out.greenGain = max(1.0, min(maxGain, g.greenGain / m))
        out.blueGain = max(1.0, min(maxGain, g.blueGain / m))
        return out
    }
    
    private func wbGains(_ device: AVCaptureDevice, kelvin: Float, tint: Float) -> AVCaptureDevice.WhiteBalanceGains? {
        guard kelvin.isFinite, tint.isFinite else { return nil }
        let k = max(2000.0, min(10000.0, kelvin))
        let t = max(-100.0, min(100.0, tint))
        let raw = device.deviceWhiteBalanceGains(for: AVCaptureDevice.WhiteBalanceTemperatureAndTintValues(temperature: k, tint: t))
        return wbNormalize(raw, maxGain: device.maxWhiteBalanceGain)
    }
    
    private func wbBiasedGains(_ device: AVCaptureDevice, tracked: AVCaptureDevice.WhiteBalanceGains) -> AVCaptureDevice.WhiteBalanceGains? {
        let cur = device.temperatureAndTintValues(for: tracked)
        guard let g0 = wbGains(device, kelvin: cur.temperature, tint: cur.tint),
              let g1 = wbGains(device, kelvin: cur.temperature + wbTempOffsetQ, tint: cur.tint + wbTintOffsetQ) else { return nil }
        var out = AVCaptureDevice.WhiteBalanceGains()
        out.redGain = tracked.redGain * g1.redGain / g0.redGain
        out.greenGain = tracked.greenGain * g1.greenGain / g0.greenGain
        out.blueGain = tracked.blueGain * g1.blueGain / g0.blueGain
        return wbNormalize(out, maxGain: device.maxWhiteBalanceGain)
    }
    
    private func wbBeginBias(_ device: AVCaptureDevice) -> Bool {
        let maxGain = device.maxWhiteBalanceGain
        
        // 核心關鍵：優先採用未受手動色偏污染的真實環境 AWB 基準 (Neutral AWB Baseline)
        // 徹底根除在 +3000 與 -3000 之間拖曳時滑過 0 刻度導致基準被殘留色偏污染抵銷成 +-0 的問題！
        let auto: AVCaptureDevice.WhiteBalanceGains
        if let clean = self.neutralAWBGains[device.uniqueID] {
            auto = clean
        } else {
            // 確保目前是原廠連續自動白平衡，才能讀到真實的 AWB 增益
            if device.whiteBalanceMode != .continuousAutoWhiteBalance,
               device.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance),
               (try? device.lockForConfiguration()) != nil {
                device.whiteBalanceMode = .continuousAutoWhiteBalance
                device.unlockForConfiguration()
            }
            guard let cur = wbNormalize(device.deviceWhiteBalanceGains, maxGain: maxGain) else { return false }
            self.neutralAWBGains[device.uniqueID] = cur
            auto = cur
        }
        
        wbAutoGains = auto
        wbTrackedGains = auto
        let gw = device.grayWorldDeviceWhiteBalanceGains
        wbReferenceGray = wbValid(gw) ? gw : nil
        wbSnapshotDeviceID = device.uniqueID
        wbPhase = .biased
        return true
    }
    
    private func wbPush(_ device: AVCaptureDevice) {
        guard let tracked = wbTrackedGains,
              let gains = wbBiasedGains(device, tracked: tracked) else { return }
        do {
            try device.lockForConfiguration()
            if device.isWhiteBalanceModeSupported(.locked) {
                device.setWhiteBalanceModeLocked(with: gains, completionHandler: nil)
            }
            device.unlockForConfiguration()
        } catch {
            print("[ProCamera] WB lock failed: \(error)")
            return
        }
        let tt = device.temperatureAndTintValues(for: gains)
        let kelvin = Int(round(tt.temperature))
        let tintShown = Int(wbTintOffsetQ)
        if abs(kelvin - lastHUDKelvin) >= 8 || tintShown != currentWhiteBalanceTint {
            lastHUDKelvin = kelvin
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                if self.currentWhiteBalanceKelvin != kelvin { self.currentWhiteBalanceKelvin = kelvin }
                if self.currentWhiteBalanceTint != tintShown { self.currentWhiteBalanceTint = tintShown }
            }
        }
    }
    
    private func wbApplyOnSessionQueue(tempOffset: Float, tintOffset: Float) {
        wbTempOffsetQ = tempOffset
        wbTintOffsetQ = tintOffset
        guard let device = self.currentDevice else { return }
        
        if tempOffset == 0 && tintOffset == 0 {
            wbPhase = .auto
            wbAutoGains = nil
            wbReferenceGray = nil
            wbTrackedGains = nil
            wbSnapshotDeviceID = nil
            self.lastAWBUnlockTime = CACurrentMediaTime()
            if device.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance),
               (try? device.lockForConfiguration()) != nil {
                device.whiteBalanceMode = .continuousAutoWhiteBalance
                device.unlockForConfiguration()
            }
            return
        }
        
        if wbPhase != .biased || wbSnapshotDeviceID != device.uniqueID {
            guard wbBeginBias(device) else { return }
        }
        wbPush(device)
    }
    
    /// 鏡頭交接專用：新鏡頭在 configuration 區塊已預先鎖定於舊鏡頭切換前的白平衡色彩，
    /// 若處於 AUTO 模式，待第一幀抵達且遮罩開始淡出後 (約 0.18s) 平滑恢復為連續自動白平衡；
    /// 若處於手動偏移模式，則已於第一幀精準鎖定使用者指定的偏移色溫，同步設定新鏡頭之 neutralAWB 基準。
    private func startWhiteBalanceTransitionAfterLensSwitch(
        on targetDevice: AVCaptureDevice,
        initialLockedGains: AVCaptureDevice.WhiteBalanceGains,
        fromTT: AVCaptureDevice.WhiteBalanceTemperatureAndTintValues
    ) {
        self.wbTransitionToken += 1
        let currentToken = self.wbTransitionToken
        self.isWBRamping = true
        
        let isAuto = self.isAutoWhiteBalance || (self.relativeTempOffset == 0 && self.relativeTintOffset == 0)
        
        if isAuto {
            // AUTO 模式：在新鏡頭第一幀送達且遮罩開始淡出後 (約 0.18s)，解鎖恢復為連續自動白平衡
            sessionQueue.asyncAfter(deadline: .now() + 0.18) { [weak self, weak targetDevice] in
                guard let self = self, let device = targetDevice,
                      self.wbTransitionToken == currentToken,
                      self.currentDevice == device else { return }
                do {
                    try device.lockForConfiguration()
                    if device.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
                        device.whiteBalanceMode = .continuousAutoWhiteBalance
                    }
                    device.unlockForConfiguration()
                } catch {}
                self.isWBRamping = false
                self.wbPhase = .auto
                self.lastAWBUnlockTime = CACurrentMediaTime()
            }
            return
        }
        
        // 偏移模式：新鏡頭在加入 Session 時已精準鎖定於使用者指定的目標白平衡 (零黑屏、零延遲、零跳動)
        self.isWBRamping = false
        
        let dT = Float(self.relativeTempOffset)
        let dTint = Float(self.relativeTintOffset)
        let neutralTemp = max(2000.0, min(10000.0, fromTT.temperature - dT))
        let neutralTint = max(-100.0, min(100.0, fromTT.tint - dTint))
        
        let targetNeutral = self.neutralAWBGains[targetDevice.uniqueID] ?? self.wbGains(targetDevice, kelvin: neutralTemp, tint: neutralTint) ?? initialLockedGains
        self.neutralAWBGains[targetDevice.uniqueID] = targetNeutral
        self.wbAutoGains = targetNeutral
        self.wbTrackedGains = targetNeutral
        self.wbSnapshotDeviceID = targetDevice.uniqueID
        self.wbPhase = .biased
        
        let tt = targetDevice.temperatureAndTintValues(for: initialLockedGains)
        let kelvin = Int(round(tt.temperature))
        let tintShown = Int(self.wbTintOffsetQ)
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            if self.currentWhiteBalanceKelvin != kelvin { self.currentWhiteBalanceKelvin = kelvin }
            if self.currentWhiteBalanceTint != tintShown { self.currentWhiteBalanceTint = tintShown }
        }
    }
    
    /// 在 sessionQueue 以約 2.5Hz 追蹤場景變化 (僅在 Bias 模式下)
    private func wbTickOnSessionQueue() {
        guard wbPhase == .biased, let device = self.currentDevice else { return }
        if self.isWBRamping { return }
        if device.uniqueID != wbSnapshotDeviceID {
            // 切換鏡頭後新鏡頭重新依當前色溫色調偏移量建立快照並套用，絕不重置 UI
            let currentTempOffset = Float(self.relativeTempOffset)
            let currentTintOffset = Float(self.relativeTintOffset)
            if currentTempOffset != 0 || currentTintOffset != 0 {
                guard wbBeginBias(device) else { return }
                wbPush(device)
            } else {
                wbPhase = .auto
                return
            }
        }
        if wbReferenceGray == nil {
            let gw = device.grayWorldDeviceWhiteBalanceGains
            if wbValid(gw) {
                wbReferenceGray = gw
            }
        }
        guard let auto = wbAutoGains, let ref = wbReferenceGray, let tracked = wbTrackedGains else { return }
        let gw = device.grayWorldDeviceWhiteBalanceGains
        guard wbValid(gw) else { return }
        
        // 場景相對變化量：阻尼 (指數 0.7) + 限幅 [0.7, 1.4]，避免 Gray World 極端場景誤判造成色偏
        func damp(_ now: Float, _ base: Float) -> Float {
            return max(0.7, min(1.4, powf(now / base, 0.7)))
        }
        var target = AVCaptureDevice.WhiteBalanceGains()
        target.redGain = auto.redGain * damp(gw.redGain, ref.redGain)
        target.greenGain = auto.greenGain * damp(gw.greenGain, ref.greenGain)
        target.blueGain = auto.blueGain * damp(gw.blueGain, ref.blueGain)
        guard let tn = wbNormalize(target, maxGain: device.maxWhiteBalanceGain) else { return }
        
        let a: Float = 0.12
        var blended = AVCaptureDevice.WhiteBalanceGains()
        blended.redGain = tracked.redGain + (tn.redGain - tracked.redGain) * a
        blended.greenGain = tracked.greenGain + (tn.greenGain - tracked.greenGain) * a
        blended.blueGain = tracked.blueGain + (tn.blueGain - tracked.blueGain) * a
        guard let nb = wbNormalize(blended, maxGain: device.maxWhiteBalanceGain) else { return }
        
        let delta = max(abs(nb.redGain - tracked.redGain) / tracked.redGain,
                        max(abs(nb.greenGain - tracked.greenGain) / tracked.greenGain,
                            abs(nb.blueGain - tracked.blueGain) / tracked.blueGain))
        guard delta >= 0.006 else { return } // 死區：場景穩定時不重複寫入裝置
        wbTrackedGains = nb
        wbPush(device)
    }
    
    /// 無級黑柔：level 為 0...10 的連續刻度位置 (10 = 100%)
    func setBlackMistLevel(_ level: CGFloat) {
        let clamped = max(0, min(10, level))
        let pct = Int(round(clamped * 10.0))
        let idx = Int(round(clamped))
        if self.blackMistIntensity != pct { self.blackMistIntensity = pct }
        if self.blackMistIndex != idx { self.blackMistIndex = idx }
    }
    
    func setBlackMist(index: Int) {
        self.blackMistIndex = index
        self.blackMistIntensity = index * 10
    }
    
    func resetBlackMist() {
        self.blackMistIndex = 0
        self.blackMistIntensity = 0
    }
    
    /// 黑柔濾鏡 (Black Pro-Mist) 高光漫射光暈生成：
    /// 高光提取 (Soft-knee Threshold) -> 雙層高斯模糊 (核心 + 寬域) -> 依強度加權相加。
    /// 回傳的是「純光暈層」(暗部為 0)，以 Screen 疊加回原圖，暗部與中間調完全不受影響。
    private func makeMistGlow(from input: CIImage, fraction f: CGFloat) -> CIImage? {
        let extent = input.extent
        let maxDim = max(extent.width, extent.height)
        
        // 1. 高光提取：threshold 隨強度下降 (0.58 -> 0.42)，越強越多中高調區域參與漫射
        let t: CGFloat = 0.58 - 0.16 * f
        let k: CGFloat = 1.0 / (1.0 - t)
        let b: CGFloat = -t * k
        let extract = input.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: k, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: k, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: k, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
            "inputBiasVector": CIVector(x: b, y: b, z: b, w: 0)
        ]).applyingFilter("CIColorClamp", parameters: [
            "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 0),
            "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1)
        ]).clampedToExtent()
        
        // 2. 雙層高斯模糊
        let coreSigma = Double(maxDim * (0.006 + 0.008 * f))
        let wideSigma = Double(maxDim * (0.020 + 0.030 * f))
        let core = extract.applyingGaussianBlur(sigma: coreSigma).cropped(to: extent)
        let wide = extract.applyingGaussianBlur(sigma: wideSigma).cropped(to: extent)
        
        // 3. 依強度加權 (100% 時光暈非常明顯)
        func scaled(_ img: CIImage, _ g: CGFloat) -> CIImage {
            return img.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: g, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: g, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: g, w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1)
            ])
        }
        let coreScaled = scaled(core, 1.10 * f)
        let wideScaled = scaled(wide, 1.90 * f)
        return coreScaled.applyingFilter("CIAdditionCompositing", parameters: [kCIInputBackgroundImageKey: wideScaled])
            .cropped(to: extent)
    }
    
    /// 黑柔濾鏡 (照片)：光暈在縮小尺寸計算後放大，再以 Screen 疊加回完整解析度原圖
    func applyBlackMistFilter(to inputImage: UIImage, intensity: Int) -> UIImage {
        guard intensity > 0, let ciInput = CIImage(image: inputImage) else { return inputImage }
        let f = CGFloat(intensity) / 100.0 * CameraManager.mistMaxStrength
        let extent = ciInput.extent
        
        let workWidth: CGFloat = 1400.0
        let s = min(1.0, workWidth / max(extent.width, extent.height))
        let small = ciInput.transformed(by: CGAffineTransform(scaleX: s, y: s))
        guard let glowSmall = makeMistGlow(from: small, fraction: f) else { return inputImage }
        let glowFull = glowSmall
            .transformed(by: CGAffineTransform(scaleX: 1.0 / s, y: 1.0 / s))
            .clampedToExtent()
            .cropped(to: extent)
        
        guard let output = glowFull.applyingFilter("CIScreenBlendMode", parameters: [kCIInputBackgroundImageKey: ciInput]) as CIImage?,
              let cgImage = self.ciContext.createCGImage(output, from: extent) else {
            return inputImage
        }
        return UIImage(cgImage: cgImage, scale: inputImage.scale, orientation: inputImage.imageOrientation)
    }
    
    /// 觀景窗即時預覽：以真實光學順序合成「黑柔高光光暈 -> 風格濾鏡與調色階梯」，回傳不透明影像覆蓋於預覽層
    fileprivate func renderRealtimePreview(from pixelBuffer: CVPixelBuffer, filter: CameraFilter, fraction f: CGFloat) -> CGImage? {
        let rawCI = CIImage(cvPixelBuffer: pixelBuffer)
        let rawExtent = rawCI.extent
        let s = min(1.0, 1280.0 / max(rawExtent.width, rawExtent.height))
        let base = rawCI.transformed(by: CGAffineTransform(scaleX: s, y: s))
        let baseExt = base.extent
        
        // 取得相機硬體串流之原生色彩空間 (ITU-R BT.709 或 Display P3)，維持與 AVCaptureVideoPreviewLayer 100% 相同之伽瑪與對比
        let targetColorSpace = rawCI.colorSpace ?? CGColorSpace(name: CGColorSpace.itur_709) ?? CameraManager.deviceRGBColorSpace
        
        // 1. 光學黑柔漫射階段 (優先作用於原始光學訊號)
        var opticalCI = base
        if f > 0 {
            let gs: CGFloat = 0.25
            let tiny = base.transformed(by: CGAffineTransform(scaleX: gs, y: gs))
            guard let glowTiny = makeMistGlow(from: tiny, fraction: f) else {
                let out = filter.apply(to: base, contrastStep: activeContrastStep, saturationStep: activeSaturationStep).cropped(to: baseExt)
                return ciContext.createCGImage(out, from: baseExt, format: .BGRA8, colorSpace: targetColorSpace)
            }
            let glow = glowTiny
                .transformed(by: CGAffineTransform(scaleX: 1.0 / gs, y: 1.0 / gs))
                .clampedToExtent()
                .cropped(to: baseExt)
            if let misted = glow.applyingFilter("CIScreenBlendMode", parameters: [kCIInputBackgroundImageKey: base]) as CIImage? {
                opticalCI = misted
            }
        }
        
        // 2. 色彩風格與對比/飽和度調色階段 (施加於光學影像上)
        let gradedCI = filter.apply(to: opticalCI, contrastStep: activeContrastStep, saturationStep: activeSaturationStep).cropped(to: baseExt)
        return ciContext.createCGImage(gradedCI, from: baseExt, format: .BGRA8, colorSpace: targetColorSpace)
    }
    
    // MARK: - AF-C 連續自動對焦與 AF-S 單次對焦
    
    private func applyFocusMode() {
        sessionQueue.async { [weak self] in
            guard let self = self, let device = self.currentDevice else { return }
            do {
                try device.lockForConfiguration()
                if self.isContinuousAF && device.isFocusModeSupported(.continuousAutoFocus) {
                    device.focusMode = .continuousAutoFocus
                    if device.isFocusPointOfInterestSupported {
                        device.focusPointOfInterest = CGPoint(x: 0.5, y: 0.5)
                    }
                } else if !self.isContinuousAF && device.isFocusModeSupported(.autoFocus) {
                    device.focusMode = .autoFocus
                }
                device.unlockForConfiguration()
            } catch {
                print("Failed to set focus mode: \(error)")
            }
        }
    }
    
    func setFocus(at normalizedPoint: CGPoint, viewPoint: CGPoint) {
        // 檢查如果對焦框還在顯示中，且使用者再次點擊對焦框內部，直接作為快門觸發拍照！
        if let currentPt = self.focusPoint {
            let dx = abs(viewPoint.x - currentPt.x)
            let dy = abs(viewPoint.y - currentPt.y)
            // 對焦框尺寸為 54x54，半徑約 27pt；取 38pt 寬容判定範圍方便手指精準盲操
            if dx <= 38 && dy <= 38 {
                DispatchQueue.main.async { [weak self] in
                    guard let self = self else { return }
                    self.focusBoxHideTimer?.invalidate()
                    self.focusBoxHideTimer = nil
                    withAnimation(.easeOut(duration: 0.15)) {
                        self.focusPoint = nil
                    }
                }
                self.capturePhoto()
                return
            }
        }
        
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            HapticService.shared.buttonTap()
            self.focusPoint = viewPoint
            self.isPointFocusActive = true
            
            self.autoFocusResetTimer?.invalidate()
            self.focusBoxHideTimer?.invalidate()
            // 對焦框延長至 1.0 秒後淡出 (延後 0.2 秒以利使用者有充裕時間點擊對焦框作為快門拍照)
            self.focusBoxHideTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: false) { [weak self] _ in
                guard let self = self else { return }
                withAnimation(.easeOut(duration: 0.2)) {
                    self.focusPoint = nil
                }
            }
            if self.isContinuousAF {
                // AF-C 模式下 3 秒後自動恢復全畫面連續對焦
                self.autoFocusResetTimer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: false) { [weak self] _ in
                    guard let self = self else { return }
                    self.isPointFocusActive = false
                    self.applyFocusMode()
                }
            }
        }
        
        sessionQueue.async { [weak self] in
            guard let self = self, let device = self.currentDevice else { return }
            do {
                try device.lockForConfiguration()
                if device.isFocusPointOfInterestSupported {
                    device.focusPointOfInterest = normalizedPoint
                    if self.isContinuousAF && device.isFocusModeSupported(.continuousAutoFocus) {
                        device.focusMode = .continuousAutoFocus
                    } else if device.isFocusModeSupported(.autoFocus) {
                        device.focusMode = .autoFocus
                    }
                }
                if device.isExposurePointOfInterestSupported && self.sessionShutterIndex == 0 {
                    device.exposurePointOfInterest = normalizedPoint
                    if device.isExposureModeSupported(.continuousAutoExposure) {
                        device.exposureMode = .continuousAutoExposure
                    }
                }
                device.unlockForConfiguration()
            } catch {
                print("Failed to focus: \(error)")
            }
        }
    }
    
    // MARK: - 拍照功能 (支援真實手動快門時間與原生 24MP / 48MP 高解析度)
    
    func capturePhoto() {
        HapticService.shared.shutter()
        DispatchQueue.main.async {
            self.isCapturing = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                self.isCapturing = false
            }
        }
        
        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            guard self.session.isRunning, let device = self.currentDevice else {
                print("[CAPTURE_ABORT] isRunning=\(self.session.isRunning) device=\(String(describing: self.currentDevice))")
                return
            }
            
            let isManualShutterActive = (self.sessionShutterIndex > 0) || device.exposureMode == .custom
            
            // 嚴格走 Apple ProRAW 原生管線 (直接輸出 48MP/35MP/24MP Linear DNG，相簿可完整顯示與編輯)
            var rawFormat: OSType? = nil
            if self.isProRAWMode {
                if self.photoOutput.isAppleProRAWSupported && !self.photoOutput.isAppleProRAWEnabled {
                    self.photoOutput.isAppleProRAWEnabled = true
                }
                let rawTypes = self.photoOutput.availableRawPhotoPixelFormatTypes
                rawFormat = rawTypes.first(where: {
                    AVCapturePhotoOutput.isAppleProRAWPixelFormat($0)
                }) ?? rawTypes.first
            }
            
            let isMacro = self.sessionIsMacroMode || self.sessionTargetFocalMM == 26
            let targetMP = CameraManager.targetMegapixels(
                forMM: self.sessionTargetFocalMM,
                isRaw: self.isProRAWMode,
                isHiRes: (self.photoQualityMode == .ultra48MP),
                isMacro: isMacro
            )
            self.pendingCaptureTargetMP = targetMP
            
            // 只要不是 12MP 裁切 (26mm 微距 / 48mm / 200mm)，一律強制請求滿血 dim48MP (8064x6048)！
            let dims: CMVideoDimensions
            if isMacro {
                dims = self.dim12MP
            } else if targetMP >= 24 || self.isProRAWMode || self.photoQualityMode == .ultra48MP {
                dims = self.dim48MP
            } else {
                dims = self.dim12MP
            }
            
            let settings: AVCapturePhotoSettings
            if let rawFormat = rawFormat {
                settings = AVCapturePhotoSettings(rawPixelFormatType: rawFormat)
                // 要求一張小預覽圖，讓右下角縮圖立即更新 (不必解碼整張 48MP DNG)
                if let previewType = settings.availablePreviewPhotoPixelFormatTypes.first {
                    settings.previewPhotoFormat = [
                        kCVPixelBufferPixelFormatTypeKey as String: previewType,
                        kCVPixelBufferWidthKey as String: 720,
                        kCVPixelBufferHeightKey as String: 540
                    ]
                }
            } else if self.photoOutput.availablePhotoCodecTypes.contains(.hevc) {
                settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc])
            } else {
                settings = AVCapturePhotoSettings()
            }
            
            let supportedDims = device.activeFormat.supportedMaxPhotoDimensions
            let chosenDim: CMVideoDimensions
            if supportedDims.contains(where: { $0.width == dims.width && $0.height == dims.height }) {
                chosenDim = dims
            } else if let maxDim = supportedDims.max(by: { (Int($0.width) * Int($0.height)) < (Int($1.width) * Int($1.height)) }) {
                chosenDim = maxDim
            } else {
                chosenDim = dims
            }
            let clampedDim: CMVideoDimensions
            if chosenDim.width <= self.photoOutput.maxPhotoDimensions.width && chosenDim.height <= self.photoOutput.maxPhotoDimensions.height {
                clampedDim = chosenDim
            } else {
                clampedDim = self.photoOutput.maxPhotoDimensions
            }
            settings.maxPhotoDimensions = clampedDim
            print("[CAPTURE_REQUEST] device=\(device.deviceType.rawValue) targetMP=\(targetMP) dims=\(dims.width)x\(dims.height) clampedDim=\(clampedDim.width)x\(clampedDim.height) outputMax=\(self.photoOutput.maxPhotoDimensions.width)x\(self.photoOutput.maxPhotoDimensions.height) rawFormat=\(String(describing: rawFormat)) isProRawEnabled=\(self.photoOutput.isAppleProRAWEnabled) autoDeferred=\(self.photoOutput.isAutoDeferredPhotoDeliveryEnabled) prior=\(settings.photoQualityPrioritization.rawValue)")
            
            // Apple ProRAW 或 24MP/48MP 高畫素必須使用 .quality 優先權以執行感光元件重構
            if self.isProRAWMode || targetMP >= 24 || !isManualShutterActive {
                settings.photoQualityPrioritization = .quality
            } else {
                settings.photoQualityPrioritization = .speed
            }
            
            if self.photoOutput.supportedFlashModes.contains(.off) {
                settings.flashMode = .off
            }
            
            if let connection = self.photoOutput.connection(with: .video) {
                // 以實體重力方向決定照片方向：正拿 0°、直拿 90°、拿反 180°、倒立直拿 270° (地平線永遠朝下)
                let angle = PhysicalOrientationMonitor.shared.captureRotationAngle
                if connection.isVideoRotationAngleSupported(angle) {
                    connection.videoRotationAngle = angle
                }
            }
            
            self.photoOutput.capturePhoto(with: settings, delegate: self)
        }
    }
    
    // MARK: - 依焦段計算可輸出的最高原生畫素 (與蘋果原廠相機邏輯 100% 一致：絕不放大插值)
    
    /// 依照蘋果原廠相機邏輯，計算當前焦段與模式下的目標輸出畫素 (MP)
    /// - 26mm (超廣角微距): 48MP 感光元件 2.0x 裁切，最高輸出 12MP
    /// - 24mm (原生廣角): 標準 HEIF 24MP；ProRAW 48MP；高畫素 HEIF / RAW 皆 48MP
    /// - 28mm (1.2x 裁切): 標準 24MP；高畫素 / ProRAW 35MP (6912x5184)
    /// - 35mm (1.5x 裁切): 48MP 裁切後原生最高可輸出 24MP (5530x4147)
    /// - 48mm (2.0x 裁切): 48MP 感光元件中央 1200 萬點裁切，最高輸出 12MP
    /// - 13mm (超廣角): 標準 24MP；高畫素 / ProRAW 48MP
    /// - 100mm (長焦): 原生最高畫素 (24MP HEIF / 48MP RAW)
    /// - 200mm (長焦裁切): 最高輸出 12MP
    static func targetMegapixels(forMM mm: Int, isRaw: Bool, isHiRes: Bool, isMacro: Bool = false) -> Int {
        if isMacro || mm == 26 {
            // 26mm 超廣角微距模式 (48MP 超廣角中央裁切，最高輸出 12MP)
            return 12
        }
        if mm < 24 {
            // 13mm 超廣角 (48MP 感光元件)
            return (isHiRes || isRaw) ? 48 : 24
        } else if mm == 24 {
            // 24mm 主廣角 (48MP 感光元件滿血)
            return (isHiRes || isRaw) ? 48 : 24
        } else if mm <= 30 {
            // 28mm (8064x6048 裁切出 6912x5184，實體原生 35MP)
            return (isHiRes || isRaw) ? 35 : 24
        } else if mm <= 44 {
            // 35mm (48MP 裁切出 5530x4147，原生最高 24MP)
            return 24
        } else if mm < 100 {
            // 48mm (2.0x 裁切，48MP 中央 1200 萬點，最高 12MP)
            return 12
        } else if mm < 180 {
            // 100mm 潛望長焦 (48MP 感光元件滿血)
            return (isHiRes || isRaw) ? 48 : 24
        } else {
            // 200mm (長焦 2.0x 裁切，最高 12MP)
            return 12
        }
    }
    
    /// 供觀景窗 HUD 穩定顯示「目前焦段實際會輸出多少畫素」
    /// 變焦進行中鎖定目標焦段之畫素，直到變焦完全停止，100% 絕不閃爍
    func updateDisplayedMegapixels(forMM mm: Int? = nil) {
        let targetMM = mm ?? pendingFocalMM ?? currentFocalMM
        let mp = CameraManager.targetMegapixels(
            forMM: targetMM,
            isRaw: isProRAWMode,
            isHiRes: (photoQualityMode == .ultra48MP),
            isMacro: self.isMacroMode || targetMM == 26
        )
        DispatchQueue.main.async {
            if self.displayedMegapixels != mp {
                self.displayedMegapixels = mp
            }
        }
    }
    
    func expectedOutputMegapixels() -> Int {
        return displayedMegapixels
    }
}

// MARK: - 即時曝光直方圖計算
extension CameraManager: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        // 快取最新即時影像幀供切換鏡頭時定格防黑屏遮罩使用
        if let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) {
            pixelBufferLock.lock()
            self.latestPixelBuffer = pixelBuffer
            pixelBufferLock.unlock()
        }
        
        // 核心：嚴格驗證送達的影像幀是否來自「目標新鏡頭」！
        // 絕不被舊鏡頭殘留的緩衝幀誤觸發，徹底解決切換鏡頭需點兩次的問題！
        if self.isAwaitingNewLensFirstFrame,
           let targetID = self.awaitingNewLensDeviceID,
           let deviceInput = connection.inputPorts.first?.input as? AVCaptureDeviceInput,
           deviceInput.device.uniqueID == targetID {
            
            self.isAwaitingNewLensFirstFrame = false
            self.awaitingNewLensDeviceID = nil
            self.lastMistPreviewTime = 0.0 // 重置時間戳，確保新鏡頭送達第一幀時 100% 立即渲染黑柔，零延遲
            self.dismissFreezeOverlay()
            
            if let action = self.pendingPostSwitchAction {
                self.pendingPostSwitchAction = nil
                self.sessionQueue.async {
                    action()
                }
            }
        }
        
        // 若新鏡頭的第一幀尚未送達，略過後續處理 (畫面由包含黑柔效果之定格遮罩保護)
        if self.isAwaitingNewLensFirstFrame {
            return
        }
        
        let now = CACurrentMediaTime()
        
        // 白平衡 Bias 追蹤 (僅在偏移模式下，約 2.5Hz，所有裝置操作都交給 sessionQueue)
        if !self.isAutoWhiteBalance && (now - self.lastSceneWBCheckTime >= 0.4) {
            self.lastSceneWBCheckTime = now
            self.sessionQueue.async { [weak self] in
                self?.wbTickOnSessionQueue()
            }
        } else if self.isAutoWhiteBalance && !self.isLensSwitchInProgress && !self.isWBRamping && (now - self.lastSceneWBCheckTime >= 0.4) {
            self.lastSceneWBCheckTime = now
            if (now - self.lastAWBUnlockTime >= 0.8) {
                self.sessionQueue.async { [weak self] in
                    guard let self = self,
                          self.isAutoWhiteBalance,
                          self.wbPhase == .auto,
                          let device = self.currentDevice else { return }
                    let currentGains = device.deviceWhiteBalanceGains
                    if self.wbValid(currentGains),
                       let normalized = self.wbNormalize(currentGains, maxGain: device.maxWhiteBalanceGain) {
                        self.neutralAWBGains[device.uniqueID] = normalized
                        
                        let tt = device.temperatureAndTintValues(for: normalized)
                        let kelvin = Int(round(tt.temperature))
                        if abs(kelvin - self.lastHUDKelvin) >= 8 {
                            self.lastHUDKelvin = kelvin
                            DispatchQueue.main.async { [weak self] in
                                self?.currentWhiteBalanceKelvin = kelvin
                            }
                        }
                    }
                }
            }
        }
        
        // 黑柔、風格濾鏡與對比/飽和度調色觀景窗即時預覽 (GPU Metal 渲染)
        // 僅當有實質濾鏡、黑柔或對比/飽和度調色時才啟動 Metal 預覽層，未調色時保持 100% 原廠硬體預覽，確保零色差與零對比變化！
        let mistFraction = CGFloat(self.blackMistIntensity) / 100.0 * CameraManager.mistMaxStrength
        let filter = self.activeFilter
        let isCustomRenderActive = (filter != .standard || self.activeContrastStep != 0 || self.activeSaturationStep != 0 || mistFraction > 0)
        
        if isCustomRenderActive {
            if self.isAppActiveForGPU, now - self.lastMistPreviewTime >= 0.028, let pb = CMSampleBufferGetImageBuffer(sampleBuffer) {
                self.lastMistPreviewTime = now
                self.mistPreviewActive = true
                if let img = self.renderRealtimePreview(from: pb, filter: filter, fraction: mistFraction) {
                    self.latestRenderedPreviewCGImage = img
                    DispatchQueue.main.async { [weak self] in self?.mistPreviewHandler?(img) }
                }
            }
        } else if self.mistPreviewActive {
            self.mistPreviewActive = false
            self.latestRenderedPreviewCGImage = nil
            DispatchQueue.main.async { [weak self] in self?.mistPreviewHandler?(nil) }
        }
        
        // 只有即時直方圖計算在新鏡頭暖機期間 (約 6 幀) 暫停，防止感光元件 AE 測光未收斂時暗部警示閃爍
        if self.isLensSwitchInProgress {
            if self.newLensWarmupFramesRemaining > 0 {
                self.newLensWarmupFramesRemaining -= 1
                return
            } else {
                self.isLensSwitchInProgress = false
            }
        }
        
        guard showHistogram else { return }
        // 即時直方圖計算頻率微調至約 0.14 秒一次 (~7.1 Hz)，人眼視覺靈敏流暢，同時計算負荷依舊極低
        guard now - lastHistogramTime >= 0.14 else { return }
        lastHistogramTime = now
        
        let binCount = 48
        var counts = [Int](repeating: 0, count: binCount)
        var totalSamples = 0
        var shadowClipCount = 0
        var highlightClipCount = 0
        
        // 優先從最終成像 (包含風格濾鏡、對比度、飽和度微調與黑柔漫射效果) 計算直方圖，反映肉眼所見最終畫面
        if let previewImg = self.latestRenderedPreviewCGImage,
           let data = previewImg.dataProvider?.data,
           let ptr = CFDataGetBytePtr(data) {
            let width = previewImg.width
            let height = previewImg.height
            let bytesPerRow = previewImg.bytesPerRow
            let step = 16
            
            for y in stride(from: 0, to: height, by: step) {
                let rowOffset = y * bytesPerRow
                for x in stride(from: 0, to: width, by: step) {
                    let pxOffset = rowOffset + x * 4
                    let b = Int(ptr[pxOffset])
                    let g = Int(ptr[pxOffset + 1])
                    let r = Int(ptr[pxOffset + 2])
                    // ITU-R BT.709 亮度公式
                    let luma = (r * 54 + g * 183 + b * 19) >> 8
                    if luma <= 6 { shadowClipCount += 1 }
                    if luma >= 249 { highlightClipCount += 1 }
                    let bin = min(binCount - 1, (luma * binCount) / 256)
                    counts[bin] += 1
                    totalSamples += 1
                }
            }
        } else if let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) {
            // 若為純標準色彩無後處理，直接由感光元件硬體 Y 通道快速統計
            CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
            defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }
            
            guard let baseAddress = CVPixelBufferGetBaseAddressOfPlane(pixelBuffer, 0) else { return }
            let width = CVPixelBufferGetWidthOfPlane(pixelBuffer, 0)
            let height = CVPixelBufferGetHeightOfPlane(pixelBuffer, 0)
            let bytesPerRow = CVPixelBufferGetBytesPerRowOfPlane(pixelBuffer, 0)
            let ptr = baseAddress.assumingMemoryBound(to: UInt8.self)
            let step = 16
            
            for y in stride(from: 0, to: height, by: step) {
                let rowPtr = ptr + y * bytesPerRow
                for x in stride(from: 0, to: width, by: step) {
                    let luma = Int(rowPtr[x])
                    if luma <= 6 { shadowClipCount += 1 }
                    if luma >= 249 { highlightClipCount += 1 }
                    let bin = min(binCount - 1, (luma * binCount) / 256)
                    counts[bin] += 1
                    totalSamples += 1
                }
            }
        }
        
        guard totalSamples > 0 else { return }
        
        // 若遇到硬體切換暫態黑幀 (全部採樣皆為純黑)，直接略過更新，避免直方圖左側抽搐
        if shadowClipCount == totalSamples && totalSamples > 50 {
            return
        }
        
        let maxCount = max(1, counts.max() ?? 1)
        let normalized = counts.map { Float($0) / Float(maxCount) }
        let shadowClip = (Float(shadowClipCount) / Float(totalSamples)) > 0.03
        let highlightClip = (Float(highlightClipCount) / Float(totalSamples)) > 0.02
        
        DispatchQueue.main.async {
            if self.histogramBins.count == binCount {
                for i in 0..<binCount {
                    self.histogramBins[i] = self.histogramBins[i] * 0.40 + normalized[i] * 0.60
                }
            } else {
                self.histogramBins = normalized
            }
            if self.isShadowClipped != shadowClip {
                self.isShadowClipped = shadowClip
            }
            if self.isHighlightClipped != highlightClip {
                self.isHighlightClipped = highlightClip
            }
        }
    }
}

// MARK: - AVCaptureSessionControlsDelegate
extension CameraManager: AVCaptureSessionControlsDelegate {
    func sessionControlsDidBecomeActive(_ session: AVCaptureSession) {}
    
    func sessionControlsWillEnterFullscreenAppearance(_ session: AVCaptureSession) {
        DispatchQueue.main.async {
            self.isControlsFullscreen = true
        }
    }
    
    func sessionControlsWillExitFullscreenAppearance(_ session: AVCaptureSession) {
        DispatchQueue.main.async {
            self.isControlsFullscreen = false
        }
    }
    
    func sessionControlsDidBecomeInactive(_ session: AVCaptureSession) {
        DispatchQueue.main.async {
            self.isControlsFullscreen = false
        }
    }
}

// MARK: - AVCapturePhotoCaptureDelegate (原生 HEIF / Apple ProRAW DNG / 24MP 延遲交付直接寫入相簿)
extension CameraManager: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let error = error {
            print("Error capturing photo: \(error.localizedDescription)")
            return
        }
        handleCapturedPhoto(photo)
    }
    
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCapturingDeferredPhotoProxy deferredPhotoProxy: AVCaptureDeferredPhotoProxy?, error: Error?) {
        if let error = error {
            print("Error capturing deferred photo proxy: \(error.localizedDescription)")
            return
        }
        guard let proxy = deferredPhotoProxy else { return }
        handleCapturedPhoto(proxy)
    }
    
    private func handleCapturedPhoto(_ photo: AVCapturePhoto) {
        guard let photoData = photo.fileDataRepresentation() else { return }
        
        let isRaw = photo.isRawPhoto
        let isProxy = photo is AVCaptureDeferredPhotoProxy
        let resolvedDims = isRaw ? photo.resolvedSettings.rawPhotoDimensions : photo.resolvedSettings.photoDimensions
        var actualWidth = Int(resolvedDims.width)
        var actualHeight = Int(resolvedDims.height)
        
        // 深入檢查容器內所有圖層 (特別是 Apple ProRAW DNG 包含預覽縮圖與 48MP 原生 Raw 圖層)
        if let src = CGImageSourceCreateWithData(photoData as CFData, nil) {
            let count = CGImageSourceGetCount(src)
            for i in 0..<count {
                if let props = CGImageSourceCopyPropertiesAtIndex(src, i, nil) as? [CFString: Any],
                   let w = props[kCGImagePropertyPixelWidth] as? Int,
                   let h = props[kCGImagePropertyPixelHeight] as? Int {
                    if (w * h) > (actualWidth * actualHeight) {
                        actualWidth = w
                        actualHeight = h
                    }
                }
            }
        }
        
        var finalMP = max(1, Int(round(Double(actualWidth * actualHeight) / 1_000_000.0)))
        if isProxy && self.pendingCaptureTargetMP >= 24 {
            finalMP = self.pendingCaptureTargetMP
        }
        print("[PHOTO_CAPTURED] isRaw=\(isRaw) isProxy=\(isProxy) target=\(self.pendingCaptureTargetMP)MP actual=\(actualWidth)x\(actualHeight) finalMP=\(finalMP) bytes=\(photoData.count)")
        
        // 右下角縮圖：RAW 優先使用系統提供的小預覽圖 (避免解碼整張 48MP DNG)
        var thumbSource: UIImage? = nil
        if isRaw, let previewCG = photo.previewCGImageRepresentation() {
            let orientationRaw = (photo.metadata[kCGImagePropertyOrientation as String] as? UInt32) ?? 1
            thumbSource = UIImage(cgImage: previewCG, scale: 1.0, orientation: CameraManager.uiOrientation(fromEXIF: orientationRaw))
        }
        if thumbSource == nil {
            thumbSource = UIImage(data: photoData)
        }
        
        var finalPhotoData = photoData
        let currentMist = self.blackMistIntensity
        let currentFilter = self.activeFilter
        if !isRaw, (currentMist > 0 || currentFilter != .standard || self.activeContrastStep != 0 || self.activeSaturationStep != 0 || self.isWatermarkEnabled) {
            if let result = self.processPhotoWithFilterAndMistPreservingEXIF(photo: photo, originalData: photoData, filter: currentFilter, intensity: currentMist) {
                finalPhotoData = result.data
                thumbSource = result.thumb
            }
        }
        
        if let src = thumbSource {
            let normalizedThumb = self.renderNormalizedPreviewImage(from: src)
            DispatchQueue.main.async {
                self.lastCapturedImage = normalizedThumb
                HapticService.shared.captureSuccess()
            }
        }
        
        let badge = "\(finalMP)MP \(isRaw ? "RAW" : "HEIF")"
        DispatchQueue.main.async {
            self.lastCapturedFormatBadge = badge
        }
        
        let timestamp = Int(Date().timeIntervalSince1970)
        PHPhotoLibrary.requestAuthorization(for: .readWrite) { status in
            guard status == .authorized || status == .limited else { return }
            PHPhotoLibrary.shared().performChanges {
                let creationRequest = PHAssetCreationRequest.forAsset()
                let options = PHAssetResourceCreationOptions()
                if isRaw {
                    // 原生 Apple ProRAW DNG (與原廠相機相同格式，相簿可直接顯示 / 編輯)
                    options.uniformTypeIdentifier = "com.adobe.raw-image"
                    options.originalFilename = "IMG_\(timestamp).DNG"
                    creationRequest.addResource(with: .photo, data: photoData, options: options)
                } else {
                    // 原生滿血高解析度 HEIF (48MP / 24MP，風格濾鏡與黑柔完整保留 EXIF 與相機拍攝參數)
                    let isHEIF = (finalPhotoData.count >= 12 && finalPhotoData.prefix(12).contains(Data([0x66, 0x74, 0x79, 0x70])))
                    options.uniformTypeIdentifier = isHEIF ? UTType.heic.identifier : UTType.jpeg.identifier
                    options.originalFilename = isHEIF ? "IMG_\(timestamp).HEIC" : "IMG_\(timestamp).JPG"
                    creationRequest.addResource(with: .photo, data: finalPhotoData, options: options)
                }
            } completionHandler: { [weak self] success, err in
                if let err = err {
                    print("Error saving photo to library: \(err.localizedDescription)")
                } else if success {
                    print("[PHOTO_SAVED_SUCCESS] Asset written with \(finalMP)MP (\(actualWidth)x\(actualHeight))")
                    DispatchQueue.main.async {
                        self?.photoLibraryRevision += 1
                        self?.preloadRecentPhotos()
                    }
                }
            }
        }
    }
    
    /// 套用風格濾鏡與黑柔濾鏡，並將原照片的 100% 完整 EXIF / TIFF / MakerApple / GPS 元資料寫入輸出影像 (HEIF 格式)
    private func processPhotoWithFilterAndMistPreservingEXIF(photo: AVCapturePhoto, originalData: Data, filter: CameraFilter, intensity: Int) -> (data: Data, thumb: UIImage)? {
        let watermark = self.isWatermarkEnabled
        guard filter != .standard || intensity > 0 || activeContrastStep != 0 || activeSaturationStep != 0 || watermark else { return nil }
        // 以 EXIF Orientation 將像素直接轉正 (地平線朝下)，後續濾鏡、黑柔與浮水印皆在正立影像上處理
        guard var ciImage = CIImage(data: originalData, options: [.applyOrientationProperty: true]) else { return nil }
        let sourceColorSpace = ciImage.colorSpace
        let rawExt = ciImage.extent
        if rawExt.origin != .zero {
            ciImage = ciImage.transformed(by: CGAffineTransform(translationX: -rawExt.origin.x, y: -rawExt.origin.y))
        }
        let extent = ciImage.extent
        
        // 1. 若開啟黑柔濾鏡，於光學階段優先套用高光漫射光暈 (真實物理光學順序)
        if intensity > 0 {
            let mistFraction = CGFloat(intensity) / 100.0 * CameraManager.mistMaxStrength
            let workWidth: CGFloat = 1400.0
            let s = min(1.0, workWidth / max(extent.width, extent.height))
            let small = ciImage.transformed(by: CGAffineTransform(scaleX: s, y: s))
            if let glowSmall = self.makeMistGlow(from: small, fraction: mistFraction) {
                let glowFull = glowSmall
                    .transformed(by: CGAffineTransform(scaleX: 1.0 / s, y: 1.0 / s))
                    .clampedToExtent()
                    .cropped(to: extent)
                if let misted = glowFull.applyingFilter("CIScreenBlendMode", parameters: [kCIInputBackgroundImageKey: ciImage]) as CIImage? {
                    ciImage = misted
                }
            }
        }
        
        // 2. 套用指定風格濾鏡與對比度/飽和度 (將色調曲線、黑白反差、膠片調色統一作用於光學畫面)
        var finalCI = filter.apply(to: ciImage, contrastStep: activeContrastStep, saturationStep: activeSaturationStep).cropped(to: extent)
        var outputExtent = extent
        
        // 3. 浮水印：在照片下方延伸黑色資訊條 (照片本體像素完全不被覆蓋)
        if watermark, let bar = self.makeWatermarkBar(width: extent.width, shortSide: min(extent.width, extent.height), metadata: photo.metadata) {
            let barH = bar.extent.height
            let lifted = finalCI.transformed(by: CGAffineTransform(translationX: 0, y: barH))
            finalCI = lifted.composited(over: bar)
            outputExtent = CGRect(x: 0, y: 0, width: extent.width, height: extent.height + barH)
        }
        
        let targetColorSpace = sourceColorSpace ?? CameraManager.sRGBColorSpace
        guard let outputCG = self.ciContext.createCGImage(finalCI, from: outputExtent, format: .BGRA8, colorSpace: targetColorSpace) else { return nil }
        
        // 3. 完整複製原照片之 Metadata (含 Exif, TIFF, MakerApple, GPS, 鏡頭參數等)
        var metadata: [String: Any] = photo.metadata
        if let src = CGImageSourceCreateWithData(originalData as CFData, nil),
           let srcProps = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [String: Any] {
            for (k, v) in srcProps {
                if metadata[k] == nil {
                    metadata[k] = v
                }
            }
        }
        
        // 4. 因為 Core Image 濾鏡渲染後的 outputCG 像素方位已直接正規化為正立 (Up)，
        //    因此將 Orientation 設定為 1 (Top-Left / Up)，避免相簿重複二次旋轉
        metadata[kCGImagePropertyOrientation as String] = 1
        if var tiff = metadata[kCGImagePropertyTIFFDictionary as String] as? [String: Any] {
            tiff[kCGImagePropertyTIFFOrientation as String] = 1
            metadata[kCGImagePropertyTIFFDictionary as String] = tiff
        }
        metadata[kCGImagePropertyPixelWidth as String] = outputCG.width
        metadata[kCGImagePropertyPixelHeight as String] = outputCG.height
        if var exif = metadata[kCGImagePropertyExifDictionary as String] as? [String: Any] {
            exif[kCGImagePropertyExifPixelXDimension as String] = outputCG.width
            exif[kCGImagePropertyExifPixelYDimension as String] = outputCG.height
            metadata[kCGImagePropertyExifDictionary as String] = exif
        }
        
        // 5. 優先以原生 HEIF (UTType.heic) 封裝並寫入完整 EXIF 參數
        let mutableData = NSMutableData()
        let heicUTI = UTType.heic.identifier as CFString
        if let destination = CGImageDestinationCreateWithData(mutableData as CFMutableData, heicUTI, 1, nil) {
            CGImageDestinationAddImage(destination, outputCG, metadata as CFDictionary)
            if CGImageDestinationFinalize(destination) {
                let outImg = UIImage(cgImage: outputCG, scale: 1.0, orientation: .up)
                return (mutableData as Data, outImg)
            }
        }
        
        // 6. 若 HEIF 不可用則以 JPEG (UTType.jpeg) 封裝，同樣完整保留 EXIF
        let jpegData = NSMutableData()
        let jpegUTI = UTType.jpeg.identifier as CFString
        if let destination = CGImageDestinationCreateWithData(jpegData as CFMutableData, jpegUTI, 1, nil) {
            CGImageDestinationAddImage(destination, outputCG, metadata as CFDictionary)
            if CGImageDestinationFinalize(destination) {
                let outImg = UIImage(cgImage: outputCG, scale: 1.0, orientation: .up)
                return (jpegData as Data, outImg)
            }
        }
        
        return nil
    }
    
    /// 浮水印資訊條：黑底，左下 App Logo + 名稱，右下 EXIF 參數與拍攝時間 (高度 = 照片短邊 9%)
    private func makeWatermarkBar(width: CGFloat, shortSide: CGFloat, metadata: [String: Any]) -> CIImage? {
        let barH = round(shortSide * 0.09)
        guard width > 0, barH > 0 else { return nil }
        
        // --- EXIF 字串 ---
        let exif = metadata[kCGImagePropertyExifDictionary as String] as? [String: Any] ?? [:]
        var parts: [String] = []
        let mm = self.sessionTargetFocalMM
        if mm > 0 {
            parts.append("\(mm)mm")
        } else if let f35 = (exif[kCGImagePropertyExifFocalLenIn35mmFilm as String] as? NSNumber)?.intValue {
            parts.append("\(f35)mm")
        }
        if let fnum = (exif[kCGImagePropertyExifFNumber as String] as? NSNumber)?.doubleValue {
            var s = String(format: "%.2f", fnum)
            while s.hasSuffix("0") { s.removeLast() }
            if s.hasSuffix(".") { s.removeLast() }
            parts.append("f/\(s)")
        }
        if let t = (exif[kCGImagePropertyExifExposureTime as String] as? NSNumber)?.doubleValue, t > 0 {
            parts.append(t < 1.0 ? "1/\(Int(round(1.0 / t)))s" : String(format: "%.1fs", t))
        }
        if let isoArr = exif[kCGImagePropertyExifISOSpeedRatings as String] as? [NSNumber], let iso = isoArr.first {
            parts.append("ISO \(iso.intValue)")
        }
        let exifLine = parts.joined(separator: "   ")
        let df = DateFormatter()
        df.dateFormat = "yyyy.MM.dd  HH:mm"
        let timeLine = df.string(from: Date())
        
        // --- 繪製 ---
        let size = CGSize(width: width, height: barH)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let img = renderer.image { ctx in
            UIColor.black.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            
            let pad = barH * 0.42
            // 左：App Logo (圓角方形)
            let logoSize = barH * 0.50
            let logoRect = CGRect(x: pad, y: (barH - logoSize) / 2.0, width: logoSize, height: logoSize)
            if let logo = UIImage(named: "AppLogo") {
                ctx.cgContext.saveGState()
                UIBezierPath(roundedRect: logoRect, cornerRadius: logoSize * 0.225).addClip()
                logo.draw(in: logoRect)
                ctx.cgContext.restoreGState()
            }
            // 左：App 名稱
            let nameFont = UIFont.systemFont(ofSize: barH * 0.25, weight: .bold)
            let nameAttr: [NSAttributedString.Key: Any] = [.font: nameFont, .foregroundColor: UIColor.white, .kern: barH * 0.004]
            let name = NSAttributedString(string: "PeakShots", attributes: nameAttr)
            let nameSize = name.size()
            name.draw(at: CGPoint(x: logoRect.maxX + barH * 0.20, y: (barH - nameSize.height) / 2.0))
            
            // 右：EXIF (上) + 時間 (下)，靠右對齊
            let exifFont = UIFont.monospacedDigitSystemFont(ofSize: barH * 0.20, weight: .semibold)
            let timeFont = UIFont.monospacedDigitSystemFont(ofSize: barH * 0.155, weight: .regular)
            let exifStr = NSAttributedString(string: exifLine, attributes: [.font: exifFont, .foregroundColor: UIColor.white])
            let timeStr = NSAttributedString(string: timeLine, attributes: [.font: timeFont, .foregroundColor: UIColor(white: 0.62, alpha: 1.0)])
            let eSize = exifStr.size()
            let tSize = timeStr.size()
            let gap = barH * 0.05
            let totalH = eSize.height + gap + tSize.height
            let top = (barH - totalH) / 2.0
            exifStr.draw(at: CGPoint(x: width - pad - eSize.width, y: top))
            timeStr.draw(at: CGPoint(x: width - pad - tSize.width, y: top + eSize.height + gap))
        }
        guard let cg = img.cgImage else { return nil }
        return CIImage(cgImage: cg)
    }
    
    static func uiOrientation(fromEXIF value: UInt32) -> UIImage.Orientation {
        switch value {
        case 2: return .upMirrored
        case 3: return .down
        case 4: return .downMirrored
        case 5: return .leftMirrored
        case 6: return .right
        case 7: return .rightMirrored
        case 8: return .left
        default: return .up
        }
    }
    
    /// 將拍攝影像正規化為正立、滿版 4:3 預覽縮圖，消除縮圖按鈕內的黑邊與方向偏移
    private func renderNormalizedPreviewImage(from image: UIImage) -> UIImage {
        let maxPreviewSide: CGFloat = 720
        let isLandscape = image.size.width >= image.size.height
        let targetSize = isLandscape
            ? CGSize(width: maxPreviewSide, height: maxPreviewSide * 0.75)
            : CGSize(width: maxPreviewSide * 0.75, height: maxPreviewSide)
        
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1.0
        format.opaque = true
        
        let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
        return renderer.image { _ in
            let scale = max(targetSize.width / max(1, image.size.width),
                            targetSize.height / max(1, image.size.height))
            let drawW = image.size.width * scale
            let drawH = image.size.height * scale
            let drawRect = CGRect(
                x: (targetSize.width - drawW) / 2.0,
                y: (targetSize.height - drawH) / 2.0,
                width: drawW,
                height: drawH
            )
            image.draw(in: drawRect)
        }
    }
}
