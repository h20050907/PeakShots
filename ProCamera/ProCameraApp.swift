import SwiftUI

class AppDelegate: NSObject, UIApplicationDelegate {
    // 鎖定為 LandscapeRight：手機頂部（動態島）朝左，充電孔在右邊
    static var orientationLock = UIInterfaceOrientationMask.landscapeRight
    
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        return AppDelegate.orientationLock
    }
}

@main
struct ProCameraApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    
    var body: some Scene {
        WindowGroup {
            MainCameraView()
                .preferredColorScheme(.dark)
        }
    }
}
