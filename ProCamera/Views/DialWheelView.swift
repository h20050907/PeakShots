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
        
        VStack(spacing: 4) {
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
                                .font(.system(size: isCompact ? 7.5 : 9, weight: .bold))
                                .foregroundColor(activeAccentColor.opacity(0.85))
                        }
                    }
                    .frame(height: 24)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            
            ZStack {
                // 轉盤金屬感背景底色 (在色溫/色調模式下呈現鮮豔飽滿的色彩漸層)
                RoundedRectangle(cornerRadius: 13)
                    .fill(
                        LinearGradient(
                            stops: [
                                .init(color: (topGlowColor ?? Color.black).opacity(topGlowColor != nil ? 0.20 : 0.94), location: 0.0),
                                .init(color: (topGlowColor ?? Color(white: 0.16)).opacity(topGlowColor != nil ? 0.07 : 0.94), location: 0.28),
                                .init(color: Color(white: 0.12).opacity(0.96), location: 0.50),
                                .init(color: (bottomGlowColor ?? Color(white: 0.16)).opacity(bottomGlowColor != nil ? 0.07 : 0.94), location: 0.72),
                                .init(color: (bottomGlowColor ?? Color.black).opacity(bottomGlowColor != nil ? 0.20 : 0.94), location: 1.0)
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
                                : AnyShapeStyle(dragStartFloatIndex != nil ? activeAccentColor.opacity(0.80) : Color.white.opacity(0.16)),
                                lineWidth: dragStartFloatIndex != nil ? 1.2 : 1.0
                            )
                            .shadow(color: (dragStartFloatIndex != nil && topGlowColor == nil) ? activeAccentColor.opacity(0.55) : Color.clear, radius: 8)
                    )
                
                // 拖曳調整時轉盤左右兩側高亮光暈效果 (EV/快門琥珀黃光，黑柔白光)
                if topGlowColor == nil {
                    HStack {
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(activeAccentColor)
                            .frame(width: 2.2, height: wheelHeight * 0.44)
                            .shadow(color: activeAccentColor.opacity(0.9), radius: 6, x: 1, y: 0)
                        Spacer()
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(activeAccentColor)
                            .frame(width: 2.2, height: wheelHeight * 0.44)
                            .shadow(color: activeAccentColor.opacity(0.9), radius: 6, x: -1, y: 0)
                    }
                    .opacity(dragStartFloatIndex != nil ? 1.0 : 0.0)
                    .animation(.easeInOut(duration: 0.16), value: dragStartFloatIndex != nil)
                    .allowsHitTesting(false)
                }
                
                // 中央指示窗與指針 (黑柔時往 100% 呈現呼吸柔焦光暈)
                HStack(spacing: 0) {
                    Rectangle()
                        .fill(activeAccentColor)
                        .frame(width: isCompact ? 5 : 7, height: 2.2)
                    Spacer()
                    Rectangle()
                        .fill(activeAccentColor)
                        .frame(width: isCompact ? 5 : 7, height: 2.2)
                }
                .frame(height: itemSpacing)
                .background(activeAccentColor.opacity(0.13))
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(activeAccentColor.opacity(0.45), lineWidth: 0.8)
                )
                .shadow(color: activeAccentColor.opacity(selectedGlow * 0.85), radius: selectedGlow * 7.0)
                
                // 滾輪刻度列表
                let centerCalculation = (CGFloat(items.count - 1) / 2.0 - activeFloatIndex) * itemSpacing
                
                VStack(spacing: 0) {
                    ForEach(0..<items.count, id: \.self) { idx in
                        let floatDist = abs(CGFloat(idx) - activeFloatIndex)
                        let isSelected = (idx == selectedIndex)
                        let proximity = max(0.0, 1.0 - floatDist / 2.5)
                        let itemColor = secondaryColorForIndex?(idx) ?? (isSelected ? activeAccentColor : Color.white.opacity(0.24 + 0.38 * proximity))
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
                                .foregroundColor(isSelected ? itemColor : Color.white.opacity(0.32 + 0.48 * proximity))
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
                
                // 上下邊緣光暈漸層與立體圓柱遮罩 (上下漸層變暗，3D 滾筒深度立體感)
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
                                .init(color: Color.black.opacity(0.96), location: 0.0),
                                .init(color: Color.black.opacity(0.72), location: 0.45),
                                .init(color: Color.clear, location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 54)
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
                                .init(color: Color.black.opacity(0.72), location: 0.55),
                                .init(color: Color.black.opacity(0.96), location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 54)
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
