// Builds the window and installs the Teleport root host via .portalProvider().
import UIKit
import SwiftUI
import Teleport

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
  var window: UIWindow?

  func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    guard let windowScene = scene as? UIWindowScene else { return }
    let window = UIWindow(windowScene: windowScene)
    // DEMO_AUTODRIVE=shared boots straight into the UIKit demo for headless verification.
    if ProcessInfo.processInfo.environment["DEMO_AUTODRIVE"] == "shared" {
      window.rootViewController = SharedTransitionViewController()
    } else {
      window.rootViewController = UIHostingController(rootView: RootView().portalProvider())
    }
    self.window = window
    window.makeKeyAndVisible()
  }
}
