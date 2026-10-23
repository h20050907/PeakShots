import SwiftUI
import AVFoundation
import AVKit

struct CameraPreviewView: UIViewRepresentable {
    @ObservedObject var camera: CameraManager
    
    class VideoPreviewUIView: UIView {
        var onHardwareCapture: (() -> Void)?
        var onTapFocus: ((CGPoint, CGPoint) -> Void)?
        var onDoubleTap: (() -> Void)?
        private var eventInteraction: AVCaptureEventInteraction?
        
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
            
            addGestureRecognizer(tapGesture)
            addGestureRecognizer(doubleTapGesture)
        }
        
        @objc private func handleTap(_ recognizer: UITapGestureRecognizer) {
            let layerPoint = recognizer.location(in: self)
            let devicePoint = videoPreviewLayer.captureDevicePointConverted(fromLayerPoint: layerPoint)
            onTapFocus?(devicePoint, layerPoint)
        }
        
        @objc private func handleDoubleTap(_ recognizer: UITapGestureRecognizer) {
            onDoubleTap?()
        }
        
        override func layoutSubviews() {
            super.layoutSubviews()
            videoPreviewLayer.frame = bounds
            // 保持原生 4:3 完整感光元件畫幅，不裁切畫面
            videoPreviewLayer.videoGravity = .resizeAspect
        }
    }
    
    func makeUIView(context: Context) -> VideoPreviewUIView {
        let view = VideoPreviewUIView()
        view.backgroundColor = .black
        view.videoPreviewLayer.session = camera.session
        view.videoPreviewLayer.videoGravity = .resizeAspect
        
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
        
        DispatchQueue.main.async {
            camera.bindPreviewLayer(view.videoPreviewLayer, containerView: view)
        }
        
        return view
    }
    
    func updateUIView(_ uiView: VideoPreviewUIView, context: Context) {
        if uiView.videoPreviewLayer.session != camera.session {
            uiView.videoPreviewLayer.session = camera.session
            camera.bindPreviewLayer(uiView.videoPreviewLayer, containerView: uiView)
        }
    }
}
