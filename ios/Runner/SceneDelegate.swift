import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  /// Copre l'app quando non è in primo piano: iOS fotografa la schermata per
  /// l'elenco delle app aperte, e un passaporto o un biglietto aperto si
  /// vedrebbe lì. Colore: `surface` del tema dell'app (lib/app/theme.dart).
  private var privacyCover: UIView?

  override func sceneWillResignActive(_ scene: UIScene) {
    super.sceneWillResignActive(scene)
    guard privacyCover == nil, let window = (scene as? UIWindowScene)?.windows.first(where: { $0.isKeyWindow }) else {
      return
    }
    let cover = UIView(frame: window.bounds)
    cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    cover.backgroundColor = UIColor { traits in
      traits.userInterfaceStyle == .dark
        ? UIColor(red: 0x0F / 255, green: 0x14 / 255, blue: 0x17 / 255, alpha: 1)
        : UIColor(red: 0xF6 / 255, green: 0xFA / 255, blue: 0xFE / 255, alpha: 1)
    }
    window.addSubview(cover)
    privacyCover = cover
  }

  override func sceneDidBecomeActive(_ scene: UIScene) {
    super.sceneDidBecomeActive(scene)
    privacyCover?.removeFromSuperview()
    privacyCover = nil
  }
}
