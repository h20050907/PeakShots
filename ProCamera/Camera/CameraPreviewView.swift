import SwiftUI
import AVFoundation
import AVKit

struct CameraPreviewView: UIViewRepresentable {
    @ObservedObject var camera: CameraManager
    
    class VideoPreviewUIView: UIView, UIGestureRecognizerDelegate {
        var onHardwareCapture: (() -> Void)?
        var onTapFocus: ((CGPoint, CGPoint) -> Void)?
        var onDoubleTap: (() -> Void)?
        var isStyleMode: Bool = false
        var onSwipeLeft: (() -> Void)?
        var onSwipeRight: (() -> Void)?
        var onContrastUp: (() -> Void)?
        var onContrastDown: (() -> Void)?
        var onSaturationUp: (() -> Void)?
        var onSaturationDown: (() -> Void)?
        
        private var eventInteraction: AVCaptureEventInteraction?
        private var panGesture: UIPanGestureRecognizer?
        private var panStartLocation: CGPoint = .zero
        private var panGestureAxis: PanAxis = .none
        
        private enum PanAxis {
            case none
            case horizontal
            case vertical
        }
        
        override class var layerClass: AnyClass {
            return AVCaptureVideoPreviewLayer.self
        }
        
        var videoPreviewLayer: AVCaptureVideoPreviewLayer {
            return layer as! AVCaptureVideoPreviewLayer
        }
        
        override init(frame: CGRect) {
            super.init(frame: frame)
            setupInteractions()
        }
        
        required init?(coder: NSCoder) {
            super.init(coder: coder)
            setupInteractions()
        }
        
        private func setupInteractions() {
            // 1. iPhone 16 / 17 Pro Max 實體「相機控制 (Camera Control)」按鍵拍照與喚醒支援
            let interaction = AVCaptureEventInteraction { [weak self] event in
                if event.phase == .ended {
                    self?.onHardwareCapture?()
                }
            }
            interaction.isEnabled = true
            addInteraction(interaction)
            self.eventInteraction = interaction
            
            // 2. 點擊觀景窗任意位置進行對焦
            let tapGesture = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
            tapGesture.numberOfTapsRequired = 1
            
            // 3. 連點兩下切換風格模式 (Style Mode)
            let doubleTapGesture = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
            doubleTapGesture.numberOfTapsRequired = 2
            tapGesture.require(toFail: doubleTapGesture)
            
            // 4. 在風格模式下滑動控制：水平滑動切換濾鏡；左半邊垂直滑動改變飽和度，右半邊垂直滑動改變對比度
            let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
            pan.cancelsTouchesInView = false
            pan.delegate = self
            
            addGestureRecognizer(tapGesture)
            addGestureRecognizer(doubleTapGesture)
            addGestureRecognizer(pan)
            self.panGesture = pan
        }
        
        @objc private func handleTap(_ recognizer: UITapGestureRecognizer) {
            let layerPoint = recognizer.location(in: self)
            let devicePoint = videoPreviewLayer.captureDevicePointConverted(fromLayerPoint: layerPoint)
            onTapFocus?(devicePoint, layerPoint)
        }
        
        @objc private func handleDoubleTap(_ recognizer: UITapGestureRecognizer) {
            onDoubleTap?()
        }
        
        @objc private func handlePan(_ recognizer: UIPanGestureRecognizer) {
            guard isStyleMode else { return }
            
            switch recognizer.state {
            case .began:
                panStartLocation = recognizer.location(in: self)
                panGestureAxis = .none
                
            case .changed:
                let translation = recognizer.translation(in: self)
                
                if panGestureAxis == .none {
                    // 死區判斷：當手指移動超過 6pt 時判定主軸為水平或垂直
                    if abs(translation.x) >= 6 || abs(translation.y) >= 6 {
                        if abs(translation.x) > abs(translation.y) {
                            panGestureAxis = .horizontal
                        } else {
                            panGestureAxis = .vertical
                        }
                    } else {
                        return
                    }
                }
                
                if panGestureAxis == .horizontal {
                    let threshold: CGFloat = 36.0
                    if translation.x <= -threshold {
                        onSwipeLeft?()
                        recognizer.setTranslation(.zero, in: self)
                    } else if translation.x >= threshold {
                        onSwipeRight?()
                        recognizer.setTranslation(.zero, in: self)
                    }
                } else if panGestureAxis == .vertical {
                    let threshold: CGFloat = 28.0
                    let isLeftSide = panStartLocation.x < bounds.width / 2.0
                    
                    if translation.y <= -threshold {
                        // 往上滑動：數值調高 (左半邊飽和度，右半邊對比度)
                        if isLeftSide {
                            onSaturationUp?()
                        } else {
                            onContrastUp?()
                        }
                        recognizer.setTranslation(.zero, in: self)
                    } else if translation.y >= threshold {
                        // 往下滑動：數值調低 (左半邊飽和度，右半邊對比度)
                        if isLeftSide {
                            onSaturationDown?()
                        } else {
                            onContrastDown?()
                        }
                        recognizer.setTranslation(.zero, in: self)
                    }
                }
                
            case .ended, .cancelled:
                panGestureAxis = .none
                
            default:
                break
            }
        }
        
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            return true
        }
        
        // 黑柔與風格濾鏡即時預覽層：顯示合成後的即時預覽畫面 (100% 不透明、停用隱式動畫，防切換閃爍)
        private let mistLayer: CALayer = {
            let l = CALayer()
            l.contentsGravity = .resizeAspect
            l.isHidden = true
            l.masksToBounds = true
            l.isOpaque = true
            l.backgroundColor = UIColor.black.cgColor
            l.actions = [
                "contents": NSNull(),
                "hidden": NSNull(),
                "opacity": NSNull(),
                "bounds": NSNull(),
                "position": NSNull(),
                "sublayers": NSNull()
            ]
            return l
        }()
        
        func setMistImage(_ image: CGImage?) {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            if mistLayer.superlayer == nil {
                mistLayer.frame = bounds
                layer.addSublayer(mistLayer)
            }
            if let image = image {
                mistLayer.contents = image
                if mistLayer.isHidden {
                    mistLayer.isHidden = false
                }
            } else {
                mistLayer.isHidden = true
                mistLayer.contents = nil
            }
            CATransaction.commit()
        }
        
        override func layoutSubviews() {
            super.layoutSubviews()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            mistLayer.frame = bounds
            videoPreviewLayer.frame = bounds
            // 保持原生 4:3 完整感光元件畫幅，不裁切畫面
            videoPreviewLayer.videoGravity = .resizeAspect
            CATransaction.commit()
        }
    }
    
    func makeUIView(context: Context) -> VideoPreviewUIView {
        let view = VideoPreviewUIView()
        view.backgroundColor = .black
        view.videoPreviewLayer.session = camera.session
        view.videoPreviewLayer.videoGravity = .resizeAspect
        
        view.isStyleMode = camera.isStyleMode
        view.onSwipeLeft = { [weak camera] in
            guard let camera = camera, camera.isStyleMode else { return }
            camera.nextFilter()
        }
        view.onSwipeRight = { [weak camera] in
            guard let camera = camera, camera.isStyleMode else { return }
            camera.previousFilter()
        }
        view.onContrastUp = { [weak camera] in
            guard let camera = camera, camera.isStyleMode else { return }
            camera.increaseContrast()
        }
        view.onContrastDown = { [weak camera] in
            guard let camera = camera, camera.isStyleMode else { return }
            camera.decreaseContrast()
        }
        view.onSaturationUp = { [weak camera] in
            guard let camera = camera, camera.isStyleMode else { return }
            camera.increaseSaturation()
        }
        view.onSaturationDown = { [weak camera] in
            guard let camera = camera, camera.isStyleMode else { return }
            camera.decreaseSaturation()
        }
        
        view.onHardwareCapture = { [weak camera] in
            camera?.capturePhoto()
        }
        
        view.onTapFocus = { [weak camera] devicePoint, viewPoint in
            camera?.setFocus(at: devicePoint, viewPoint: viewPoint)
        }
        
        view.onDoubleTap = { [weak camera] in
            guard let camera = camera else { return }
            HapticService.shared.buttonTap()
            withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                camera.isStyleMode.toggle()
            }
        }
        
        camera.mistPreviewHandler = { [weak view] image in
            view?.setMistImage(image)
        }
        
        DispatchQueue.main.async {
            camera.bindPreviewLayer(view.videoPreviewLayer, containerView: view)
        }
        
        return view
    }
    
    func updateUIView(_ uiView: VideoPreviewUIView, context: Context) {
        uiView.isStyleMode = camera.isStyleMode
        if uiView.videoPreviewLayer.session != camera.session {
            uiView.videoPreviewLayer.session = camera.session
            camera.bindPreviewLayer(uiView.videoPreviewLayer, containerView: uiView)
        }
    }
}
