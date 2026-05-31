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
    window.rootViewController = UIHostingController(rootView: RootView().portalProvider())
    self.window = window
    window.makeKeyAndVisible()
  }
}
