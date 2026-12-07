import SwiftUI
import UIKit

/// Приложение всегда вертикальное; горизонтальный режим разрешается только на время полного трейлера.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        OrientationLock.mask
    }
}

@MainActor
enum OrientationLock {
    nonisolated(unsafe) static var mask: UIInterfaceOrientationMask = .portrait

    /// Разрешает поворот (на время трейлера) или возвращает вертикальное положение.
    static func allowRotation(_ allowed: Bool) {
        mask = allowed ? .allButUpsideDown : .portrait
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
        if allowed {
            scene.windows.first?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
        } else {
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: .portrait))
            scene.windows.first?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
        }
    }
}
