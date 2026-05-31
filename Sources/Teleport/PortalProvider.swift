#if canImport(UIKit)
import SwiftUI

/// Installs the default `root` host as a full-screen overlay above your content, so that
/// `Portal(hostName: "root")` and ``usePortal(_:)`` work out of the box and overlays draw
/// above everything else.
///
/// Wrap your root view once:
///
/// ```swift
/// PortalProvider {
///   ContentView()
/// }
/// ```
public struct PortalProvider<Content: View>: View {
  private let content: Content

  public init(@ViewBuilder content: () -> Content) {
    self.content = content()
  }

  public var body: some View {
    content
      .overlay {
        PortalHost(PortalRegistry.rootHostName)
          .ignoresSafeArea()
      }
  }
}

public extension View {
  /// Wraps the view in a ``PortalProvider``, adding the default `root` host overlay.
  func portalProvider() -> some View {
    PortalProvider { self }
  }
}
#endif
