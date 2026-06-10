#if canImport(UIKit)
import UIKit
import Observation

/// The process-wide directory that connects portals to their hosts.
///
/// Mirrors the native registry in react-native-teleport: a 1:1 `name → host` map with
/// last-writer-wins semantics and identity-guarded removal, plus a weak list of portals
/// notified when a host appears or disappears.
///
/// Host availability is derived from the (weak) host reference, so it self-heals: if a host
/// is deallocated without a clean teardown, it simply stops being available — there is no
/// reference count to drift out of sync.
///
/// The registry is `@MainActor` (all view access happens on the main thread) and
/// `@Observable`, so reading ``isHostAvailable(_:)`` / ``host(named:)`` inside a SwiftUI
/// `body` updates the view automatically when hosts mount or unmount.
@MainActor
@Observable
public final class PortalRegistry {
  /// The shared registry. There is one directory per process.
  public static let shared = PortalRegistry()

  /// The name of the default host installed by ``PortalProvider``.
  public static let rootHostName = "root"

  /// Current host per name (last-writer-wins) with the owner's identity token. Observed, so
  /// SwiftUI views that read availability re-render when a host registers or unregisters.
  private var hostBoxes: [String: (host: WeakHost, token: PortalInstanceID)] = [:]

  /// Every live portal, weakly held and compacted on access.
  @ObservationIgnored private var portals: [WeakPortal] = []

  /// One content overlay per presentation, where teleported SwiftUI content is hosted. The overlay
  /// is *not* a child of the presentation's view controller (its view lives above that controller's
  /// view as a sibling — see ``overlayController(forSlotView:)``), so nothing else owns it; the
  /// registry holds it strongly and evicts it once its presentation is gone.
  @ObservationIgnored private var overlays: [ObjectIdentifier: OverlayBox] = [:]

  private init() {}

  /// A strongly-held overlay plus a weak handle on the presentation it belongs to, so the overlay
  /// can be torn down when that presentation deallocates.
  private struct OverlayBox {
    let overlay: PortalOverlayController
    weak var container: UIViewController?
  }

  // MARK: - Hosts

  func registerHost(_ host: PortalHostView, name: String, token: PortalInstanceID) {
    hostBoxes[name] = (WeakHost(value: host), token)
    notifyPortals(for: name)
  }

  func unregisterHost(name: String, token: PortalInstanceID) {
    // Only clear the slot if we still own it — a newer host may have taken the name.
    guard hostBoxes[name]?.token == token else { return }
    hostBoxes[name] = nil
    notifyPortals(for: name)
  }

  /// The host currently registered under `name`, or `nil` if none is mounted.
  public func host(named name: String) -> PortalHostView? {
    hostBoxes[name]?.host.value
  }

  /// Whether a ``PortalHost`` with the given name is currently mounted.
  ///
  /// Reading this inside a SwiftUI `body` registers a dependency, so the view re-renders when
  /// the host mounts or unmounts.
  public func isHostAvailable(_ name: String) -> Bool {
    host(named: name) != nil
  }

  // MARK: - Content overlay

  /// The box-none content overlay for the presentation that `slotView` lives in (the app's root,
  /// or a modal). Teleported SwiftUI content lives here permanently and is only re-positioned, so
  /// it never leaves the view hierarchy (which would reset its state). Anchoring to the
  /// presentation root — not just the window — lets content draw above a modal that hosts a
  /// ``PortalHost`` of its own.
  func overlayController(forSlotView slotView: UIView) -> PortalOverlayController? {
    evictStaleOverlays()
    guard let container = slotView.nearestViewController?.portalTopmostContainer else { return nil }
    let key = ObjectIdentifier(container)
    if let box = overlays[key], box.container === container, box.overlay.view.superview != nil {
      return box.overlay
    }
    overlays[key]?.overlay.view.removeFromSuperview()

    // Host the overlay as a sibling *above* the container's view, not as a subview of it. In a
    // SwiftUI app the presentation's topmost container is a `UIHostingController`, and adding
    // subviews directly to a hosting controller's view is unsupported (it logs a warning and can
    // corrupt the managed hierarchy). The container's superview — the window for the app root, or
    // the presentation container for a modal — is an ordinary view we can safely add to.
    // Constraining the overlay to the container's edges keeps the exact same full-presentation
    // coverage, layered just above it, and since modals are presented above all existing window
    // subviews the root overlay still sits *below* a later modal — matching the documented z-order.
    //
    // Because the overlay's root view lives *outside* the container's view, the overlay can't be a
    // child view controller of the container (UIKit forbids a child whose view escapes its parent's
    // subtree). So the registry owns it directly and evicts it once its presentation is gone.
    guard let anchor = container.view.superview else {
      return nil  // Container not in a window yet — retry on the next layout/update.
    }

    let overlay = PortalOverlayController()
    overlay.view.translatesAutoresizingMaskIntoConstraints = false
    anchor.addSubview(overlay.view)
    NSLayoutConstraint.activate([
      overlay.view.leadingAnchor.constraint(equalTo: container.view.leadingAnchor),
      overlay.view.trailingAnchor.constraint(equalTo: container.view.trailingAnchor),
      overlay.view.topAnchor.constraint(equalTo: container.view.topAnchor),
      overlay.view.bottomAnchor.constraint(equalTo: container.view.bottomAnchor),
    ])
    overlays[key] = OverlayBox(overlay: overlay, container: container)
    return overlay
  }

  /// Drops overlays whose presentation has been deallocated, tearing their views out of the window.
  private func evictStaleOverlays() {
    for (key, box) in overlays where box.container == nil {
      box.overlay.view.removeFromSuperview()
      overlays[key] = nil
    }
  }

  // MARK: - Portals

  func registerPortal(_ portal: any PortalObserving) {
    compactPortals()
    portals.append(WeakPortal(value: portal))
  }

  func unregisterPortal(_ portal: any PortalObserving) {
    portals.removeAll { $0.value == nil || $0.value === portal }
  }

  /// Hides the currently-mounted portal(s) named `name` that target `hostName`.
  ///
  /// This is a *one-shot* hide of the instances that exist right now, mirroring
  /// react-native-teleport: a portal with the same name mounted later is unaffected.
  public func removePortal(named name: String, from hostName: String = rootHostName) {
    compactPortals()
    for box in portals {
      guard let portal = box.value else { continue }
      if portal.portalName == name, portal.portalHostName == hostName {
        portal.setPortalRemoved(true)
      }
    }
  }

  /// Notifies portals targeting `name` that their host's screen has *begun* leaving (pop/dismiss/
  /// cover). Called from the host's view controller `viewWillDisappear`, so portals can react at the
  /// start of the transition rather than when the host finally unregisters at the end.
  func hostWillDisappear(named name: String, coordinator: UIViewControllerTransitionCoordinator?) {
    compactPortals()
    for box in portals {
      guard let portal = box.value, portal.portalHostName == name else { continue }
      portal.hostWillDisappear(coordinator: coordinator)
    }
  }

  // MARK: - Notification

  private func notifyPortals(for hostName: String) {
    compactPortals()
    for box in portals {
      guard let portal = box.value, portal.portalHostName == hostName else { continue }
      portal.hostAvailabilityDidChange(for: hostName)
    }
  }

  private func compactPortals() {
    portals.removeAll { $0.value == nil }
  }
}
#endif
