import SwiftUI

/// 右側垂直焦段快速切換欄 + 相簿預覽縮圖 (垂直居中聚合，僅選取項顯示黃色與圓點)
struct FocalLengthPickerView: View {
    @ObservedObject var camera: CameraManager
    var onOpenGallery: () -> Void
    /// 焦段按鈕高度與間距 (直向版面空間較小時可縮小)
    var buttonHeight: CGFloat = 23
    var buttonSpacing: CGFloat = 4
    
    /// 即時推導當前選取焦段對應之鏡頭副標題，零延遲、絕不誤閃 ULTRA-WIDE
    private var lensSubtitle: String {
        if camera.isMacroMode || camera.selectedPresetMM == 26 {
            return "MACRO"
        }
        let target = camera.selectedPresetMM
        if target < 24 {
            return "ULTRA-WIDE"
        } else if target < 100 {
            return "WIDE"
        } else {
            return "TELEPHOTO"
        }
    }
    
    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            
            VStack(spacing: 5) {
                // 1. 目前等效焦距數值標示 + 下方目前實際調用的實體鏡頭文字 (ULTRA-WIDE / WIDE / TELE / MACRO)
                VStack(spacing: 1.5) {
                    let topColor: Color = camera.isMacroMode ? .macroGreen : .amberGold
                    
                    HStack(spacing: 2) {
                        Text("\(camera.currentFocalMM)")
                            .font(.system(size: 14.5, weight: .bold, design: .monospaced))
                            .foregroundColor(topColor)
                            .contentTransition(.numericText(countsDown: camera.isFocalCountingDown))
                            .animation(.snappy(duration: camera.focalStepAnimationDuration, extraBounce: 0.0), value: camera.currentFocalMM)
                        Text("mm")
                            .font(.system(size: 9, weight: .semibold, design: .monospaced))
                            .foregroundColor(topColor.opacity(0.85))
                    }
                    .animation(.easeInOut(duration: 0.22), value: camera.isMacroMode)
                    
                    // 顯示目前目標/調用的實體鏡頭 (ULTRA-WIDE / WIDE / TELEPHOTO / MACRO)
                    // 依選取焦段即時切換，零延遲，且從微距切到廣角/長焦時絕不閃爍 ULTRA-WIDE！
                    Text(lensSubtitle)
                        .font(.system(size: 8.0, weight: .heavy, design: .monospaced))
                        .foregroundColor((camera.isMacroMode || camera.selectedPresetMM == 26) ? Color.macroGreen.opacity(0.95) : .white.opacity(0.65))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .animation(.easeInOut(duration: 0.16), value: camera.selectedPresetMM)
                        .animation(.easeInOut(duration: 0.16), value: camera.isMacroMode)
                }
                .frame(width: 58)
                .padding(.bottom, 2)
                
                // 2. 垂直焦段按鈕列表 (13mm 再次點擊切換為 26mm 微距，選取時變成微距綠；一般為琥珀黃)
                VStack(spacing: buttonSpacing) {
                    ForEach(camera.focalPresets) { preset in
                        let isUW = (preset.mm == Int(round(camera.ultraWideBaseMM)))
                        let isMacroActive = (isUW && camera.isMacroMode)
                        
                        let isSelected = isMacroActive
                            ? (camera.selectedPresetMM == 26)
                            : (camera.selectedPresetMM == preset.mm && !camera.isMacroMode)
                        
                        let activeColor: Color = isMacroActive ? .macroGreen : .amberGold
                        let labelText = isMacroActive ? "26" : preset.label
                        
                        Button(action: {
                            HapticService.shared.buttonTap()
                            camera.handleFocalPresetTap(preset)
                        }) {
                            HStack(spacing: 3.5) {
                                if isSelected {
                                    Circle()
                                        .fill(Color.black)
                                        .frame(width: 4.5, height: 4.5)
                                }
                                
                                Text(labelText)
                                    .font(.system(size: 11, weight: isSelected ? .heavy : .semibold, design: .monospaced))
                                    .foregroundColor(isSelected ? .black : .white.opacity(0.85))
                                    .contentTransition(.numericText(countsDown: !camera.isMacroMode))
                                
                                Text("mm")
                                    .font(.system(size: 8, weight: .medium, design: .monospaced))
                                    .foregroundColor(isSelected ? .black.opacity(0.75) : .white.opacity(0.45))
                            }
                            .frame(width: 58, height: buttonHeight)
                            .background(
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(
                                        isSelected
                                            ? activeColor
                                            : Color(white: 0.13)
                                    )
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .stroke(
                                        isSelected
                                            ? activeColor
                                            : Color.white.opacity(0.16),
                                        lineWidth: isSelected ? 1.0 : 0.8
                                    )
                            )
                            .animation(.easeOut(duration: 0.14), value: isSelected)
                            .animation(.easeInOut(duration: 0.22), value: camera.isMacroMode)
                        }
                        .buttonStyle(.plain)
                    }
                }
                
                // 分隔細線
                Rectangle()
                    .fill(Color.white.opacity(0.16))
                    .frame(width: 34, height: 1)
                    .padding(.vertical, 3)
                
                // 3. 相片縮圖預覽按鈕 (精確 4:3 比例 58x43.5、正中裁切填滿、無黑邊零偏移)
                Button(action: onOpenGallery) {
                    Group {
                        if let lastImg = camera.lastCapturedImage {
                            Color.black
                                .frame(width: 58, height: 43.5)
                                .overlay(
                                    Image(uiImage: lastImg)
                                        .resizable()
                                        .aspectRatio(contentMode: .fill)
                                        .frame(width: 58, height: 43.5)
                                        .clipped()
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 7))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7)
                                        .stroke(Color.amberGold, lineWidth: 1.2)
                                )
                        } else {
                            RoundedRectangle(cornerRadius: 7)
                                .fill(Color(white: 0.13))
                                .frame(width: 58, height: 43.5)
                                .overlay(
                                    Image(systemName: "photo.on.rectangle.angled")
                                        .font(.system(size: 15, weight: .medium))
                                        .foregroundColor(.white.opacity(0.45))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7)
                                        .stroke(Color.white.opacity(0.18), lineWidth: 0.8)
                                )
                        }
                    }
                }
                .buttonStyle(.plain)
            }
            
            Spacer(minLength: 0)
        }
        .frame(width: 58)
    }
}

/// 專業即時曝光直方圖組件 (Live Luminance Histogram)
struct ExposureHistogramView: View {
    let bins: [Float]
    let isShadowClipped: Bool
    let isHighlightClipped: Bool
    var customWidth: CGFloat = 100
    
    var body: some View {
        VStack(spacing: 3) {
            // 標題與暗部(L)/高光(H)溢出指示燈
            HStack(spacing: 4) {
                Circle()
                    .fill(isShadowClipped ? Color.cyan : Color.white.opacity(0.2))
                    .frame(width: 5, height: 5)
                Text("HIST")
                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.65))
                Spacer()
                Circle()
                    .fill(isHighlightClipped ? Color.red : Color.white.opacity(0.2))
                    .frame(width: 5, height: 5)
            }
            .frame(width: customWidth)
            
            ZStack {
                RoundedRectangle(cornerRadius: 7)
                    .fill(Color.black.opacity(0.75))
                    .overlay(
                        RoundedRectangle(cornerRadius: 7)
                            .stroke(Color.white.opacity(0.18), lineWidth: 0.8)
                    )
                
                Canvas { context, size in
                    let w = size.width
                    let h = size.height
                    
                    // 繪製 25% / 50% / 75% 曝光分區參考線
                    for i in 1...3 {
                        let x = w * CGFloat(i) / 4.0
                        var gridPath = Path()
                        gridPath.move(to: CGPoint(x: x, y: 0))
                        gridPath.addLine(to: CGPoint(x: x, y: h))
                        context.stroke(gridPath, with: .color(.white.opacity(0.12)), lineWidth: 0.6)
                    }
                    
                    guard bins.count > 1 else { return }
                    let padX: CGFloat = 3
                    let padY: CGFloat = 3
                    let drawW = w - padX * 2
                    let drawH = h - padY * 2
                    
                    var fillPath = Path()
                    var strokePath = Path()
                    
                    fillPath.move(to: CGPoint(x: padX, y: h - padY))
                    
                    for (idx, val) in bins.enumerated() {
                        let progress = CGFloat(idx) / CGFloat(bins.count - 1)
                        let x = padX + progress * drawW
                        let clampedVal = CGFloat(max(0.0, min(1.0, val)))
                        let y = (h - padY) - clampedVal * drawH
                        let pt = CGPoint(x: x, y: y)
                        
                        fillPath.addLine(to: pt)
                        if idx == 0 {
                            strokePath.move(to: pt)
                        } else {
                            strokePath.addLine(to: pt)
                        }
                    }
                    
                    fillPath.addLine(to: CGPoint(x: w - padX, y: h - padY))
                    fillPath.closeSubpath()
                    
                    context.fill(
                        fillPath,
                        with: .linearGradient(
                            Gradient(colors: [Color.amberGold.opacity(0.55), Color.amberGold.opacity(0.10)]),
                            startPoint: CGPoint(x: w / 2, y: 0),
                            endPoint: CGPoint(x: w / 2, y: h)
                        )
                    )
                    context.stroke(strokePath, with: .color(.amberGold), lineWidth: 1.2)
                }
                .clipShape(RoundedRectangle(cornerRadius: 7))
            }
            .frame(width: customWidth, height: 42)
        }
    }
}
