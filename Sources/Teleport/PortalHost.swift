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
public struct PortalHost: UIViewRepresentable {
  private let name: String

  /// Creates a host registered under `name`.
  public init(_ name: String) {
    self.name = name
  }

  public func makeUIView(context: Context) -> PortalHostView {
    PortalHostView(name: name)
  }

  public func updateUIView(_ uiView: PortalHostView, context: Context) {
    uiView.name = name
  }

  public static func dismantleUIView(_ uiView: PortalHostView, coordinator: ()) {
    // Drop the registration even if the view is torn down while still in a window.
    uiView.name = nil
  }
}
#endif
