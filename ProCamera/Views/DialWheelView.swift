import SwiftUI

/// 專業機械刻度轉盤組件 (120Hz 連續無段跟手阻尼 + 慣性滑動 + 刻度微震動)
struct DialWheelView: View {
    let title: String
    let items: [String]
    @Binding var selectedIndex: Int
    var defaultIndex: Int = 0
    var wheelHeight: CGFloat = 178.0
    var customWidth: CGFloat? = nil
    var showTitle: Bool = true
    var accentColor: Color = .amberGold
    var secondaryColorForIndex: ((Int) -> Color)? = nil
    var topGlowColor: Color? = nil
    var bottomGlowColor: Color? = nil
    var glowIntensityForIndex: ((Int) -> CGFloat)? = nil
    var onSelectionChanged: ((Int) -> Void)? = nil
    // 無級調節：放開後不吸附刻度，並持續回報連續刻度位置 (0 ... items.count-1)
    var isContinuous: Bool = false
    var onContinuousValue: ((CGFloat) -> Void)? = nil
    var externalValue: CGFloat? = nil // 外部驅動的連續位置 (例如一鍵歸零)，非拖曳中時同步轉盤
    
    // 連續浮點位置：拖曳時 1:1 無段平滑跟手，放開時自動吸附至整數刻度
    @State private var continuousIndex: CGFloat? = nil
    @State private var dragStartFloatIndex: CGFloat? = nil
    @State private var lastContinuousFloat: CGFloat? = nil
    
    // 每個刻度的視覺高度間距與滑動靈敏度
    private let itemSpacing: CGFloat = 26.0
    var dragSensitivity: CGFloat = 9.2
    
    var body: some View {
        let activeFloatIndex = continuousIndex ?? CGFloat(selectedIndex)
        let isCompact = (customWidth != nil && customWidth! < 65)
        let finalWidth = customWidth ?? 100.0
        let activeAccentColor = secondaryColorForIndex?(selectedIndex) ?? accentColor
        let selectedGlow = glowIntensityForIndex?(selectedIndex) ?? 0.0
        
        VStack(spacing: 2) {
            // 轉盤名稱標題 (點擊標題可快速歸零至預設檔位：AUTO 或 0.0 EV / 0% MIST)
            if showTitle && !title.isEmpty {
                Button(action: {
                    if selectedIndex != defaultIndex {
                        HapticService.shared.opticalDetent()
                        withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
                            continuousIndex = nil
                            selectedIndex = defaultIndex
                        }
                        onSelectionChanged?(defaultIndex)
                    }
                }) {
                    HStack(spacing: 3) {
                        Text(title)
                            .font(.system(size: isCompact ? 9.5 : 11, weight: .heavy, design: .monospaced))
                            .foregroundColor(activeAccentColor)
                            .tracking(isCompact ? 0.5 : 1.0)
                        if selectedIndex != defaultIndex {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: isCompact ? 7.5 : 8.5, weight: .bold))
                                .foregroundColor(activeAccentColor.opacity(0.85))
                        }
                    }
                    .frame(height: 15)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            
            ZStack {
                // 轉盤金屬感背景底色 (中心深灰，兩端深邃純黑，營造實體 3D 金屬圓柱立體感)
                RoundedRectangle(cornerRadius: 13)
                    .fill(
                        LinearGradient(
                            stops: [
                                .init(color: (topGlowColor ?? Color.black).opacity(topGlowColor != nil ? 0.25 : 1.0), location: 0.0),
                                .init(color: (topGlowColor ?? Color(white: 0.18)).opacity(topGlowColor != nil ? 0.08 : 0.95), location: 0.28),
                                .init(color: Color(white: 0.12).opacity(0.96), location: 0.50),
                                .init(color: (bottomGlowColor ?? Color(white: 0.18)).opacity(bottomGlowColor != nil ? 0.08 : 0.95), location: 0.72),
                                .init(color: (bottomGlowColor ?? Color.black).opacity(bottomGlowColor != nil ? 0.25 : 1.0), location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 13)
                            .stroke(
                                (topGlowColor != nil && bottomGlowColor != nil)
                                ? AnyShapeStyle(LinearGradient(
                                    stops: [
                                        .init(color: topGlowColor!.opacity(0.65), location: 0.0),
                                        .init(color: Color.white.opacity(0.12), location: 0.50),
                                        .init(color: bottomGlowColor!.opacity(0.65), location: 1.0)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ))
                                : AnyShapeStyle(dragStartFloatIndex != nil ? activeAccentColor.opacity(0.85) : Color.white.opacity(0.16)),
                                lineWidth: dragStartFloatIndex != nil ? 1.4 : 1.0
                            )
                            .shadow(color: (dragStartFloatIndex != nil && topGlowColor == nil) ? activeAccentColor.opacity(0.55) : Color.clear, radius: 8)
                    )
                
                // 中央指示窗與指針 (左右兩側指針，拖曳時點亮明亮光暈：EV/快門為琥珀金光，黑柔為白光)
                let isDragging = (dragStartFloatIndex != nil)
                let activeGlow = max(selectedGlow, isDragging ? 0.90 : 0.0)
                HStack(spacing: 0) {
                    Rectangle()
                        .fill(activeAccentColor)
                        .frame(width: isCompact ? 5 : 7, height: 2.2)
                        .shadow(color: activeAccentColor.opacity(activeGlow * 0.9), radius: activeGlow * 6.0)
                    Spacer()
                    Rectangle()
                        .fill(activeAccentColor)
                        .frame(width: isCompact ? 5 : 7, height: 2.2)
                        .shadow(color: activeAccentColor.opacity(activeGlow * 0.9), radius: activeGlow * 6.0)
                }
                .frame(height: itemSpacing)
                .background(activeAccentColor.opacity(isDragging ? 0.22 : 0.13))
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(activeAccentColor.opacity(isDragging ? 0.70 : 0.45), lineWidth: isDragging ? 1.0 : 0.8)
                )
                .shadow(color: activeAccentColor.opacity(activeGlow * 0.85), radius: activeGlow * 7.0)
                
                // 滾輪刻度列表
                let centerCalculation = (CGFloat(items.count - 1) / 2.0 - activeFloatIndex) * itemSpacing
                let isSpecialStyle = (topGlowColor != nil || isContinuous || accentColor == .white)
                
                if isSpecialStyle {
                    // 原版白平衡與黑柔刻度列表 (100% 保持 11151ac 原汁原味)
                    VStack(spacing: 0) {
                        ForEach(0..<items.count, id: \.self) { idx in
                            let floatDist = abs(CGFloat(idx) - activeFloatIndex)
                            let isSelected = (idx == selectedIndex)
                            // 漸進式深度衰減：距離中心愈遠，刻度透明度與尺寸自然淡出至極暗，營造實體 3D 滾筒深度
                            let proximity = max(0.0, 1.0 - floatDist / 2.8)
                            let textOpacity = isSelected ? 1.0 : max(0.0, 0.72 * pow(proximity, 1.3))
                            let tickOpacity = isSelected ? 1.0 : max(0.0, 0.60 * pow(proximity, 1.3))
                            let itemColor = secondaryColorForIndex?(idx) ?? (isSelected ? activeAccentColor : Color.white.opacity(tickOpacity))
                            let itemGlow = glowIntensityForIndex?(idx) ?? 0.0
                            
                            HStack(spacing: isCompact ? 4 : 7) {
                                // 機械刻度線
                                Rectangle()
                                    .fill(itemColor)
                                    .frame(width: isSelected ? (isCompact ? 8.5 : 12) : (idx % 2 == 0 ? (isCompact ? 5.5 : 8) : (isCompact ? 3.5 : 5)), height: isSelected ? 2.0 : 1.2)
                                    .shadow(color: itemColor.opacity(itemGlow * 0.9), radius: itemGlow * 6.0)
                                
                                // 刻度數值 (黑柔濾鏡愈接近 100% 光暈愈強烈)
                                Text(items[idx])
                                    .font(.system(size: isCompact ? (isSelected ? 10.5 : 9.5) : (isSelected ? 13.5 : 12.0),
                                                  weight: isSelected ? .bold : .medium,
                                                  design: .monospaced))
                                    .foregroundColor(isSelected ? itemColor : Color.white.opacity(textOpacity))
                                    .shadow(color: itemColor.opacity(itemGlow * 0.95), radius: itemGlow * 8.0)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                                    .frame(maxWidth: .infinity, alignment: isCompact ? .center : .leading)
                            }
                            .padding(.horizontal, isCompact ? 4 : 8)
                            .frame(height: itemSpacing)
                            .scaleEffect(0.86 + 0.18 * max(0.0, 1.0 - floatDist / 2.0))
                        }
                    }
                    .offset(y: centerCalculation)
                    .allowsHitTesting(false)
                    // 核心關鍵遮罩：直接對滾動刻度套用上下 alpha 漸層，確保遠離中心的刻度與文字 100% 真正平滑淡出消失至深黑！
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0.0),
                                .init(color: .black.opacity(0.12), location: 0.12),
                                .init(color: .black.opacity(0.75), location: 0.28),
                                .init(color: .black, location: 0.38),
                                .init(color: .black, location: 0.62),
                                .init(color: .black.opacity(0.75), location: 0.72),
                                .init(color: .black.opacity(0.12), location: 0.88),
                                .init(color: .clear, location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                } else {
                    // EV 與快門刻度列表：照抄 MIST 上下漸層變暗效果，將可視視窗鎖定於 wheelHeight 內套用漸層遮罩，使頂底兩端刻度平滑淡出至深黑
                    ZStack {
                        VStack(spacing: 0) {
                            ForEach(0..<items.count, id: \.self) { idx in
                                let floatDist = abs(CGFloat(idx) - activeFloatIndex)
                                let isSelected = (idx == selectedIndex)
                                let proximity = max(0.0, 1.0 - floatDist / 2.8)
                                let textOpacity = isSelected ? 1.0 : max(0.0, 0.72 * pow(proximity, 1.3))
                                let tickOpacity = isSelected ? 1.0 : max(0.0, 0.60 * pow(proximity, 1.3))
                                let itemColor = secondaryColorForIndex?(idx) ?? (isSelected ? activeAccentColor : Color.white.opacity(tickOpacity))
                                let itemGlow = glowIntensityForIndex?(idx) ?? 0.0
                                
                                HStack(spacing: isCompact ? 4 : 7) {
                                    Rectangle()
                                        .fill(itemColor)
                                        .frame(width: isSelected ? (isCompact ? 8.5 : 12) : (idx % 2 == 0 ? (isCompact ? 5.5 : 8) : (isCompact ? 3.5 : 5)), height: isSelected ? 2.0 : 1.2)
                                        .shadow(color: itemColor.opacity(itemGlow * 0.9), radius: itemGlow * 6.0)
                                    
                                    Text(items[idx])
                                        .font(.system(size: isCompact ? (isSelected ? 10.5 : 9.5) : (isSelected ? 13.5 : 12.0),
                                                      weight: isSelected ? .bold : .medium,
                                                      design: .monospaced))
                                        .foregroundColor(isSelected ? itemColor : Color.white.opacity(textOpacity))
                                        .shadow(color: itemColor.opacity(itemGlow * 0.95), radius: itemGlow * 8.0)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.7)
                                        .frame(maxWidth: .infinity, alignment: isCompact ? .center : .leading)
                                }
                                .padding(.horizontal, isCompact ? 4 : 8)
                                .frame(height: itemSpacing)
                                .scaleEffect(0.86 + 0.18 * max(0.0, 1.0 - floatDist / 2.0))
                            }
                        }
                        .offset(y: centerCalculation)
                    }
                    .frame(width: finalWidth, height: wheelHeight)
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0.0),
                                .init(color: .black.opacity(0.12), location: 0.14),
                                .init(color: .black.opacity(0.70), location: 0.28),
                                .init(color: .black, location: 0.40),
                                .init(color: .black, location: 0.60),
                                .init(color: .black.opacity(0.70), location: 0.72),
                                .init(color: .black.opacity(0.12), location: 0.86),
                                .init(color: .clear, location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .allowsHitTesting(false)
                }
                
                // 上下邊緣光暈漸層與立體圓柱深黑遮罩 (深黑漸層變暗，3D 滾筒深度立體感)
                let maskHeight = wheelHeight * 0.40
                VStack {
                    if let topGlow = topGlowColor {
                        LinearGradient(
                            colors: [topGlow.opacity(0.40), topGlow.opacity(0.14), Color.clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 48)
                    } else {
                        LinearGradient(
                            stops: [
                                .init(color: Color.black, location: 0.0),
                                .init(color: Color.black.opacity(0.85), location: 0.40),
                                .init(color: Color.black.opacity(0.35), location: 0.75),
                                .init(color: Color.clear, location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: maskHeight)
                    }
                    
                    Spacer()
                    
                    if let bottomGlow = bottomGlowColor {
                        LinearGradient(
                            colors: [Color.clear, bottomGlow.opacity(0.14), bottomGlow.opacity(0.40)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 48)
                    } else {
                        LinearGradient(
                            stops: [
                                .init(color: Color.clear, location: 0.0),
                                .init(color: Color.black.opacity(0.35), location: 0.25),
                                .init(color: Color.black.opacity(0.85), location: 0.60),
                                .init(color: Color.black, location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: maskHeight)
                    }
                }
                .allowsHitTesting(false)
            }
            .frame(width: finalWidth, height: wheelHeight)
            .clipShape(RoundedRectangle(cornerRadius: 13))
            .contentShape(RoundedRectangle(cornerRadius: 13))
            .onChange(of: externalValue) { _, newValue in
                guard dragStartFloatIndex == nil, let v = newValue else { return }
                if abs((continuousIndex ?? CGFloat(selectedIndex)) - v) > 0.08 {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) { continuousIndex = v }
                }
            }
            .onChange(of: selectedIndex) { _, newValue in
                if dragStartFloatIndex == nil, let c = continuousIndex, Int(round(c)) != newValue {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) { continuousIndex = nil }
                }
            }
            .highPriorityGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if dragStartFloatIndex == nil {
                            let initial = continuousIndex ?? CGFloat(selectedIndex)
                            dragStartFloatIndex = initial
                            lastContinuousFloat = initial
                        }
                        guard let startFloat = dragStartFloatIndex else { return }
                        
                        // 1:1 連續平滑位移計算
                        let deltaSteps = -value.translation.height / dragSensitivity
                        let maxIdx = CGFloat(max(0, items.count - 1))
                        
                        // 邊界微彈性阻尼
                        let rawTarget = startFloat + deltaSteps
                        let clampedFloat: CGFloat
                        if rawTarget < 0 {
                            clampedFloat = rawTarget * 0.22
                        } else if rawTarget > maxIdx {
                            clampedFloat = maxIdx + (rawTarget - maxIdx) * 0.22
                        } else {
                            clampedFloat = rawTarget
                        }
                        
                        continuousIndex = clampedFloat
                        let currentVal = max(0, min(maxIdx, clampedFloat))
                        onContinuousValue?(currentVal)
                        
                        // 震動反饋：滑過每一個刻度線 (整數刻度) 時觸發機械段落震動
                        if let prev = lastContinuousFloat {
                            if currentVal > prev {
                                let prevTick = Int(floor(prev))
                                let currTick = Int(floor(currentVal))
                                if currTick > prevTick {
                                    HapticService.shared.tick()
                                }
                            } else if currentVal < prev {
                                let prevTick = Int(ceil(prev))
                                let currTick = Int(ceil(currentVal))
                                if currTick < prevTick {
                                    HapticService.shared.tick()
                                }
                            }
                        }
                        lastContinuousFloat = currentVal
                        
                        // 當跨過整數刻度時即時更新 selectedIndex (所有轉盤統一由上方連續跨度觸發震動反饋)
                        let nearestIdx = max(0, min(items.count - 1, Int(round(currentVal))))
                        if nearestIdx != selectedIndex {
                            selectedIndex = nearestIdx
                            onSelectionChanged?(nearestIdx)
                        }
                    }
                    .onEnded { value in
                        let startFloat = dragStartFloatIndex ?? CGFloat(selectedIndex)
                        dragStartFloatIndex = nil
                        lastContinuousFloat = nil
                        
                        let totalDrag = hypot(value.translation.width, value.translation.height)
                        if totalDrag < 4.0 {
                            // 輕點上下區域直接步進或跳至點擊刻度
                            let tapOffsetFromCenter = value.startLocation.y - (wheelHeight / 2.0)
                            let tappedStepDelta = Int(round(tapOffsetFromCenter / itemSpacing))
                            if tappedStepDelta != 0 {
                                let targetIdx = max(0, min(items.count - 1, selectedIndex + tappedStepDelta))
                                if targetIdx != selectedIndex {
                                    HapticService.shared.tick()
                                    withAnimation(.spring(response: 0.22, dampingFraction: 0.84)) {
                                        selectedIndex = targetIdx
                                        continuousIndex = nil
                                    }
                                    onSelectionChanged?(targetIdx)
                                    onContinuousValue?(CGFloat(targetIdx))
                                    return
                                }
                            }
                            if !isContinuous {
                                withAnimation(.spring(response: 0.2, dampingFraction: 0.85)) {
                                    continuousIndex = nil
                                }
                            }
                            return
                        }
                        
                        // 加入自然慣性滑動 (Velocity Inertia)
                        let extraVelocityY = value.predictedEndTranslation.height - value.translation.height
                        let inertiaSteps = -extraVelocityY / (dragSensitivity * 3.2)
                        let currentFloat = continuousIndex ?? startFloat
                        let projectedFloat = currentFloat + max(-3.5, min(3.5, inertiaSteps))
                        let finalIdx = max(0, min(items.count - 1, Int(round(projectedFloat))))
                        
                        if isContinuous {
                            let f = max(0, min(CGFloat(items.count - 1), projectedFloat))
                            if finalIdx != selectedIndex {
                                HapticService.shared.tick()
                                selectedIndex = finalIdx
                            }
                            withAnimation(.interpolatingSpring(stiffness: 120, damping: 20)) {
                                continuousIndex = f
                            }
                            onContinuousValue?(f)
                            return
                        }
                        
                        if finalIdx != selectedIndex {
                            HapticService.shared.tick()
                            selectedIndex = finalIdx
                            onSelectionChanged?(finalIdx)
                        }
                        
                        withAnimation(.spring(response: 0.22, dampingFraction: 0.86)) {
                            continuousIndex = nil
                        }
                    }
            )
        }
    }
}

// 專業金黃琥珀色與微距翠綠擴展
extension Color {
    static let amberGold = Color(red: 255/255, green: 185/255, blue: 15/255)
    static let macroGreen = Color(red: 48/255, green: 209/255, blue: 88/255) // Apple 原廠相機微距翠綠 (#30D158)
}
