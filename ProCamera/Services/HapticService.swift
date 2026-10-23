import UIKit

final class HapticService {
    static let shared = HapticService()
    
    private let selectionFeedback = UISelectionFeedbackGenerator()
    private let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private let mediumImpact = UIImpactFeedbackGenerator(style: .medium)
    private let rigidImpact = UIImpactFeedbackGenerator(style: .rigid)
    private let heavyImpact = UIImpactFeedbackGenerator(style: .heavy)
    private let notificationFeedback = UINotificationFeedbackGenerator()
    
    init() {
        selectionFeedback.prepare()
        lightImpact.prepare()
        rigidImpact.prepare()
    }
    
    /// 滾輪刻度微震動
    func tick() {
        selectionFeedback.selectionChanged()
    }
    
    /// 滑過 iPhone 原生光學畫質焦段時的強烈機械段落震動
    func opticalDetent() {
        rigidImpact.prepare()
        rigidImpact.impactOccurred(intensity: 1.0)
    }
    
    /// 按下快門時的快門簾震動反饋
    func shutter() {
        heavyImpact.prepare()
        heavyImpact.impactOccurred(intensity: 0.9)
    }
    
    /// 成功拍照通知反饋
    func captureSuccess() {
        notificationFeedback.notificationOccurred(.success)
    }
    
    /// 警告或禁止反饋
    func warning() {
        notificationFeedback.notificationOccurred(.warning)
    }
    
    /// 一般按鈕點擊
    func buttonTap() {
        lightImpact.impactOccurred(intensity: 0.7)
    }
}
