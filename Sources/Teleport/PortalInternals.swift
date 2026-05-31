#if canImport(UIKit)
import Foundation
import UIKit

// MARK: - Instance identity

/// A stable, unique identity for a single portal or host instance.
///
/// Used to (a) guard host de-registration so a torn-down host cannot evict a newer host that
/// already claimed the same name, and (b) track per-instance removal state.
struct PortalInstanceID: Hashable, Sendable {
  private let raw = UUID()
}

// MARK: - Weak storage

/// A weak reference to a host, so the registry never keeps a dead host alive.
struct WeakHost {
  weak var value: PortalHostView?
}

/// A weak reference to a portal observer, so the registry never keeps a dead portal alive.
struct WeakPortal {
  weak var value: (any PortalObserving)?
}

/// A weak reference to a per-window content overlay.
struct WeakOverlay {
  weak var value: PortalOverlayController?
}

// MARK: - Passthrough container

/// A "box-none" container: transparent to touches on empty areas, while its subviews stay
/// interactive. Teleported content lives inside one of these so floating content never
/// blocks the views beneath it.
final class PassthroughView: UIView {
  override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
    let hit = super.hitTest(point, with: event)
    return hit === self ? nil : hit
  }
}

// MARK: - Portal observing

/// Adopted by anything that can be teleported (the UIKit `PortalView` and the SwiftUI bridge
/// coordinator). The registry uses it to notify portals when their host appears or disappears,
/// and to honour `removePortal`.
@MainActor
protocol PortalObserving: AnyObject {
  /// Stable identity for removal tracking.
  var portalInstanceID: PortalInstanceID { get }
  /// The portal's own name, matched by `removePortal(named:)`.
  var portalName: String? { get }
  /// The name of the host this portal currently targets.
  var portalHostName: String? { get }
  /// Called when a host with the given name registers or unregisters.
  func hostAvailabilityDidChange(for hostName: String)
  /// Hides or restores this portal's content (one-shot hide).
  func setPortalRemoved(_ removed: Bool)
}
#endif
