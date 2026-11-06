import SwiftUI
import UIKit
import Photos
import ImageIO
import Combine

struct MainCameraView: View {
    @StateObject private var camera = CameraManager()
    @State private var showGrid = true
    @State private var shutterIndex = 0
    @State private var showPhotoPreview = false
    
    // EV 補償刻度值 (+3.0 ~ -3.0，步進 1/3 EV)
    private let evValues: [Float] = [
        3.0, 2.7, 2.3, 2.0, 1.7, 1.3, 1.0, 0.7, 0.3,
        0.0,
        -0.3, -0.7, -1.0, -1.3, -1.7, -2.0, -2.3, -2.7, -3.0
    ]
    @State private var evIndex = 9 // 預設 0.0 EV
    
    // 風格模式 (Style Mode) 刻度陣列
    // 色溫與色調真實相對檔位 (-1000 ... ±0 ... +1000)
    private let relativeTempItems: [String] = CameraManager.relativeTempSteps.map {
        $0 == 0 ? "±0" : ($0 > 0 ? "+\($0)" : "\($0)")
    }
    private let relativeTintItems: [String] = CameraManager.relativeTintSteps.map {
        $0 == 0 ? "±0" : ($0 > 0 ? "+\($0)" : "\($0)")
    }
    // 黑柔濾鏡強度刻度 (0% ~ 100%)
    private let blackMistItems: [String] = (0...10).map { "\($0 * 10)%" }
    
    @ObservedObject private var orientationMonitor = PhysicalOrientationMonitor.shared
    
    var body: some View {
        GeometryReader { geo in
            let isPortrait = orientationMonitor.isPortraitLayout
            let screenW = geo.size.width
            let fullHeight = geo.size.height
            let viewfinderWidth = fullHeight * (4.0 / 3.0)
            let leadingSafe = max(geo.safeAreaInsets.leading, 58.0)
            let trailingSafe = max(geo.safeAreaInsets.trailing, 14.0)
            let leftWidth: CGFloat = 102.0
            let rightWidth: CGFloat = 170.0 // 102 (wheel) + 10 (spacing) + 58 (focal picker)
            let totalAvailable = screenW - leadingSafe - trailingSafe
            let contentWidth = leftWidth + viewfinderWidth + rightWidth
            let symmetricGap = max(6.0, (totalAvailable - contentWidth) / 2.0)
            let leftWheelHeight = camera.showHistogram ? 134.0 : 174.0
            
            // 直向版面 (在橫向視窗內旋轉 -90°)：容器座標寬 = 螢幕高、高 = 螢幕寬
            let pW = fullHeight
            let pH = screenW
            let pTop: CGFloat = 54.0                 // 觀景窗緊貼動態島下方
            let pVfH = pW * (4.0 / 3.0)
            let pBottomInset: CGFloat = 16.0
            let pAvail = max(170.0, pH - pTop - pVfH - pBottomInset)
            let pWheel = min(220.0, pAvail - 30.0)
            
            // 觀景窗在螢幕上的中心點 (直向時位於靠近動態島的一側)
            let vfCenter = isPortrait
                ? CGPoint(x: pTop + pVfH / 2.0, y: fullHeight / 2.0)
                : CGPoint(x: leadingSafe + leftWidth + symmetricGap + viewfinderWidth / 2.0, y: fullHeight / 2.0)
            
            ZStack {
                Color.black
                    .ignoresSafeArea(.all)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) {
                        HapticService.shared.buttonTap()
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                            camera.isStyleMode.toggle()
                        }
                    }
                
                if isPortrait {
                    // =====================================================
                    // 直向版面：觀景窗在上 (動態島側)，所有轉盤集中於下方 (充電孔側)
                    // =====================================================
                    VStack(spacing: 0) {
                        Color.clear
                            .frame(height: pTop + pVfH)
                            .allowsHitTesting(false)
                        
                        HStack(alignment: .center, spacing: 8) {
                            shutterWBWheel(wheelHeight: pWheel)
                            
                            VStack(spacing: 8) {
                                statusAndHistogram
                                quickButtons
                            }
                            .frame(width: 102)
                            
                            evMistColumn(evWheelHeight: pWheel)
                                .frame(width: 102)
                            
                            FocalLengthPickerView(
                                camera: camera,
                                onOpenGallery: {
                                    HapticService.shared.buttonTap()
                                    withAnimation(.easeOut(duration: 0.20)) {
                                        showPhotoPreview = true
                                    }
                                },
                                buttonHeight: pAvail < 295 ? 20 : 22,
                                buttonSpacing: 3
                            )
                            .frame(width: 58)
                        }
                        .frame(width: pW, height: pAvail)
                        
                        Spacer(minLength: 0)
                    }
                    .frame(width: pW, height: pH)
                    .rotationEffect(.degrees(-90))
                    .position(x: screenW / 2.0, y: fullHeight / 2.0)
                } else {
                    landscapeControls(
                        fullHeight: fullHeight,
                        screenW: screenW,
                        leadingSafe: leadingSafe,
                        symmetricGap: symmetricGap,
                        viewfinderWidth: viewfinderWidth,
                        leftWheelHeight: leftWheelHeight
                    )
                }
                
                // 中央核心觀景窗 (橫/直向共用同一個實體，切換版面時不重建相機預覽層)
                viewfinder
                    .frame(width: isPortrait ? pW : viewfinderWidth, height: isPortrait ? pVfH : fullHeight)
                    .clipped()
                    .overlay(
                        Rectangle()
                            .stroke(Color.white.opacity(0.18), lineWidth: 0.8)
                    )
                    .rotationEffect(.degrees(isPortrait ? -90 : 0))
                    .position(vfCenter)
                
                // 相簿瀏覽器 (在同一視圖階層內無縫淡入淡出，徹底杜絕 fullScreenCover 的白底閃爍與轉場卡頓)
                if showPhotoPreview {
                    PhotoGalleryBrowserView(camera: camera, onDismiss: {
                        withAnimation(.easeOut(duration: 0.20)) {
                            showPhotoPreview = false
                        }
                    })
                    .transition(.opacity)
                    .zIndex(100)
                }
            }
        }
        .ignoresSafeArea(.all)
        .statusBar(hidden: true)
        .persistentSystemOverlays(.hidden)
        .onAppear {
            camera.setPortraitLayout(orientationMonitor.isPortraitLayout)
        }
        .onChange(of: orientationMonitor.isPortraitLayout) { _, portrait in
            camera.setPortraitLayout(portrait)
        }
        // 僅在透過實體 Camera Control 按鈕改變 EV 時同步右側滾輪，避免干擾手指觸控滑動
        .onChange(of: camera.hardwareEVBias) { oldEV, newEV in
            if let closestIdx = evValues.enumerated().min(by: { abs($0.element - newEV) < abs($1.element - newEV) })?.offset {
                if closestIdx != evIndex {
                    evIndex = closestIdx
                }
            }
        }
    }
    
    // MARK: - 橫向版面 (原版配置：左側控制欄 / 觀景窗佔位 / 右側轉盤與焦段列)
    
    @ViewBuilder
    private func landscapeControls(fullHeight: CGFloat, screenW: CGFloat, leadingSafe: CGFloat, symmetricGap: CGFloat, viewfinderWidth: CGFloat, leftWheelHeight: CGFloat) -> some View {
        HStack(alignment: .center, spacing: 0) {
            // 0. 左側避開動態島挖孔安全間距
            Color.clear
                .frame(width: leadingSafe, height: fullHeight)
            
            // 1. 左側核心控制欄 (102pt)：時間與電量 -> 直方圖 -> 快門/WB滾輪 -> 快速按鈕列
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                statusAndHistogram
                Color.clear
                    .frame(height: 10)
                shutterWBWheel(wheelHeight: leftWheelHeight)
                quickButtons
                    .padding(.top, 10)
                Spacer(minLength: 0)
            }
            .frame(width: 102)
            .frame(maxHeight: fullHeight)
            
            Color.clear
                .frame(width: symmetricGap, height: fullHeight)
            
            // 2. 觀景窗佔位 (實際觀景窗於上層 ZStack 以共用實體繪製)
            Color.clear
                .frame(width: viewfinderWidth, height: fullHeight)
                .allowsHitTesting(false)
            
            Color.clear
                .frame(width: symmetricGap, height: fullHeight)
            
            // 3. 右側控制區 (170pt：102pt 轉盤 + 10pt 間距 + 58pt 焦段列)
            HStack(alignment: .center, spacing: 10) {
                evMistColumn(evWheelHeight: 174.0)
                    .frame(width: 102)
                
                FocalLengthPickerView(
                    camera: camera,
                    onOpenGallery: {
                        HapticService.shared.buttonTap()
                        withAnimation(.easeOut(duration: 0.20)) {
                            showPhotoPreview = true
                        }
                    }
                )
                .frame(width: 58)
            }
            .frame(width: 170)
            .frame(maxHeight: fullHeight)
            
            Spacer(minLength: 0)
        }
        .frame(width: screenW, height: fullHeight)
    }
    
    // MARK: - 共用元件
    
    /// 時間與電量 + 即時曝光直方圖
    @ViewBuilder
    private var statusAndHistogram: some View {
        VStack(spacing: 0) {
                        SystemStatusBarView()
                        
                        // (2) 即時曝光直方圖 (可於設定中關閉)
                        if camera.showHistogram {
                            ExposureHistogramView(
                                bins: camera.histogramBins,
                                isShadowClipped: camera.isShadowClipped,
                                isHighlightClipped: camera.isHighlightClipped,
                                customWidth: 102
                            )
                            .padding(.top, 4)
                        }
        }
    }
    
    /// 標準模式：快門速度滾輪；風格模式：色溫 / 色調雙滾輪 (ZStack 零位移切換)
    @ViewBuilder
    private func shutterWBWheel(wheelHeight: CGFloat) -> some View {
                        ZStack {
                            // [標準模式] 快門速度滾輪
                            VStack(spacing: 2) {
                                Button(action: {
                                    if shutterIndex != 0 {
                                        HapticService.shared.opticalDetent()
                                        withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
                                            shutterIndex = 0
                                            camera.selectedShutterIndex = 0
                                        }
                                    }
                                }) {
                                    HStack(spacing: 3) {
                                        Text("SHUTTER")
                                            .font(.system(size: 11, weight: .heavy, design: .monospaced))
                                            .foregroundColor(.amberGold)
                                            .tracking(1.0)
                                        if shutterIndex != 0 {
                                            Image(systemName: "arrow.counterclockwise")
                                                .font(.system(size: 8.5, weight: .bold))
                                                .foregroundColor(.amberGold.opacity(0.85))
                                        }
                                    }
                                    .frame(width: 102, height: 15)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                
                                ExposureDialWheelView(
                                    title: "",
                                    items: CameraManager.shutterSpeeds.map { $0.title },
                                    selectedIndex: $shutterIndex,
                                    defaultIndex: 0,
                                    wheelHeight: wheelHeight,
                                    customWidth: 102,
                                    showTitle: false,
                                    accentColor: .amberGold,
                                    onSelectionChanged: { newIdx in
                                        camera.selectedShutterIndex = newIdx
                                    }
                                )
                            }
                            .id("normal_shutter_container")
                            .frame(width: 102, height: 17.0 + wheelHeight)
                            .opacity(camera.isStyleMode ? 0.0 : 1.0)
                            .allowsHitTesting(!camera.isStyleMode)
                            
                            // [風格模式] 白平衡雙滾輪 (左 TEMP 藍/橘光暈，右 TINT 綠/粉光暈)
                            VStack(spacing: 2) {
                                Button(action: {
                                    if !camera.isAutoWhiteBalance {
                                        HapticService.shared.opticalDetent()
                                        withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
                                            camera.resetWhiteBalanceToAuto()
                                        }
                                    }
                                }) {
                                    HStack(spacing: 3) {
                                        Text("WB")
                                            .font(.system(size: 11, weight: .heavy, design: .monospaced))
                                            .foregroundColor(.white)
                                            .tracking(1.0)
                                        if !camera.isAutoWhiteBalance {
                                            Image(systemName: "arrow.counterclockwise")
                                                .font(.system(size: 8.5, weight: .bold))
                                                .foregroundColor(.white.opacity(0.85))
                                        }
                                    }
                                    .frame(width: 102, height: 15)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                
                                HStack(spacing: 3) {
                                    // 左：色溫 (TEMP) 雙端強烈漸層亮電藍 / 金琥珀橘，刻度為極簡白
                                    DialWheelView(
                                        title: "",
                                        items: relativeTempItems,
                                        selectedIndex: $camera.relativeTempIndex,
                                        defaultIndex: CameraManager.defaultTempIndex,
                                        wheelHeight: wheelHeight,
                                        customWidth: 49.5,
                                        showTitle: false,
                                        accentColor: .white,
                                        topGlowColor: Color(red: 0.0, green: 0.45, blue: 1.0),
                                        bottomGlowColor: Color(red: 1.0, green: 0.35, blue: 0.0),
                                        onSelectionChanged: { newIdx in
                                            let offset = CameraManager.relativeTempSteps[newIdx]
                                            camera.setRelativeTemperatureOffset(offset: offset, index: newIdx)
                                        }
                                    )
                                    
                                    // 右：色調 (TINT) 雙端強烈漸層翠綠 / 亮洋紅，刻度為極簡白
                                    DialWheelView(
                                        title: "",
                                        items: relativeTintItems,
                                        selectedIndex: $camera.relativeTintIndex,
                                        defaultIndex: CameraManager.defaultTintIndex,
                                        wheelHeight: wheelHeight,
                                        customWidth: 49.5,
                                        showTitle: false,
                                        accentColor: .white,
                                        topGlowColor: Color(red: 0.0, green: 1.0, blue: 0.15),
                                        bottomGlowColor: Color(red: 1.0, green: 0.0, blue: 0.45),
                                        onSelectionChanged: { newIdx in
                                            let offset = CameraManager.relativeTintSteps[newIdx]
                                            camera.setRelativeTintOffset(offset: offset, index: newIdx)
                                        }
                                    )
                                }
                                .frame(width: 102)
                            }
                            .id("style_wb_container")
                            .frame(width: 102, height: 17.0 + wheelHeight)
                            .opacity(camera.isStyleMode ? 1.0 : 0.0)
                            .allowsHitTesting(camera.isStyleMode)
                        }
                        .frame(width: 102, height: 17.0 + wheelHeight)
                        .animation(.easeInOut(duration: 0.22), value: camera.isStyleMode)
    }
    
    /// 快速模式按鈕群 (HEIF/RAW、畫質、AF、九宮格、浮水印)
    @ViewBuilder
    private var quickButtons: some View {
                        VStack(spacing: 5) {
                            // 列 1：HEIF / ProRAW + 畫質模式 (STD / HI-RES) (放大按鈕)
                            HStack(spacing: 5) {
                                // HEIF / ProRAW 切換按鈕
                                Button(action: {
                                    HapticService.shared.buttonTap()
                                    camera.isProRAWMode.toggle()
                                }) {
                                    Text(camera.isProRAWMode ? "RAW" : "HEIF")
                                        .font(.system(size: 11, weight: .heavy, design: .monospaced))
                                        .foregroundColor(camera.isProRAWMode ? .black : .amberGold)
                                        .frame(width: 48.5, height: 28)
                                        .background(
                                            RoundedRectangle(cornerRadius: 7)
                                                .fill(camera.isProRAWMode ? Color.amberGold : Color(white: 0.13))
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 7)
                                                .stroke(Color.amberGold, lineWidth: camera.isProRAWMode ? 1.2 : 0.9)
                                        )
                                }
                                .buttonStyle(.plain)
                                
                                // 畫質切換按鈕：STD (一般) ↔ HI-RES (超高畫素)
                                Button(action: {
                                    if camera.isProRAWMode {
                                        HapticService.shared.warning()
                                        return
                                    }
                                    HapticService.shared.buttonTap()
                                    camera.photoQualityMode = (camera.photoQualityMode == .standard) ? .ultra48MP : .standard
                                }) {
                                    let isHiRes = (camera.photoQualityMode == .ultra48MP) || camera.isProRAWMode
                                    Text(isHiRes ? "HI-RES" : "STD")
                                        .font(.system(size: 10.5, weight: .heavy, design: .monospaced))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.8)
                                        .foregroundColor(isHiRes ? .black : .amberGold)
                                        .frame(width: 48.5, height: 28)
                                        .background(
                                            RoundedRectangle(cornerRadius: 7)
                                                .fill(isHiRes ? Color.amberGold : Color(white: 0.13))
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 7)
                                                .stroke(Color.amberGold, lineWidth: isHiRes ? 1.2 : 0.9)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                            
                            // 列 2：AF-C / AF-S 對焦切換 (左) + 九宮格按鈕 (右) (放大按鈕)
                            HStack(spacing: 5) {
                                // 左：AF-C / AF-S 連續與單次對焦切換按鈕 (AF-C 為實心黃底黑字)
                                Button(action: {
                                    HapticService.shared.buttonTap()
                                    camera.isContinuousAF.toggle()
                                }) {
                                    Text(camera.isContinuousAF ? "AF-C" : "AF-S")
                                        .font(.system(size: 11, weight: .heavy, design: .monospaced))
                                        .foregroundColor(camera.isContinuousAF ? .black : .amberGold)
                                        .frame(width: 48.5, height: 28)
                                        .background(
                                            RoundedRectangle(cornerRadius: 7)
                                                .fill(camera.isContinuousAF ? Color.amberGold : Color(white: 0.13))
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 7)
                                                .stroke(Color.amberGold, lineWidth: 1.1)
                                        )
                                }
                                .buttonStyle(.plain)
                                
                                // 右：九宮格開關 (開啟時圖示與邊框皆為琥珀黃，具備平滑淡入淡出動畫)
                                Button(action: {
                                    HapticService.shared.buttonTap()
                                    withAnimation(.easeInOut(duration: 0.25)) {
                                        showGrid.toggle()
                                    }
                                }) {
                                    Image(systemName: showGrid ? "squareshape.split.3x3" : "squareshape")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundColor(showGrid ? .amberGold : .white.opacity(0.55))
                                        .frame(width: 48.5, height: 28)
                                        .background(
                                            RoundedRectangle(cornerRadius: 7)
                                                .fill(showGrid ? Color.amberGold.opacity(0.14) : Color(white: 0.13))
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 7)
                                                .stroke(showGrid ? Color.amberGold : Color.white.opacity(0.18),
                                                        lineWidth: showGrid ? 1.2 : 0.9)
                                        )
                                }
                                .buttonStyle(.plain)
                            }

                            // 列 3：浮水印開關 (照片下方黑色資訊條：Logo + App 名稱 / 時間 + EXIF)
                            Button(action: {
                                HapticService.shared.buttonTap()
                                camera.isWatermarkEnabled.toggle()
                            }) {
                                let on = camera.isWatermarkEnabled
                                HStack(spacing: 4) {
                                    Image(systemName: "rectangle.bottomthird.inset.filled")
                                        .font(.system(size: 11, weight: .semibold))
                                    Text("MARK")
                                        .font(.system(size: 11, weight: .heavy, design: .monospaced))
                                }
                                .foregroundColor(on ? .amberGold : .white.opacity(0.55))
                                .frame(width: 102, height: 28)
                                .background(
                                    RoundedRectangle(cornerRadius: 7)
                                        .fill(on ? Color.amberGold.opacity(0.14) : Color(white: 0.13))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7)
                                        .stroke(on ? Color.amberGold : Color.white.opacity(0.18), lineWidth: on ? 1.2 : 0.9)
                                )
                                // RAW (DNG) 無法加入浮水印，開啟 RAW 時按鈕淡化提示
                                .opacity(camera.isProRAWMode ? 0.4 : 1.0)
                            }
                            .buttonStyle(.plain)
                        }
    }
    
    /// 觀景窗 (相機預覽 + HUD)
    @ViewBuilder
    private var viewfinder: some View {
        ZStack {
            if camera.permissionGranted {
                CameraPreviewView(camera: camera)
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "camera.fill")
                        .font(.system(size: 36))
                        .foregroundColor(.gray)
                    Text("請至 iPhone「設定」允許相機權限")
                        .foregroundColor(.white)
                        .font(.system(size: 14, weight: .medium))
                }
            }
            
            // 觀景窗內左上角 HUD、點擊對焦框與九宮格
            CameraHUDOverlay(camera: camera, showGrid: $showGrid)
        }
    }
    
    /// 曝光補償 (EV) / 黑柔 (MIST) 滾輪欄
    @ViewBuilder
    private func evMistColumn(evWheelHeight: CGFloat) -> some View {
                        VStack(spacing: 2) {
                            Spacer(minLength: 0)
                            
                            // 頂部標題歸零按鈕 (EV ↔ MIST 標題無縫交叉淡入淡出)
                            ZStack {
                                // [標準模式] 曝光補償標題歸零按鈕 (EV)
                                Button(action: {
                                    if evIndex != 9 {
                                        HapticService.shared.opticalDetent()
                                        withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
                                            evIndex = 9
                                            camera.setExposureCompensation(ev: 0.0)
                                        }
                                    }
                                }) {
                                    HStack(spacing: 3) {
                                        Text("EV")
                                            .font(.system(size: 11, weight: .heavy, design: .monospaced))
                                            .foregroundColor(.amberGold)
                                            .tracking(1.0)
                                        if evIndex != 9 {
                                            Image(systemName: "arrow.counterclockwise")
                                                .font(.system(size: 8.5, weight: .bold))
                                                .foregroundColor(.amberGold.opacity(0.85))
                                        }
                                    }
                                    .frame(width: 102, height: 15)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .opacity(camera.isStyleMode ? 0.0 : 1.0)
                                .allowsHitTesting(!camera.isStyleMode)
                                
                                // [風格模式] 黑柔調節標題歸零按鈕 (MIST)
                                Button(action: {
                                    if camera.blackMistIntensity != 0 {
                                        HapticService.shared.opticalDetent()
                                        withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
                                            camera.resetBlackMist()
                                        }
                                    }
                                }) {
                                    HStack(spacing: 3) {
                                        Text(camera.blackMistIntensity == 0 ? "MIST" : "MIST \(camera.blackMistIntensity)%")
                                            .font(.system(size: 11, weight: .heavy, design: .monospaced))
                                            .foregroundColor(.white)
                                            .tracking(1.0)
                                        if camera.blackMistIntensity != 0 {
                                            Image(systemName: "arrow.counterclockwise")
                                                .font(.system(size: 8.5, weight: .bold))
                                                .foregroundColor(.white.opacity(0.85))
                                        }
                                    }
                                    .frame(width: 102, height: 15)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .opacity(camera.isStyleMode ? 1.0 : 0.0)
                                .allowsHitTesting(camera.isStyleMode)
                            }
                            .frame(width: 102, height: 15)
                            
                            // 轉盤主體區域 (常駐底板與常駐遮罩，模式切換時遮罩與底板絕對不跳動、不重繪、不消失重開)
                            ZStack {
                                // 1. 常駐底板 (EV 與 MIST 100% 統一，常態顯示不重開)
                                ExposureDialWheelBase(width: 102, height: evWheelHeight)
                                
                                // 2. EV 刻度滾輪內容
                                ExposureDialWheelView(
                                    title: "",
                                    items: evValues.map { String(format: "%+.1f", $0) },
                                    selectedIndex: $evIndex,
                                    defaultIndex: 9,
                                    wheelHeight: evWheelHeight,
                                    customWidth: 102,
                                    showTitle: false,
                                    accentColor: .amberGold,
                                    isChromeHidden: true,
                                    onSelectionChanged: { newIdx in
                                        let bias = evValues[newIdx]
                                        camera.setExposureCompensation(ev: bias)
                                    }
                                )
                                .opacity(camera.isStyleMode ? 0.0 : 1.0)
                                .allowsHitTesting(!camera.isStyleMode)
                                
                                // 3. MIST 刻度滾輪內容
                                ExposureDialWheelView(
                                    title: "",
                                    items: blackMistItems,
                                    selectedIndex: $camera.blackMistIndex,
                                    defaultIndex: 0,
                                    wheelHeight: evWheelHeight,
                                    customWidth: 102,
                                    showTitle: false,
                                    accentColor: .white,
                                    isChromeHidden: true,
                                    glowIntensityForIndex: { idx in
                                        CGFloat(idx) / 10.0
                                    },
                                    isContinuous: true,
                                    onContinuousValue: { v in
                                        camera.setBlackMistLevel(v)
                                    },
                                    externalValue: CGFloat(camera.blackMistIntensity) / 10.0,
                                    dragSensitivity: 13.0
                                )
                                .opacity(camera.isStyleMode ? 1.0 : 0.0)
                                .allowsHitTesting(camera.isStyleMode)
                                
                                // 4. 常駐頂層遮罩 (在刻度滾輪之上常駐顯示，切換時絕對不閃爍、不消失重開)
                                ExposureDialWheelOverlay(width: 102, height: evWheelHeight)
                                    .allowsHitTesting(false)
                            }
                            .frame(width: 102, height: evWheelHeight)
                            .animation(.easeInOut(duration: 0.22), value: camera.isStyleMode)
                            
                            Spacer(minLength: 0)
                        }
    }
}

/// 時間 + 電量的系統狀態監控 (單例；以系統通知即時更新充電狀態，拔掉充電線立刻切換圖示)
final class SystemStatusMonitor: ObservableObject {
    static let shared = SystemStatusMonitor()
    
    @Published var timeString: String = ""
    @Published var batteryLevel: Int = 100
    @Published var isCharging: Bool = false
    
    private var timer: Timer?
    private let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()
    
    private init() {
        UIDevice.current.isBatteryMonitoringEnabled = true
        NotificationCenter.default.addObserver(self, selector: #selector(refresh), name: UIDevice.batteryStateDidChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(refresh), name: UIDevice.batteryLevelDidChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(refresh), name: UIApplication.didBecomeActiveNotification, object: nil)
        // 降低背景輪詢至 15 秒 (插拔充電線或電量變更時系統通知會立即觸發 refresh，無需高頻輪詢)
        let t = Timer(timeInterval: 15, repeats: true) { [weak self] _ in self?.refresh() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        refresh()
    }
    
    @objc func refresh() {
        let apply = { [weak self] in
            guard let self = self else { return }
            let time = self.formatter.string(from: Date())
            if self.timeString != time { self.timeString = time }
            
            let rawBattery = UIDevice.current.batteryLevel
            if rawBattery >= 0 {
                let level = Int(round(rawBattery * 100))
                if self.batteryLevel != level { self.batteryLevel = level }
            }
            let state = UIDevice.current.batteryState
            // 只有「正在充電」才顯示閃電；.full (充滿但仍插著) 也視為接電中，.unplugged / .unknown 一律為未充電
            let charging = (state == .charging || state == .full)
            if self.isCharging != charging { self.isCharging = charging }
        }
        if Thread.isMainThread { apply() } else { DispatchQueue.main.async(execute: apply) }
    }
}

/// 直方圖正上方：一上一下垂直排列的「時間 + 電量」狀態框 (寬度 86pt，徹底消除電量百分比換行問題)
struct SystemStatusBarView: View {
    @ObservedObject private var status = SystemStatusMonitor.shared
    
    var body: some View {
        VStack(spacing: 2) {
            // 上排：時間顯示 (HH:mm)
            Text(status.timeString)
                .font(.system(size: 12.0, weight: .bold, design: .monospaced))
                .foregroundColor(.white.opacity(0.92))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            
            // 下排：電量圖示與百分比 (完整一排寬度，絕不換行)
            HStack(spacing: 4.0) {
                Image(systemName: batteryIconName)
                    .font(.system(size: 11.0, weight: .medium))
                    .foregroundColor(status.isCharging ? .green : (status.batteryLevel <= 20 ? .red : .white.opacity(0.80)))
                Text("\(status.batteryLevel)%")
                    .font(.system(size: 11.0, weight: .semibold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.78))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(.vertical, 4.5)
        .frame(width: 102)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(white: 0.12))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.white.opacity(0.15), lineWidth: 0.8)
        )
        .onAppear {
            status.refresh()
        }
    }
    
    private var batteryIconName: String {
        if status.isCharging {
            return "battery.100percent.bolt"
        }
        switch status.batteryLevel {
        case 85...100: return "battery.100percent"
        case 60..<85:  return "battery.75percent"
        case 35..<60:  return "battery.50percent"
        case 15..<35:  return "battery.25percent"
        default:       return "battery.0percent"
        }
    }
}

// MARK: - 全新設計相簿瀏覽介面：左側實心深色 EXIF 完整資訊欄 + 右側照片檢視與底片條

struct PhotoExifMetadata {
    var formatBadge: String = "HEIF"
    var megapixelsText: String = "24MP"
    var dimensionsText: String = "5712 × 4284"
    var focalLengthText: String = "-- mm"
    var apertureText: String = "f/--"
    var shutterSpeedText: String = "-- s"
    var isoText: String = "ISO --"
    var evText: String = "-- EV"
    var lensModelText: String = "Unknown"
    var dateString: String = ""
    var fileSizeText: String = ""
}

struct PhotoGalleryBrowserView: View {
    @ObservedObject var camera: CameraManager
    var onDismiss: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    
    @State private var assets: [PHAsset] = []
    @State private var selectedIndex: Int = 0
    @State private var currentExif = PhotoExifMetadata()
    @State private var currentHistogramBins: [Float] = []
    @State private var showDeleteConfirmation: Bool = false
    @State private var authorizationDenied: Bool = false
    @State private var dragOffsetY: CGFloat = 0.0
    @State private var isDismissing: Bool = false
    
    private func closeGallery() {
        guard !isDismissing else { return }
        isDismissing = true
        HapticService.shared.buttonTap()
        if let onDismiss = onDismiss {
            onDismiss()
        } else {
            dismiss()
        }
    }
    
    private func deleteCurrentPhoto() {
        guard selectedIndex >= 0, selectedIndex < assets.count else { return }
        let asset = assets[selectedIndex]
        
        PHPhotoLibrary.shared().performChanges({
            PHAssetChangeRequest.deleteAssets([asset] as NSArray)
        }) { success, error in
            DispatchQueue.main.async {
                if success {
                    HapticService.shared.buttonTap()
                    if self.selectedIndex < self.assets.count {
                        self.assets.remove(at: self.selectedIndex)
                    }
                    if self.assets.isEmpty {
                        self.selectedIndex = 0
                        self.currentExif = PhotoExifMetadata()
                        self.currentHistogramBins = []
                    } else {
                        let nextIndex = min(self.selectedIndex, self.assets.count - 1)
                        self.selectedIndex = nextIndex
                        self.loadExifMetadata(forIndex: nextIndex)
                    }
                } else if let error = error {
                    print("[ProCamera] Delete photo failed: \(error.localizedDescription)")
                }
            }
        }
    }
    
    var body: some View {
        GeometryReader { geo in
            let screenHeight = geo.size.height
            let dismissProgress = min(1.0, max(0.0, dragOffsetY / (screenHeight * 0.7)))
            let backdropOpacity = max(0.0, 1.0 - Double(dismissProgress) * 0.5)
            
            ZStack {
                // 背景黑色遮罩 (隨手勢向下拉動漸進透出相機觀景窗)
                Color.black
                    .opacity(backdropOpacity)
                    .ignoresSafeArea()
                
                HStack(spacing: 0) {
                // =========================================================
                // 左側：高對比實心深黑 EXIF 資訊側邊欄 (不與照片混在一起，清晰易讀)
                // =========================================================
                VStack(alignment: .leading, spacing: 10) {
                    // 1. 頂部返回按鈕與照片張數編號
                    HStack {
                        Button(action: {
                            closeGallery()
                        }) {
                            HStack(spacing: 4) {
                                Image(systemName: "chevron.left")
                                    .font(.system(size: 11, weight: .bold))
                                Text("CAMERA")
                                    .font(.system(size: 10.5, weight: .heavy, design: .monospaced))
                            }
                            .foregroundColor(.amberGold)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5.5)
                            .background(
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(Color(white: 0.16))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .stroke(Color.amberGold.opacity(0.6), lineWidth: 0.9)
                            )
                        }
                        .buttonStyle(.plain)
                        
                        Spacer()
                        
                        if !assets.isEmpty {
                            Text("\(selectedIndex + 1) / \(assets.count)")
                                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                .foregroundColor(.white.opacity(0.65))
                        }
                    }
                    
                    // 2. 格式與畫素大徽章 + 精確解析度
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Text("\(currentExif.megapixelsText) \(currentExif.formatBadge)")
                                .font(.system(size: 11, weight: .black, design: .monospaced))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(
                                    RoundedRectangle(cornerRadius: 4)
                                        .fill(Color.amberGold)
                                )
                                .foregroundColor(.black)
                            
                            if !currentExif.fileSizeText.isEmpty {
                                Text(currentExif.fileSizeText)
                                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                    .foregroundColor(.white.opacity(0.80))
                            }
                        }
                        
                        Text(currentExif.dimensionsText)
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundColor(.white.opacity(0.75))
                    }
                    .padding(9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color(white: 0.13))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.white.opacity(0.14), lineWidth: 0.8)
                    )
                    
                    // 3. 完整 EXIF 拍攝參數列表 (全部集中在左欄)
                    VStack(spacing: 6) {
                        ExifSidebarRow(label: "FOCAL", value: currentExif.focalLengthText)
                        Rectangle()
                            .fill(Color.white.opacity(0.12))
                            .frame(height: 0.8)
                        ExifSidebarRow(label: "APERTURE", value: currentExif.apertureText)
                        Rectangle()
                            .fill(Color.white.opacity(0.12))
                            .frame(height: 0.8)
                        ExifSidebarRow(label: "SHUTTER", value: currentExif.shutterSpeedText)
                        Rectangle()
                            .fill(Color.white.opacity(0.12))
                            .frame(height: 0.8)
                        ExifSidebarRow(label: "ISO", value: currentExif.isoText)
                        Rectangle()
                            .fill(Color.white.opacity(0.12))
                            .frame(height: 0.8)
                        ExifSidebarRow(label: "EXP BIAS", value: currentExif.evText)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color(white: 0.13))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.white.opacity(0.14), lineWidth: 0.8)
                    )
                    
                    // 4. 鏡頭型號與拍攝時間資訊框
                    VStack(alignment: .leading, spacing: 4) {
                        Text("LENS & DATE")
                            .font(.system(size: 8.0, weight: .heavy, design: .monospaced))
                            .foregroundColor(.amberGold.opacity(0.85))
                        
                        Text(currentExif.lensModelText)
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .foregroundColor(.white.opacity(0.90))
                            .lineLimit(2)
                            .minimumScaleFactor(0.85)
                        
                        if !currentExif.dateString.isEmpty {
                            Text(currentExif.dateString)
                                .font(.system(size: 9.0, weight: .medium, design: .monospaced))
                                .foregroundColor(.white.opacity(0.62))
                                .lineLimit(1)
                        }
                    }
                    .padding(9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color(white: 0.13))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.white.opacity(0.14), lineWidth: 0.8)
                    )
                    
                    // 5. 照片直方圖分析 (HISTOGRAM)
                    PhotoHistogramWidget(bins: currentHistogramBins)
                    
                    Spacer(minLength: 0)
                }
                .padding(.leading, 52) // 避開左側動態島區域
                .padding(.trailing, 12)
                .padding(.vertical, 14)
                .frame(width: 245, height: geo.size.height)
                .background(Color(white: 0.07)) // 實心深色底，絕不與照片混在一起
                .overlay(
                    Rectangle()
                        .fill(Color.white.opacity(0.15))
                        .frame(width: 0.8),
                    alignment: .trailing
                )
                
                // =========================================================
                // 右側：純淨照片顯示區 + 底部底片縮圖快速切換列
                // =========================================================
                VStack(spacing: 0) {
                    ZStack {
                        Color.black
                        
                        if authorizationDenied {
                            VStack(spacing: 14) {
                                Image(systemName: "photo.on.rectangle.angled")
                                    .font(.system(size: 40))
                                    .foregroundColor(.gray)
                                Text("請至 iPhone「設定 > 隱私權與安全性 > 照片」允許完整照片存取權限以瀏覽相簿")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(.white.opacity(0.85))
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal, 40)
                            }
                        } else if assets.isEmpty {
                            if let fallbackImg = camera.lastCapturedImage {
                                Image(uiImage: fallbackImg)
                                    .resizable()
                                    .scaledToFit()
                                    .padding(8)
                            } else {
                                VStack(spacing: 10) {
                                    ProgressView()
                                        .tint(.amberGold)
                                    Text("正在載入相簿照片...")
                                        .font(.system(size: 13, weight: .medium, design: .monospaced))
                                        .foregroundColor(.white.opacity(0.65))
                                }
                            }
                        } else {
                            // 左右滑動翻閱相簿所有照片
                            TabView(selection: $selectedIndex) {
                                ForEach(Array(assets.enumerated()), id: \.element.localIdentifier) { idx, asset in
                                    AssetFullImageView(asset: asset)
                                        .padding(6)
                                        .tag(idx)
                                }
                            }
                            .tabViewStyle(.page(indexDisplayMode: .never))
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    
                    // 底部實心深色相簿縮圖條
                    if !assets.isEmpty {
                        ScrollViewReader { proxy in
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(Array(assets.enumerated()), id: \.element.localIdentifier) { idx, asset in
                                        let isCurrent = (idx == selectedIndex)
                                        AssetThumbnailCell(asset: asset, isSelected: isCurrent)
                                            .contentShape(Rectangle())
                                            .zIndex(isCurrent ? 2 : 1)
                                            .onTapGesture {
                                                HapticService.shared.tick()
                                                selectedIndex = idx
                                            }
                                            .onLongPressGesture(minimumDuration: 0.35) {
                                                if isCurrent {
                                                    HapticService.shared.buttonTap()
                                                    self.showDeleteConfirmation = true
                                                } else {
                                                    selectedIndex = idx
                                                }
                                            }
                                            .id(idx)
                                    }
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 8)
                            }
                            .frame(height: 58)
                            .background(Color(white: 0.08))
                            .overlay(
                                Rectangle()
                                    .fill(Color.white.opacity(0.14))
                                    .frame(height: 0.8),
                                alignment: .top
                            )
                            .onAppear {
                                proxy.scrollTo(selectedIndex, anchor: .center)
                            }
                            .onChange(of: selectedIndex) { _, newIdx in
                                withAnimation(.easeOut(duration: 0.22)) {
                                    proxy.scrollTo(newIdx, anchor: .center)
                                }
                            }
                        }
                    }
                }
                .frame(width: max(100, geo.size.width - 245), height: geo.size.height)
            }
            .offset(y: dragOffsetY)
        }
        // 向下滑動直接回到相機介面手勢 (不干擾左右滑動翻頁與底部縮圖列)
        .simultaneousGesture(
            DragGesture(minimumDistance: 15)
                .onChanged { value in
                    // 起始點在底部縮圖條範圍內時絕不攔截，保證縮圖列順暢左右滑動與點擊
                    if value.startLocation.y >= geo.size.height - 64 || isDismissing { return }
                    let dy = value.translation.height
                    let dx = value.translation.width
                    // 僅當主要為向下垂直滑動時 1:1 跟手下移
                    if dy > 0 && dy > abs(dx) * 1.1 {
                        dragOffsetY = dy
                    }
                }
                .onEnded { value in
                    if value.startLocation.y >= geo.size.height - 64 || isDismissing { return }
                    let dy = value.translation.height
                    let predictedDY = value.predictedEndTranslation.height
                    let dx = value.translation.width
                    if dy > 0 && dy > abs(dx) && (dy > 70 || predictedDY > 150) {
                        // 判定向下輕甩或滑過門檻 -> 順暢滑出螢幕底部再關閉，絕不在半途直接淡出卡頓！
                        isDismissing = true
                        HapticService.shared.buttonTap()
                        withAnimation(.easeOut(duration: 0.22)) {
                            dragOffsetY = geo.size.height + 50
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                            if let onDismiss = onDismiss {
                                onDismiss()
                            } else {
                                dismiss()
                            }
                        }
                    } else if dragOffsetY != 0 {
                        withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
                            dragOffsetY = 0
                        }
                    }
                }
        )
    }
    .ignoresSafeArea(.all)
    .statusBar(hidden: true)
    .persistentSystemOverlays(.hidden)
        .onAppear {
            if !camera.cachedGalleryAssets.isEmpty {
                self.assets = camera.cachedGalleryAssets
                self.selectedIndex = 0
                self.loadExifMetadata(forIndex: 0)
            }
            loadPhotoLibraryAssets()
        }
        .onChange(of: selectedIndex) { _, newIdx in
            HapticService.shared.tick()
            loadExifMetadata(forIndex: newIdx)
        }
        .onChange(of: camera.photoLibraryRevision) { _, _ in
            loadPhotoLibraryAssets()
        }
        .confirmationDialog("刪除照片", isPresented: $showDeleteConfirmation, titleVisibility: .visible) {
            Button("刪除此照片", role: .destructive) {
                deleteCurrentPhoto()
            }
            Button("取消", role: .cancel) { }
        } message: {
            Text("確定要從相簿中刪除這張照片嗎？")
        }
    }
    
    private func loadPhotoLibraryAssets() {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        if status == .authorized || status == .limited {
            fetchAllRecentPhotos()
        } else {
            PHPhotoLibrary.requestAuthorization(for: .readWrite) { newStatus in
                if newStatus == .authorized || newStatus == .limited {
                    fetchAllRecentPhotos()
                } else {
                    DispatchQueue.main.async {
                        self.authorizationDenied = true
                    }
                }
            }
        }
    }
    
    private func fetchAllRecentPhotos() {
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
                self.assets = list
                self.selectedIndex = 0
                if !list.isEmpty {
                    self.loadExifMetadata(forIndex: 0)
                }
            }
        }
    }
    
    private func loadExifMetadata(forIndex index: Int) {
        guard index >= 0, index < assets.count else { return }
        let asset = assets[index]
        
        let w = asset.pixelWidth
        let h = asset.pixelHeight
        let mp = max(1, Int(round(Double(w * h) / 1_000_000.0)))
        
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy/MM/dd HH:mm:ss"
        let dateStr = asset.creationDate.map { dateFormatter.string(from: $0) } ?? ""
        
        let resources = PHAssetResource.assetResources(for: asset)
        let primaryResource = resources.first
        let uti = primaryResource?.uniformTypeIdentifier.lowercased() ?? ""
        let filename = primaryResource?.originalFilename.uppercased() ?? ""
        let isRawAsset = uti.contains("raw") || uti.contains("dng") || uti.contains("tiff") || filename.hasSuffix(".DNG") || filename.hasSuffix(".TIFF")
        let formatLabel = isRawAsset ? "RAW" : (uti.contains("heic") || uti.contains("heif") ? "HEIF" : "JPEG")
        
        var fileSizeStr = ""
        if let res = primaryResource, let fileSize = res.value(forKey: "fileSize") as? Int64, fileSize > 0 {
            let mb = Double(fileSize) / (1024.0 * 1024.0)
            fileSizeStr = String(format: "%.1f MB", mb)
        }
        
        let reqOptions = PHImageRequestOptions()
        reqOptions.isNetworkAccessAllowed = true
        reqOptions.deliveryMode = .highQualityFormat
        
        PHImageManager.default().requestImageDataAndOrientation(for: asset, options: reqOptions) { data, _, _, _ in
            var meta = PhotoExifMetadata(
                formatBadge: formatLabel,
                megapixelsText: "\(mp)MP",
                dimensionsText: "\(w) × \(h)",
                focalLengthText: "Unknown",
                apertureText: "Unknown",
                shutterSpeedText: "Unknown",
                isoText: "Unknown",
                evText: "Unknown",
                lensModelText: "Unknown",
                dateString: dateStr,
                fileSizeText: fileSizeStr
            )
            
            if let data = data {
                if meta.fileSizeText.isEmpty {
                    let mb = Double(data.count) / (1024.0 * 1024.0)
                    meta.fileSizeText = String(format: "%.1f MB", mb)
                }
                if let src = CGImageSourceCreateWithData(data as CFData, nil),
                   let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [String: Any] {
                    
                    if let exif = props[kCGImagePropertyExifDictionary as String] as? [String: Any] {
                        if let focal35 = exif[kCGImagePropertyExifFocalLenIn35mmFilm as String] as? Int, focal35 > 0 {
                            meta.focalLengthText = "\(focal35)mm"
                        } else if let focalReal = exif[kCGImagePropertyExifFocalLength as String] as? Double, focalReal > 0 {
                            meta.focalLengthText = String(format: "%.1fmm", focalReal)
                        }
                        
                        if let fNum = exif[kCGImagePropertyExifFNumber as String] as? Double, fNum > 0 {
                            meta.apertureText = String(format: "f/%.2f", fNum)
                        }
                        
                        if let expTime = exif[kCGImagePropertyExifExposureTime as String] as? Double, expTime > 0 {
                            if expTime >= 0.8 {
                                meta.shutterSpeedText = String(format: "%.1fs", expTime)
                            } else {
                                let denom = max(1, Int(round(1.0 / expTime)))
                                meta.shutterSpeedText = "1/\(denom)s"
                            }
                        }
                        
                        if let isoArr = exif[kCGImagePropertyExifISOSpeedRatings as String] as? [Int], let firstISO = isoArr.first {
                            meta.isoText = "ISO \(firstISO)"
                        } else if let isoVal = exif[kCGImagePropertyExifISOSpeedRatings as String] as? Int {
                            meta.isoText = "ISO \(isoVal)"
                        }
                        
                        if let evBias = exif[kCGImagePropertyExifExposureBiasValue as String] as? Double {
                            meta.evText = String(format: "%+.1f EV", evBias)
                        }
                        
                        if let lensModel = exif[kCGImagePropertyExifLensModel as String] as? String,
                           !lensModel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            meta.lensModelText = lensModel
                        }
                    }
                    
                    if let tiff = props[kCGImagePropertyTIFFDictionary as String] as? [String: Any],
                       let model = tiff[kCGImagePropertyTIFFModel as String] as? String,
                       !model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                       meta.lensModelText == "Unknown" {
                        meta.lensModelText = model
                    }
                }
            }
            
            DispatchQueue.main.async {
                self.currentExif = meta
            }
        }
        
        // 同步計算照片亮度直方圖
        let histOptions = PHImageRequestOptions()
        histOptions.deliveryMode = .fastFormat
        histOptions.resizeMode = .fast
        histOptions.isNetworkAccessAllowed = true
        PHImageManager.default().requestImage(
            for: asset,
            targetSize: CGSize(width: 240, height: 180),
            contentMode: .aspectFit,
            options: histOptions
        ) { img, _ in
            guard let img = img else { return }
            DispatchQueue.global(qos: .userInitiated).async {
                let bins = PhotoHistogramCalculator.calculate(image: img)
                DispatchQueue.main.async {
                    if index == self.selectedIndex {
                        self.currentHistogramBins = bins
                    }
                }
            }
        }
    }
}

/// 左側 EXIF 側邊欄單行參數列
struct ExifSidebarRow: View {
    let label: String
    let value: String
    
    var body: some View {
        HStack {
            Text(label)
                .font(.system(size: 9.0, weight: .bold, design: .monospaced))
                .foregroundColor(.white.opacity(0.55))
            Spacer()
            Text(value)
                .font(.system(size: 11.5, weight: .heavy, design: .monospaced))
                .foregroundColor(.amberGold)
        }
    }
}

/// 支援雙指捏合縮放 (Pinch-to-zoom) 與雙擊放大 (Double-tap zoom) 的相片檢視元件
struct ZoomableImageView: UIViewRepresentable {
    let image: UIImage
    
    func makeUIView(context: Context) -> UIScrollView {
        let scrollView = UIScrollView()
        scrollView.delegate = context.coordinator
        scrollView.maximumZoomScale = 4.5
        scrollView.minimumZoomScale = 1.0
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.bouncesZoom = true
        scrollView.backgroundColor = .clear
        
        let imageView = UIImageView(image: image)
        imageView.contentMode = .scaleAspectFit
        imageView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(imageView)
        context.coordinator.imageView = imageView
        
        NSLayoutConstraint.activate([
            imageView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            imageView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            imageView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            imageView.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
            imageView.heightAnchor.constraint(equalTo: scrollView.frameLayoutGuide.heightAnchor)
        ])
        
        let doubleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        scrollView.addGestureRecognizer(doubleTap)
        
        return scrollView
    }
    
    func updateUIView(_ uiView: UIScrollView, context: Context) {
        if context.coordinator.imageView?.image != image {
            context.coordinator.imageView?.image = image
            uiView.setZoomScale(1.0, animated: false)
        }
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator()
    }
    
    class Coordinator: NSObject, UIScrollViewDelegate {
        weak var imageView: UIImageView?
        
        func viewForZooming(in scrollView: UIScrollView) -> UIView? {
            return imageView
        }
        
        @objc func handleDoubleTap(_ gesture: UITapGestureRecognizer) {
            guard let scrollView = gesture.view as? UIScrollView, let imgView = imageView else { return }
            if scrollView.zoomScale > 1.1 {
                scrollView.setZoomScale(1.0, animated: true)
            } else {
                let point = gesture.location(in: imgView)
                let w = scrollView.bounds.width / 2.5
                let h = scrollView.bounds.height / 2.5
                let zoomRect = CGRect(x: point.x - w / 2.0, y: point.y - h / 2.0, width: w, height: h)
                scrollView.zoom(to: zoomRect, animated: true)
            }
        }
    }
}

/// 單張 PHAsset 高清照片檢視元件 (支援雙指縮放與雙擊放大)
struct AssetFullImageView: View {
    let asset: PHAsset
    @State private var image: UIImage? = nil
    
    var body: some View {
        ZStack {
            Color.black
            if let image = image {
                ZoomableImageView(image: image)
                    .padding(4)
            } else {
                ProgressView()
                    .tint(.amberGold)
            }
        }
        .onAppear {
            loadFullImage()
        }
    }
    
    private func loadFullImage() {
        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = true
        
        PHImageManager.default().requestImage(
            for: asset,
            targetSize: CGSize(width: 3840, height: 2880),
            contentMode: .aspectFit,
            options: options
        ) { img, _ in
            if let img = img {
                DispatchQueue.main.async {
                    self.image = img
                }
            }
        }
    }
}

/// 底部底片縮圖列單格元件
struct AssetThumbnailCell: View {
    let asset: PHAsset
    let isSelected: Bool
    @State private var thumb: UIImage? = nil
    
    var body: some View {
        ZStack {
            Color(white: 0.14)
            if let thumb = thumb {
                Image(uiImage: thumb)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 54, height: 40)
                    .clipped()
            }
        }
        .frame(width: 54, height: 40)
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .contentShape(Rectangle())
        .overlay(
            RoundedRectangle(cornerRadius: 5)
                .stroke(isSelected ? Color.amberGold : Color.white.opacity(0.22), lineWidth: isSelected ? 2.0 : 0.8)
        )
        .onAppear {
            loadThumbnail()
        }
        .onChange(of: asset.localIdentifier) { _, _ in
            loadThumbnail()
        }
    }
    
    private func loadThumbnail() {
        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = true
        PHImageManager.default().requestImage(
            for: asset,
            targetSize: CGSize(width: 140, height: 105),
            contentMode: .aspectFill,
            options: options
        ) { img, _ in
            if let img = img {
                DispatchQueue.main.async {
                    self.thumb = img
                }
            }
        }
    }
}

/// 照片亮度直方圖計算器
struct PhotoHistogramCalculator {
    static func calculate(image: UIImage) -> [Float] {
        guard let cgImage = image.cgImage else { return [] }
        let width = cgImage.width
        let height = cgImage.height
        guard width > 0, height > 0 else { return [] }
        
        let targetW = min(160, width)
        let targetH = min(120, height)
        var pixelData = [UInt8](repeating: 0, count: targetW * targetH)
        let colorSpace = CGColorSpaceCreateDeviceGray()
        
        guard let context = CGContext(
            data: &pixelData,
            width: targetW,
            height: targetH,
            bitsPerComponent: 8,
            bytesPerRow: targetW,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return [] }
        
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: targetW, height: targetH))
        
        let binCount = 48
        var counts = [Int](repeating: 0, count: binCount)
        for val in pixelData {
            let bin = min(binCount - 1, (Int(val) * binCount) / 256)
            counts[bin] += 1
        }
        
        let maxCount = max(1, counts.max() ?? 1)
        return counts.map { Float($0) / Float(maxCount) }
    }
}

/// 相簿左側資訊欄直方圖視覺化元件
struct PhotoHistogramWidget: View {
    let bins: [Float]
    
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("HISTOGRAM")
                    .font(.system(size: 8.0, weight: .heavy, design: .monospaced))
                    .foregroundColor(.amberGold.opacity(0.85))
                Spacer()
                Text("LUMA")
                    .font(.system(size: 7.5, weight: .bold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.50))
            }
            
            GeometryReader { g in
                let w = g.size.width
                let h = g.size.height
                let count = bins.count
                ZStack(alignment: .bottom) {
                    if count > 0 {
                        Path { path in
                            path.move(to: CGPoint(x: 0, y: h))
                            for i in 0..<count {
                                let x = (CGFloat(i) / CGFloat(max(1, count - 1))) * w
                                let val = CGFloat(bins[i])
                                let y = max(0, h - (val * (h - 2.0)))
                                path.addLine(to: CGPoint(x: x, y: y))
                            }
                            path.addLine(to: CGPoint(x: w, y: h))
                            path.closeSubpath()
                        }
                        .fill(
                            LinearGradient(
                                colors: [Color.amberGold.opacity(0.65), Color.amberGold.opacity(0.12)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        
                        Path { path in
                            for i in 0..<count {
                                let x = (CGFloat(i) / CGFloat(max(1, count - 1))) * w
                                let val = CGFloat(bins[i])
                                let y = max(0, h - (val * (h - 2.0)))
                                if i == 0 {
                                    path.move(to: CGPoint(x: x, y: y))
                                } else {
                                    path.addLine(to: CGPoint(x: x, y: y))
                                }
                            }
                        }
                        .stroke(Color.amberGold, lineWidth: 1.1)
                    } else {
                        HStack {
                            Spacer()
                            Text("ANALYZING...")
                                .font(.system(size: 8.0, weight: .semibold, design: .monospaced))
                                .foregroundColor(.white.opacity(0.35))
                            Spacer()
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
            .frame(height: 44)
            .background(Color.black.opacity(0.5))
            .cornerRadius(4)
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(Color.white.opacity(0.10), lineWidth: 0.6)
            )
            
            HStack {
                Text("0%")
                    .font(.system(size: 7.0, weight: .bold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.35))
                Spacer()
                Text("50%")
                    .font(.system(size: 7.0, weight: .bold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.35))
                Spacer()
                Text("100%")
                    .font(.system(size: 7.0, weight: .bold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.35))
            }
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(white: 0.13))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.white.opacity(0.14), lineWidth: 0.8)
        )
    }
}

