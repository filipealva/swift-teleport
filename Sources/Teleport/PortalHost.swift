#if canImport(UIKit)
import SwiftUI

/// A SwiftUI destination for teleported ``Portal`` content.
///
/// Place it where you want portal content to appear — typically a full-screen overlay:
///
/// ```swift
/// ZStack {
///   MyScreen()
///   PortalHost("overlay").ignoresSafeArea()
/// }
/// ```
///
/// The host registers under `name` while it is on screen and is transparent to touches except
/// where teleported content sits. A `Portal` positions its content over this host without
/// moving it into the host's view tree, so the content keeps its state.
public struct PortalHost: UIViewControllerRepresentable {
  private let name: String

  /// Creates a host registered under `name`.
  public init(_ name: String) {
    self.name = name
  }

  public func makeUIViewController(context: Context) -> PortalHostController {
    PortalHostController(name: name)
  }

  public func updateUIViewController(_ controller: PortalHostController, context: Context) {
    controller.hostView.name = name
  }

  public static func dismantleUIViewController(_ controller: PortalHostController, coordinator: ()) {
    // Drop the registration even if the host is torn down while still in a window.
    controller.hostView.name = nil
  }
}

/// Hosts a ``PortalHostView`` as a view controller's root view. Being a controller lets it observe
/// `viewWillDisappear` — the *start* of its screen leaving (a navigation pop, a dismiss, or being
/// covered) — so teleported content that lives in the overlay can dismiss its keyboard and slide
/// out together with the screen, instead of only finding out when the host unregisters at the end.
public final class PortalHostController: UIViewController {
  let hostView: PortalHostView

  init(name: String) {
    hostView = PortalHostView(name: name)
    super.init(nibName: nil, bundle: nil)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

  public override func loadView() {
    view = hostView
  }

  public override func viewWillDisappear(_ animated: Bool) {
    super.viewWillDisappear(animated)
    guard let name = hostView.name else { return }
    PortalRegistry.shared.hostWillDisappear(named: name, coordinator: transitionCoordinator)
  }
}
#endif
