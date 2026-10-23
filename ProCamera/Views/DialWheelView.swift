import SwiftUI

/// 專業機械刻度轉盤組件 (120Hz 連續無段跟手阻尼 + 慣性滑動 + 刻度微震動)
struct DialWheelView: View {
    let title: String
    let items: [String]
    @Binding var selectedIndex: Int
    var defaultIndex: Int = 0
    var wheelHeight: CGFloat = 178.0
    var onSelectionChanged: ((Int) -> Void)? = nil
    
    // 連續浮點位置：拖曳時 1:1 無段平滑跟手，放開時自動吸附至整數刻度
    @State private var continuousIndex: CGFloat? = nil
    @State private var dragStartFloatIndex: CGFloat? = nil
    
    // 每個刻度的視覺高度間距與滑動靈敏度 (單次大拇指滑動約 120pt 即可從 1/8000 直達 1s)
    private let itemSpacing: CGFloat = 26.0
    private let dragSensitivity: CGFloat = 9.2 // 每滑動 9.2pt 切換一格，一指到底即可跨完所有快門檔位
    
    var body: some View {
        let activeFloatIndex = continuousIndex ?? CGFloat(selectedIndex)
        
        VStack(spacing: 5) {
            // 轉盤名稱標題 (點擊標題可快速歸零至預設檔位：AUTO 或 0.0 EV)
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
                        .font(.system(size: 10, weight: .heavy, design: .monospaced))
                        .foregroundColor(.amberGold)
                        .tracking(1.0)
                    if selectedIndex != defaultIndex {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundColor(.amberGold.opacity(0.85))
                    }
                }
            }
            .buttonStyle(.plain)
            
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
                                dragStartFloatIndex != nil ? Color.amberGold.opacity(0.55) : Color.white.opacity(0.16),
                                lineWidth: 1
                            )
                    )
                
                // 中央琥珀金指示窗與指針
                HStack(spacing: 0) {
                    Rectangle()
                        .fill(Color.amberGold)
                        .frame(width: 6, height: 2.2)
                    Spacer()
                    Rectangle()
                        .fill(Color.amberGold)
                        .frame(width: 6, height: 2.2)
                }
                .frame(height: itemSpacing)
                .background(Color.amberGold.opacity(0.13))
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(Color.amberGold.opacity(0.45), lineWidth: 0.8)
                )
                
                // 滾輪刻度列表 (以連續浮點 activeFloatIndex 計算偏移，徹底消除跳格卡頓)
                let centerCalculation = (CGFloat(items.count - 1) / 2.0 - activeFloatIndex) * itemSpacing
                
                VStack(spacing: 0) {
                    ForEach(0..<items.count, id: \.self) { idx in
                        let floatDist = abs(CGFloat(idx) - activeFloatIndex)
                        let isSelected = (idx == selectedIndex)
                        let proximity = max(0.0, 1.0 - floatDist / 2.5)
                        
                        HStack(spacing: 6) {
                            // 機械刻度線
                            Rectangle()
                                .fill(isSelected ? Color.amberGold : Color.white.opacity(0.22 + 0.35 * proximity))
                                .frame(width: isSelected ? 11 : (idx % 2 == 0 ? 7 : 4.5), height: isSelected ? 2.0 : 1.2)
                            
                            // 刻度數值
                            Text(items[idx])
                                .font(.system(size: isSelected ? 12.5 : 11,
                                              weight: isSelected ? .bold : .medium,
                                              design: .monospaced))
                                .foregroundColor(isSelected ? .amberGold : .white.opacity(0.30 + 0.48 * proximity))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.horizontal, 6)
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
            .frame(width: 86, height: wheelHeight)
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
