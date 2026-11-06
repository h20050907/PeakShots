import SwiftUI
import CoreMotion

/// 手機實體握持方向 (以重力加速度判斷，不受系統「直向鎖定」影響)
enum PhysicalOrientation: Equatable {
    case landscapeNormal    // 動態島在左、充電孔在右 (App 介面原生方向)
    case landscapeReversed  // 動態島在右、充電孔在左 (手機拿反)
    case portrait           // 動態島在上、充電孔在下
    case portraitUpsideDown // 動態島在下
    
    /// 後鏡頭照片連線 videoRotationAngle：讓成像永遠「地平線朝下」
    var captureRotationAngle: CGFloat {
        switch self {
        case .landscapeNormal: return 0
        case .portrait: return 90
        case .landscapeReversed: return 180
        case .portraitUpsideDown: return 270
        }
    }
}

/// 實體方向監聽器 (CoreMotion 重力向量 + 遲滯判斷，避免在 45° 附近來回跳動；平放時維持上一次方向)
final class PhysicalOrientationMonitor: ObservableObject {
    static let shared = PhysicalOrientationMonitor()
    
    @Published private(set) var orientation: PhysicalOrientation = .landscapeNormal
    /// 介面版面是否採用直向 (僅正立直向切換；倒立直向維持上一個版面)
    @Published private(set) var isPortraitLayout: Bool = false
    
    private let motionManager = CMMotionManager()
    private let lock = NSLock()
    private var _captureAngle: CGFloat = 0
    
    /// 執行緒安全：供拍照佇列在按下快門瞬間讀取
    var captureRotationAngle: CGFloat {
        lock.lock(); defer { lock.unlock() }
        return _captureAngle
    }
    
    private init() {
        guard motionManager.isAccelerometerAvailable else { return }
        motionManager.accelerometerUpdateInterval = 1.0 / 12.0
        motionManager.startAccelerometerUpdates(to: .main) { [weak self] data, _ in
            guard let self = self, let a = data?.acceleration else { return }
            // 平放 (朝天/朝地) 時不改變方向
            if abs(a.z) > 0.82 { return }
            let threshold = 0.62
            var next: PhysicalOrientation? = nil
            if a.x <= -threshold && abs(a.x) > abs(a.y) {
                next = .landscapeNormal
            } else if a.x >= threshold && abs(a.x) > abs(a.y) {
                next = .landscapeReversed
            } else if a.y <= -threshold && abs(a.y) > abs(a.x) {
                next = .portrait
            } else if a.y >= threshold && abs(a.y) > abs(a.x) {
                next = .portraitUpsideDown
            }
            guard let n = next, n != self.orientation else { return }
            self.lock.lock(); self._captureAngle = n.captureRotationAngle; self.lock.unlock()
            self.orientation = n
            switch n {
            case .portrait:
                if !self.isPortraitLayout { self.isPortraitLayout = true }
            case .landscapeNormal, .landscapeReversed:
                if self.isPortraitLayout { self.isPortraitLayout = false }
            case .portraitUpsideDown:
                break
            }
        }
    }
}

/// 專業電子水平儀監聽器 (以 CoreMotion 30Hz 高頻更新，精準感測 Landscape Right 水平傾角，水平維持一段時間後自動淡出，傾斜時即時再現)
final class HorizonLevelMonitor: ObservableObject {
    @Published var angleDegrees: Double = 0.0
    @Published var isLevel: Bool = false
    @Published var isVisible: Bool = false
    @Published var isAutoHiddenAfterLevel: Bool = false
    
    private let motionManager = CMMotionManager()
    private var lastLevelState: Bool = false
    private var levelStartTime: CFTimeInterval? = nil
    private let levelHoldToHideDuration: CFTimeInterval = 1.2 // 水平維持 1.2 秒後自動隱藏
    
    init() {
        start()
    }
    
    deinit {
        stop()
    }
    
    func start() {
        guard motionManager.isDeviceMotionAvailable else { return }
        motionManager.deviceMotionUpdateInterval = 1.0 / 30.0
        motionManager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self = self, let motion = motion else { return }
            
            // 只有當手機垂直朝下拍地面 (俯拍) 或垂直朝天 (仰拍) 超過 78° 時才隱藏
            let gz = motion.gravity.z
            if abs(gz) > 0.88 {
                if self.isVisible { self.isVisible = false }
                self.levelStartTime = nil
                self.isAutoHiddenAfterLevel = false
                return
            }
            
            // 在 Landscape Right 橫向握持下 (USB-C 在右，動態島在左，相機控制鍵在上方 +X)：
            // 地球重力垂直向下方向為 -gravity.x (因為頂部為 +X，底部為 -X)
            // 螢幕水平向右分量為 -gravity.y
            // 直向版面 (動態島在上) 時：螢幕向右為 +X，螢幕向下為 -Y
            let isPortrait = PhysicalOrientationMonitor.shared.isPortraitLayout
            let screenRight = isPortrait ? motion.gravity.x : -motion.gravity.y
            let screenDown = isPortrait ? -motion.gravity.y : -motion.gravity.x
            
            // 計算橫滾傾角 (Roll)：正立水平橫握時 screenRight ≈ 0, screenDown > 0 (deg ≈ 0°)
            let rad = atan2(screenRight, screenDown)
            let deg = rad * (180.0 / .pi)
            
            // 在 ±28° 廣闊範圍內皆穩定顯示引導線，絕不在微傾時突然消失
            if abs(deg) > 28.0 {
                if self.isVisible { self.isVisible = false }
                self.levelStartTime = nil
                self.isAutoHiddenAfterLevel = false
                return
            }
            
            if !self.isVisible {
                self.isVisible = true
            }
            
            let level = abs(deg) <= 0.8
            let unlevel = abs(deg) >= 1.2
            
            if level {
                if !self.lastLevelState {
                    HapticService.shared.tick()
                    self.lastLevelState = true
                }
                if self.levelStartTime == nil {
                    self.levelStartTime = CACurrentMediaTime()
                } else if let start = self.levelStartTime, (CACurrentMediaTime() - start) >= self.levelHoldToHideDuration {
                    if !self.isAutoHiddenAfterLevel {
                        self.isAutoHiddenAfterLevel = true
                    }
                }
            } else if unlevel {
                self.lastLevelState = false
                self.levelStartTime = nil
                if self.isAutoHiddenAfterLevel {
                    self.isAutoHiddenAfterLevel = false
                }
            }
            
            if abs(self.angleDegrees - deg) >= 0.05 { self.angleDegrees = deg }
            if self.isLevel != level { self.isLevel = level }
        }
    }
    
    func stop() {
        motionManager.stopDeviceMotionUpdates()
    }
}

/// 專業相機電子水平儀 (極致 0.9pt 纖細髮絲線設計，中央 24pt 留白不遮準心，水平時亮起琥珀黃，維持水平 1.2s 後平滑淡出，歪掉時即刻淡入)
struct HorizonLevelView: View {
    @StateObject private var monitor = HorizonLevelMonitor()
    
    var body: some View {
        ZStack {
            // 1. 左側外參考短標 (極致 0.8pt 髮絲線)
            Rectangle()
                .fill(monitor.isLevel ? Color.amberGold : Color.white.opacity(0.35))
                .frame(width: 12, height: 0.8)
                .offset(x: -60)
            
            // 2. 右側外參考短標 (極致 0.8pt 髮絲線)
            Rectangle()
                .fill(monitor.isLevel ? Color.amberGold : Color.white.opacity(0.35))
                .frame(width: 12, height: 0.8)
                .offset(x: 60)
            
            // 3. 中央動態旋轉水平線 (0.9pt 極簡超細，中間 24pt 留白不遮準心)
            HStack(spacing: 24) {
                Rectangle()
                    .fill(monitor.isLevel ? Color.amberGold : Color.white.opacity(0.85))
                    .frame(width: 28, height: monitor.isLevel ? 1.0 : 0.9)
                Rectangle()
                    .fill(monitor.isLevel ? Color.amberGold : Color.white.opacity(0.85))
                    .frame(width: 28, height: monitor.isLevel ? 1.0 : 0.9)
            }
            .rotationEffect(.degrees(-monitor.angleDegrees))
            .animation(.linear(duration: 0.04), value: monitor.angleDegrees)
        }
        .allowsHitTesting(false)
        .shadow(color: Color.black.opacity(0.40), radius: 1.0, x: 0, y: 0.5)
        .opacity((monitor.isVisible && !monitor.isAutoHiddenAfterLevel) ? 1.0 : 0.0)
        .animation(.easeInOut(duration: 0.35), value: monitor.isAutoHiddenAfterLevel)
        .animation(.easeInOut(duration: 0.25), value: monitor.isVisible)
    }
}

/// 4:3 觀景窗專用九宮格、水平儀、對焦框與左上角專業參數抬頭顯示 (HUD)
struct CameraHUDOverlay: View {
    @ObservedObject var camera: CameraManager
    @Binding var showGrid: Bool
    
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            
            ZStack {
                // 1. 4:3 九宮格構圖線與中央十字準心 (具備平滑淡入淡出效果)
                Path { path in
                    // 垂直三分線
                    path.move(to: CGPoint(x: w / 3.0, y: 0))
                    path.addLine(to: CGPoint(x: w / 3.0, y: h))
                    path.move(to: CGPoint(x: 2.0 * w / 3.0, y: 0))
                    path.addLine(to: CGPoint(x: 2.0 * w / 3.0, y: h))
                    
                    // 水平三分線
                    path.move(to: CGPoint(x: 0, y: h / 3.0))
                    path.addLine(to: CGPoint(x: w, y: h / 3.0))
                    path.move(to: CGPoint(x: 0, y: 2.0 * h / 3.0))
                    path.addLine(to: CGPoint(x: w, y: 2.0 * h / 3.0))
                    
                    // 中央微準心
                    let cx = w / 2.0
                    let cy = h / 2.0
                    path.move(to: CGPoint(x: cx - 7, y: cy))
                    path.addLine(to: CGPoint(x: cx + 7, y: cy))
                    path.move(to: CGPoint(x: cx, y: cy - 7))
                    path.addLine(to: CGPoint(x: cx, y: cy + 7))
                }
                .stroke(Color.white.opacity(0.24), lineWidth: 0.7)
                .allowsHitTesting(false)
                .opacity(showGrid ? 1.0 : 0.0)
                .animation(.easeInOut(duration: 0.25), value: showGrid)
                
                // 2. 專業電子水平儀 (置於畫面正中央，微距纖細不遮擋)
                HorizonLevelView()
                
                // 3. 點擊對焦框動畫 (1.0s 柔和淡出，停留期間再點一次可直接拍照)
                if let pt = camera.focusPoint {
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(Color.amberGold, lineWidth: 1.5)
                        .frame(width: 54, height: 54)
                        .position(x: max(28, min(w - 28, pt.x)), y: max(28, min(h - 28, pt.y)))
                        .allowsHitTesting(false)
                }
                
                // 4. 左上角精簡曝光與相機狀態抬頭顯示
                VStack {
                    HStack(spacing: 6) {
                        // AF 對焦狀態標記 (AF-C 為實心黃底黑字，AF-S 為金邊金字)
                        Text(camera.isContinuousAF ? "AF-C" : "AF-S")
                            .font(.system(size: 8.5, weight: .black, design: .monospaced))
                            .padding(.horizontal, 5.0)
                            .padding(.vertical, 2.5)
                            .background(
                                RoundedRectangle(cornerRadius: 3.5)
                                    .fill(camera.isContinuousAF ? Color.amberGold : Color.amberGold.opacity(0.18))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 3.5)
                                    .stroke(Color.amberGold, lineWidth: 0.8)
                            )
                            .foregroundColor(camera.isContinuousAF ? .black : .amberGold)
                        
                        // 解析度與格式標記：依當下焦段計算出的真實輸出畫素 (例如 24MP HEIF 或 48MP RAW，平滑變焦中鎖定不閃爍)
                        Text("\(camera.displayedMegapixels)MP \(camera.isProRAWMode ? "RAW" : "HEIF")")
                            .font(.system(size: 8.5, weight: .heavy, design: .monospaced))
                            .padding(.horizontal, 4.5)
                            .padding(.vertical, 2)
                            .background(Color.white.opacity(0.18))
                            .foregroundColor(camera.isProRAWMode ? .amberGold : .white)
                            .cornerRadius(3)
                        
                        // 微距標記
                        if camera.isMacroMode {
                            HStack(spacing: 2.5) {
                                Image(systemName: "camera.macro")
                                    .font(.system(size: 8, weight: .bold))
                                Text("MACRO")
                                    .font(.system(size: 8.5, weight: .black, design: .monospaced))
                            }
                            .padding(.horizontal, 4.5)
                            .padding(.vertical, 2)
                            .background(Color.macroGreen.opacity(0.22))
                            .foregroundColor(.macroGreen)
                            .cornerRadius(3)
                            .transition(.scale.combined(with: .opacity))
                        }
                        
                        // 曝光模式標記
                        Text(camera.selectedShutterIndex == 0 ? "AUTO" : "S-PRI")
                            .font(.system(size: 8.5, weight: .black, design: .monospaced))
                            .padding(.horizontal, 4.5)
                            .padding(.vertical, 2)
                            .background(camera.selectedShutterIndex == 0 ? Color.white.opacity(0.22) : Color.amberGold)
                            .foregroundColor(camera.selectedShutterIndex == 0 ? .white : .black)
                            .cornerRadius(3)
                        
                        // 白平衡狀態顯示：
                        // 自動白平衡：顯示 "AWB"
                        // 偏移調節模式：顯示絕對色溫數值 (例如 5400K，色溫 bias 為藍/橘色，若有色調偏移則附帶顯示)
                        HStack(spacing: 2) {
                            if camera.isAutoWhiteBalance {
                                Text("AWB")
                                    .font(.system(size: 8.5, weight: .heavy, design: .monospaced))
                                    .foregroundColor(.white.opacity(0.85))
                            } else {
                                Text("WB")
                                    .font(.system(size: 8.0, weight: .bold, design: .monospaced))
                                    .foregroundColor(.white.opacity(0.55))
                                
                                let kelvinColor: Color = {
                                    if camera.relativeTempOffset < 0 {
                                        return Color(red: 0.28, green: 0.76, blue: 1.0) // 藍色 (Cool Blue)
                                    } else if camera.relativeTempOffset > 0 {
                                        return Color(red: 1.0, green: 0.58, blue: 0.15) // 橘色 (Warm Orange)
                                    } else {
                                        return camera.isStyleMode ? .white : .amberGold
                                    }
                                }()
                                
                                Text("\(camera.currentWhiteBalanceKelvin)K")
                                    .font(.system(size: 10.0, weight: .bold, design: .monospaced))
                                    .foregroundColor(kelvinColor)
                                    .shadow(
                                        color: camera.relativeTempOffset < 0 ? Color(red: 0.1, green: 0.6, blue: 1.0).opacity(0.6) : (camera.relativeTempOffset > 0 ? Color(red: 1.0, green: 0.5, blue: 0.0).opacity(0.6) : Color.clear),
                                        radius: 3
                                    )
                                
                                if camera.currentWhiteBalanceTint != 0 {
                                    Text(String(format: "%+d", camera.currentWhiteBalanceTint))
                                        .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                        .foregroundColor(camera.currentWhiteBalanceTint > 0 ? Color(red: 255/255, green: 75/255, blue: 110/255) : Color(red: 50/255, green: 220/255, blue: 100/255))
                                }
                            }
                        }
                        .padding(.horizontal, 4.5)
                        .padding(.vertical, 2)
                        .background(Color.white.opacity(camera.isAutoWhiteBalance ? 0.14 : 0.22))
                        .cornerRadius(3)
                        
                        // 黑柔濾鏡強度顯示 (若 > 0%)
                        if camera.blackMistIntensity > 0 {
                            HStack(spacing: 2.5) {
                                Image(systemName: "sparkles")
                                    .font(.system(size: 7.5, weight: .bold))
                                Text("MIST \(camera.blackMistIntensity)%")
                                    .font(.system(size: 8.5, weight: .black, design: .monospaced))
                            }
                            .padding(.horizontal, 4.5)
                            .padding(.vertical, 2)
                            .background(Color.white.opacity(0.24))
                            .foregroundColor(.white)
                            .cornerRadius(3)
                            .shadow(color: .white.opacity(Double(camera.blackMistIntensity) / 100.0 * 0.7), radius: 3)
                            .transition(.scale.combined(with: .opacity))
                        }
                        
                        // 快門速度
                        HStack(spacing: 2) {
                            Text("SS")
                                .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                .foregroundColor(.white.opacity(0.55))
                            Text(camera.currentShutterText)
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundColor(camera.selectedShutterIndex == 0 ? .white : .amberGold)
                        }
                        
                        // ISO 感光度
                        HStack(spacing: 2) {
                            Text("ISO")
                                .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                .foregroundColor(.white.opacity(0.55))
                            Text("\(max(25, Int(round(camera.currentISO))))")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundColor(.white)
                        }
                        
                        // 光圈
                        Text(String(format: "f/%.2g", camera.currentAperture))
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .foregroundColor(.white.opacity(0.85))
                        
                        // EV 曝光補償 (正常時顯示設定 EV；太暗或太亮超出極限無法維持時整組變紅直接顯示實際 EV，如 EV -1.1)
                        HStack(spacing: 2) {
                            let isOut = camera.isExposureOutOfRange
                            let warningColor = Color.red
                            let val = isOut ? camera.actualExposureEV : camera.currentEVBias
                            let cleanVal = abs(val) < 0.05 ? 0.0 : val
                            
                            Text("EV")
                                .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                .foregroundColor(isOut ? warningColor : Color.white.opacity(0.55))
                            
                            Text(String(format: "%+.1f", cleanVal))
                                .font(.system(size: 11, weight: isOut ? .heavy : .bold, design: .monospaced))
                                .foregroundColor(isOut ? warningColor : (abs(camera.currentEVBias) < 0.05 ? .white : .amberGold))
                        }
                        .animation(.easeInOut(duration: 0.2), value: camera.isExposureOutOfRange)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.black.opacity(0.55)))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 8)
                    .padding(.top, 8)
                    
                    Spacer()
                }
                .allowsHitTesting(false)
                
                // 5. 右下角風格微調與濾鏡 HUD (開啟 RAW 時全部關閉，無邊框，背景與左上 HUD 一致為 0.55)
                let hasToneAdjustments = (camera.activeContrastStep != 0 || camera.activeSaturationStep != 0)
                let hasFilter = (camera.activeFilter != .standard)
                
                if (hasToneAdjustments || hasFilter) && !camera.isProRAWMode {
                    VStack {
                        Spacer()
                        HStack(spacing: 0) {
                            Spacer()
                            
                            // 5.1 對比與飽和共用回復按鈕 (視覺大小維持精簡原樣，點擊感應範圍向外大幅擴展至 46pt+)
                            if hasToneAdjustments {
                                Button(action: {
                                    withAnimation(.easeOut(duration: 0.22)) {
                                        camera.resetToneAdjustments()
                                    }
                                }) {
                                    HStack(spacing: 5) {
                                        Image(systemName: "arrow.counterclockwise")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundColor(.white.opacity(0.85))
                                        
                                        let sText = camera.activeSaturationStep != 0 ? "S\(camera.activeSaturationStep > 0 ? "+" : "")\(camera.activeSaturationStep)" : ""
                                        let cText = camera.activeContrastStep != 0 ? "C\(camera.activeContrastStep > 0 ? "+" : "")\(camera.activeContrastStep)" : ""
                                        let summary = [sText, cText].filter { !$0.isEmpty }.joined(separator: " ")
                                        
                                        Text(summary.isEmpty ? "還原" : summary)
                                            .font(.system(size: 11.5, weight: .heavy, design: .monospaced))
                                            .foregroundColor(.white)
                                    }
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 7)
                                    .background(Capsule().fill(Color.black.opacity(0.55)))
                                    // 核心關鍵：僅向外延伸透明點擊判定區 (Hit-Test Area)，視覺膠囊尺寸 100% 維持原樣
                                    .padding(.vertical, 10)
                                    .padding(.horizontal, 5)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(InstantFeedbackButtonStyle())
                                .transition(.asymmetric(
                                    insertion: .scale(scale: 0.85).combined(with: .opacity),
                                    removal: .scale(scale: 0.85).combined(with: .opacity)
                                ))
                            }
                            
                            // 5.2 濾鏡 HUD 按鈕 (視覺大小維持精簡原樣，點擊感應範圍向外大幅擴展至 46pt+)
                            if hasFilter {
                                Button(action: {
                                    HapticService.shared.buttonTap()
                                    withAnimation(.easeOut(duration: 0.22)) {
                                        camera.setFilter(.standard)
                                    }
                                }) {
                                    HStack(spacing: 6) {
                                        Circle()
                                            .fill(camera.activeFilter.accentColor)
                                            .frame(width: 8, height: 8)
                                            .shadow(color: camera.activeFilter.accentColor.opacity(0.8), radius: 3)
                                        
                                        Text(camera.activeFilter.hudTitle)
                                            .font(.system(size: 12, weight: .heavy, design: .monospaced))
                                            .foregroundColor(.white)
                                            .tracking(0.8)
                                        
                                        Image(systemName: "xmark")
                                            .font(.system(size: 9, weight: .bold))
                                            .foregroundColor(.white.opacity(0.65))
                                    }
                                    .padding(.horizontal, 13)
                                    .padding(.vertical, 7.5)
                                    .background(Capsule().fill(Color.black.opacity(0.55)))
                                    // 核心關鍵：僅向外延伸透明點擊判定區 (Hit-Test Area)，視覺膠囊尺寸 100% 維持原樣
                                    .padding(.vertical, 10)
                                    .padding(.horizontal, 5)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(InstantFeedbackButtonStyle())
                                .transition(.asymmetric(
                                    insertion: .scale(scale: 0.85).combined(with: .opacity),
                                    removal: .scale(scale: 0.85).combined(with: .opacity)
                                ))
                            }
                        }
                        .animation(.easeOut(duration: 0.22), value: hasToneAdjustments)
                        .animation(.easeOut(duration: 0.22), value: hasFilter)
                        .padding(.trailing, 5)
                        .padding(.bottom, 0)
                    }
                }
                
                // 6. 快門釋放黑幕閃爍回饋
                if camera.isCapturing {
                    Color.black.opacity(0.75)
                        .allowsHitTesting(false)
                }
            }
        }
    }
}

/// 零延遲按鍵觸控回饋樣式：手指按下即時物理微縮 (0.91) 與半透明，手指鬆開立即響應淡出
struct InstantFeedbackButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.91 : 1.0)
            .opacity(configuration.isPressed ? 0.72 : 1.0)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}
