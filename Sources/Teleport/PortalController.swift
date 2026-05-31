#if canImport(UIKit)
import SwiftUI

/// The Swift equivalent of react-native-teleport's `usePortal` hook.
///
/// Obtain one with ``usePortal(_:)`` and read ``isHostAvailable`` inside a SwiftUI `body`
/// to update automatically when the host mounts or unmounts:
///
/// ```swift
/// var body: some View {
///   let portal = usePortal("overlay")
///   if portal.isHostAvailable {
///     Portal(hostName: "overlay") { Toast() }
///   }
/// }
/// ```
@MainActor
public struct PortalController {
  /// The host this controller targets.
  public let hostName: String

  public init(hostName: String = PortalRegistry.rootHostName) {
    self.hostName = hostName
  }

  /// Whether the target host is currently mounted. Observable inside a SwiftUI `body`.
  public var isHostAvailable: Bool {
    PortalRegistry.shared.isHostAvailable(hostName)
  }

  /// One-shot hide of currently-mounted portals named `name` in this host.
  ///
  /// Does not prevent a portal with the same name from appearing later.
  public func removePortal(_ name: String) {
    PortalRegistry.shared.removePortal(named: name, from: hostName)
  }
}

/// Returns a ``PortalController`` for the given host (defaulting to the `root` host).
///
/// Read `isHostAvailable` inside a SwiftUI `body` so the view updates automatically when
/// the host mounts or unmounts.
@MainActor
public func usePortal(_ hostName: String = PortalRegistry.rootHostName) -> PortalController {
  PortalController(hostName: hostName)
}
#endif
