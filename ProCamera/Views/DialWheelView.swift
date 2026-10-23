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
    
    // 連續浮點位置：拖曳時 1:1 無段平滑跟手，放開時自動吸附至整數刻度
    @State private var continuousIndex: CGFloat? = nil
    @State private var dragStartFloatIndex: CGFloat? = nil
    
    // 每個刻度的視覺高度間距與滑動靈敏度
    private let itemSpacing: CGFloat = 26.0
    private let dragSensitivity: CGFloat = 9.2
    
    var body: some View {
        let activeFloatIndex = continuousIndex ?? CGFloat(selectedIndex)
        let isCompact = (customWidth != nil && customWidth! < 60)
        let finalWidth = customWidth ?? 86.0
        let activeAccentColor = secondaryColorForIndex?(selectedIndex) ?? accentColor
        let selectedGlow = glowIntensityForIndex?(selectedIndex) ?? 0.0
        
        VStack(spacing: 5) {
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
                            .font(.system(size: isCompact ? 8.5 : 10, weight: .heavy, design: .monospaced))
                            .foregroundColor(activeAccentColor)
                            .tracking(isCompact ? 0.5 : 1.0)
                        if selectedIndex != defaultIndex {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: isCompact ? 6.5 : 8, weight: .bold))
                                .foregroundColor(activeAccentColor.opacity(0.85))
                        }
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            
            ZStack {
                // 轉盤金屬感背景底色
                RoundedRectangle(cornerRadius: 13)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.black.opacity(0.88),
                                Color(white: 0.15).opacity(0.88),
                                Color.black.opacity(0.88)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 13)
                            .stroke(
                                dragStartFloatIndex != nil ? activeAccentColor.opacity(0.55) : Color.white.opacity(0.16),
                                lineWidth: 1
                            )
                    )
                
                // 兩端大氣顏色漸層 (例如色溫轉盤頂部亮藍、底部亮橘；色調轉盤頂部亮綠、底部亮洋紅)
                if let topGlow = topGlowColor {
                    VStack {
                        LinearGradient(
                            colors: [topGlow.opacity(0.48), topGlow.opacity(0)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 54)
                        Spacer()
                    }
                    .allowsHitTesting(false)
                }
                
                if let bottomGlow = bottomGlowColor {
                    VStack {
                        Spacer()
                        LinearGradient(
                            colors: [bottomGlow.opacity(0), bottomGlow.opacity(0.48)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 54)
                    }
                    .allowsHitTesting(false)
                }
                
                // 中央指示窗與指針 (黑柔時往 100% 呈現呼吸柔焦光暈)
                HStack(spacing: 0) {
                    Rectangle()
                        .fill(activeAccentColor)
                        .frame(width: isCompact ? 4.5 : 6, height: 2.2)
                    Spacer()
                    Rectangle()
                        .fill(activeAccentColor)
                        .frame(width: isCompact ? 4.5 : 6, height: 2.2)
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
                        let itemColor = secondaryColorForIndex?(idx) ?? (isSelected ? activeAccentColor : Color.white.opacity(0.22 + 0.35 * proximity))
                        let itemGlow = glowIntensityForIndex?(idx) ?? 0.0
                        
                        HStack(spacing: isCompact ? 3.5 : 6) {
                            // 機械刻度線
                            Rectangle()
                                .fill(itemColor)
                                .frame(width: isSelected ? (isCompact ? 7.5 : 11) : (idx % 2 == 0 ? (isCompact ? 5 : 7) : (isCompact ? 3 : 4.5)), height: isSelected ? 2.0 : 1.2)
                                .shadow(color: itemColor.opacity(itemGlow * 0.9), radius: itemGlow * 6.0)
                            
                            // 刻度數值 (黑柔濾鏡愈接近 100% 光暈愈強烈)
                            Text(items[idx])
                                .font(.system(size: isCompact ? (isSelected ? 9.5 : 8.5) : (isSelected ? 12.5 : 11),
                                              weight: isSelected ? .bold : .medium,
                                              design: .monospaced))
                                .foregroundColor(isSelected ? itemColor : Color.white.opacity(0.30 + 0.48 * proximity))
                                .shadow(color: itemColor.opacity(itemGlow * 0.95), radius: itemGlow * 8.0)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                                .frame(maxWidth: .infinity, alignment: isCompact ? .center : .leading)
                        }
                        .padding(.horizontal, isCompact ? 3 : 6)
                        .frame(height: itemSpacing)
                        .scaleEffect(0.86 + 0.18 * max(0.0, 1.0 - floatDist / 2.0))
                    }
                }
                .offset(y: centerCalculation)
                .allowsHitTesting(false)
                
                // 上下邊緣漸層遮罩，營造立體滾輪圓柱感
                VStack {
                    LinearGradient(
                        colors: [Color.black.opacity(0.88), Color.black.opacity(0)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 34)
                    
                    Spacer()
                    
                    LinearGradient(
                        colors: [Color.black.opacity(0), Color.black.opacity(0.88)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 34)
                }
                .allowsHitTesting(false)
            }
            .frame(width: finalWidth, height: wheelHeight)
            .clipShape(RoundedRectangle(cornerRadius: 13))
            .contentShape(RoundedRectangle(cornerRadius: 13))
            .highPriorityGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if dragStartFloatIndex == nil {
                            dragStartFloatIndex = continuousIndex ?? CGFloat(selectedIndex)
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
                        
                        // 當跨過整數刻度時即時觸發機械震動與相機參數更新
                        let nearestIdx = max(0, min(items.count - 1, Int(round(clampedFloat))))
                        if nearestIdx != selectedIndex {
                            HapticService.shared.tick()
                            selectedIndex = nearestIdx
                            onSelectionChanged?(nearestIdx)
                        }
                    }
                    .onEnded { value in
                        let startFloat = dragStartFloatIndex ?? CGFloat(selectedIndex)
                        dragStartFloatIndex = nil
                        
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
                                    return
                                }
                            }
                            withAnimation(.spring(response: 0.2, dampingFraction: 0.85)) {
                                continuousIndex = nil
                            }
                            return
                        }
                        
                        // 加入自然慣性滑動 (Velocity Inertia)
                        let extraVelocityY = value.predictedEndTranslation.height - value.translation.height
                        let inertiaSteps = -extraVelocityY / (dragSensitivity * 3.2)
                        let currentFloat = continuousIndex ?? startFloat
                        let projectedFloat = currentFloat + max(-3.5, min(3.5, inertiaSteps))
                        let finalIdx = max(0, min(items.count - 1, Int(round(projectedFloat))))
                        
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
