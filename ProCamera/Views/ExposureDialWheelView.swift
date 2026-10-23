import SwiftUI

/// 專用曝光與快門機械刻度轉盤組件 (完整複製自 DialWheelView，並鎖定可視視窗套用上下純黑漸層變暗效果)
struct ExposureDialWheelView: View {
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
    var isContinuous: Bool = false
    var onContinuousValue: ((CGFloat) -> Void)? = nil
    var externalValue: CGFloat? = nil
    
    @State private var continuousIndex: CGFloat? = nil
    @State private var dragStartFloatIndex: CGFloat? = nil
    @State private var lastContinuousFloat: CGFloat? = nil
    
    private let itemSpacing: CGFloat = 26.0
    var dragSensitivity: CGFloat = 13.0
    
    var body: some View {
        let activeFloatIndex = continuousIndex ?? CGFloat(selectedIndex)
        let isCompact = (customWidth != nil && customWidth! < 65)
        let finalWidth = customWidth ?? 100.0
        let activeAccentColor = secondaryColorForIndex?(selectedIndex) ?? accentColor
        let selectedGlow = glowIntensityForIndex?(selectedIndex) ?? 0.0
        
        VStack(spacing: 2) {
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
                // 1. 轉盤金屬感背景底色 (中心深灰，兩端深邃純黑，營造實體 3D 金屬圓柱立體感)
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
                
                // 2. 中央指示窗與指針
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
                
                // 3. 滾輪刻度列表 (鎖定於可視視窗高度 wheelHeight 套用 Alpha 漸層淡出)
                let centerCalculation = (CGFloat(items.count - 1) / 2.0 - activeFloatIndex) * itemSpacing
                
                ZStack {
                    VStack(spacing: 0) {
                        ForEach(0..<items.count, id: \.self) { idx in
                            let floatDist = abs(CGFloat(idx) - activeFloatIndex)
                            let isSelected = (idx == selectedIndex)
                            let proximity = max(0.0, 1.0 - floatDist / 3.2)
                            let textOpacity = isSelected ? 1.0 : max(0.0, 0.75 * pow(proximity, 1.2))
                            let tickOpacity = isSelected ? 1.0 : max(0.0, 0.65 * pow(proximity, 1.2))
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
                            .init(color: .black.opacity(0.75), location: 0.28),
                            .init(color: .black, location: 0.40),
                            .init(color: .black, location: 0.60),
                            .init(color: .black.opacity(0.75), location: 0.72),
                            .init(color: .black.opacity(0.12), location: 0.86),
                            .init(color: .clear, location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .allowsHitTesting(false)
                
                // 4. 上下邊緣深黑遮罩 (高度鎖定在可視視窗內，提供純黑漸層變暗效果)
                let maskHeight = wheelHeight * 0.42
                VStack {
                    LinearGradient(
                        stops: [
                            .init(color: Color.black, location: 0.0),
                            .init(color: Color.black.opacity(0.88), location: 0.38),
                            .init(color: Color.black.opacity(0.40), location: 0.72),
                            .init(color: Color.clear, location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: maskHeight)
                    
                    Spacer()
                    
                    LinearGradient(
                        stops: [
                            .init(color: Color.clear, location: 0.0),
                            .init(color: Color.black.opacity(0.40), location: 0.28),
                            .init(color: Color.black.opacity(0.88), location: 0.62),
                            .init(color: Color.black, location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: maskHeight)
                }
                .frame(width: finalWidth, height: wheelHeight)
                .allowsHitTesting(false)
            }
            .frame(width: finalWidth, height: wheelHeight)
            .clipShape(RoundedRectangle(cornerRadius: 13))
            .contentShape(RoundedRectangle(cornerRadius: 13))
            .highPriorityGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if dragStartFloatIndex == nil {
                            let initial = continuousIndex ?? CGFloat(selectedIndex)
                            dragStartFloatIndex = initial
                            lastContinuousFloat = initial
                        }
                        let startFloat = dragStartFloatIndex!
                        let deltaY = value.translation.height
                        let floatDelta = -deltaY / dragSensitivity
                        let unboundedFloat = startFloat + floatDelta
                        let currentVal = max(0.0, min(CGFloat(items.count - 1), unboundedFloat))
                        
                        continuousIndex = currentVal
                        onContinuousValue?(currentVal)
                        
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
