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

// MARK: - Navigation transition following

/// Keeps teleported overlay content visually attached to a host while that host's view controller
/// is mid-transition (a navigation push/pop).
///
/// The SwiftUI `Portal` content lives in a per-presentation overlay anchored above the whole
/// presentation, so it does *not* sit inside the screen being pushed — its Auto Layout constraints
/// resolve to the host's *final* position the instant the host registers, making the content snap
/// into place while the rest of the screen is still sliding in. This follower bridges that gap: for
/// the duration of the transition it drives a translation transform on the content each frame so it
/// tracks the host's live (presentation-layer) position, then clears the transform when the
/// transition finishes and the constraint-based tracking is exact again.
///
/// It is purely cosmetic and self-healing: with no active transition it does nothing, and if either
/// view goes away it simply stops.
@MainActor
final class PortalTransitionFollower {
  private weak var content: UIView?
  private weak var tracked: UIView?
  private var displayLink: CADisplayLink?
  private var pendingReveal = false
  private var revealAlpha: CGFloat = 1

  /// Whether a follow is currently driving the content's transform.
  var isFollowing: Bool { displayLink != nil }

  /// Invoked every time an active follow ends (the transition finished or was superseded), after
  /// the transform has been reset. Lets the owner re-resolve constraint placement against the
  /// target's settled geometry.
  var onStop: (() -> Void)?

  /// Drives `content` to follow `tracked`'s on-screen motion (its slot or host) for the length of
  /// `coordinator`'s transition. Safe to call repeatedly — a new follow cancels any in-flight one.
  ///
  /// When `revealOnMove` is true the content is kept invisible until the first frame where the
  /// transition is actually displaced. This is for content *arriving* with a pushed screen: the
  /// transition's presentation values aren't committed yet on the frame the follow starts, so the
  /// content would otherwise flash for one frame at its final position before jumping to the
  /// screen's incoming edge. Content that is *leaving* (already on screen) passes false — it must
  /// stay visible and simply slide out.
  func follow(
    content: UIView,
    tracking tracked: UIView,
    during coordinator: UIViewControllerTransitionCoordinator,
    revealOnMove: Bool = false
  ) {
    stop()
    self.content = content
    self.tracked = tracked

    if revealOnMove {
      revealAlpha = content.alpha
      content.alpha = 0
      pendingReveal = true
    }

    let link = CADisplayLink(target: self, selector: #selector(step))
    link.add(to: .main, forMode: .common)
    displayLink = link
    step()  // Place it correctly on this frame, before the first display-link callback.

    _ = coordinator.animate(alongsideTransition: nil) { [weak self] _ in
      self?.stop()
    }
  }

  /// Cancels following and restores the content to its untransformed (constraint-driven) position.
  func stop() {
    let wasFollowing = displayLink != nil
    displayLink?.invalidate()
    displayLink = nil
    if pendingReveal {
      content?.alpha = revealAlpha
      pendingReveal = false
    }
    content?.transform = .identity
    content = nil
    tracked = nil
    if wasFollowing {
      onStop?()
    }
  }

  @objc private func step() {
    guard let content, let tracked, let window = tracked.window else {
      stop()
      return
    }
    // Self-heal: the tracked view's controller loses its transition coordinator the instant the
    // transition finishes, after which the constraints place it exactly. Stop here even if the
    // coordinator's completion block was never delivered (Apple does not guarantee it), so the
    // display link can never outlive the transition.
    if tracked.nearestViewController?.transitionCoordinator == nil {
      stop()
      return
    }
    let offset = Self.visualOffset(of: tracked, in: window)
    content.transform = CGAffineTransform(translationX: offset.x, y: offset.y)
    // Reveal once the transition is actually moving the content, so it appears mid-slide rather
    // than flashing at its final position first.
    if pendingReveal, abs(offset.x) + abs(offset.y) > 0.5 {
      content.alpha = revealAlpha
      pendingReveal = false
    }
  }

  /// How far `tracked` is currently *drawn* from where Auto Layout has placed it — i.e. the in-flight
  /// transition's offset. Read from the presentation layers so it reflects animation by the view or
  /// any ancestor (the navigation transition usually animates a container, not the view itself).
  private static func visualOffset(of view: UIView, in window: UIWindow) -> CGPoint {
    let model = view.convert(view.bounds, to: window)
    guard let presentation = view.layer.presentation() else { return .zero }
    let windowLayer = window.layer.presentation() ?? window.layer
    let visual = presentation.convert(view.bounds, to: windowLayer)
    return CGPoint(x: visual.minX - model.minX, y: visual.minY - model.minY)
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
  /// Called at the *start* of the targeted host's screen leaving (a pop/dismiss/cover), with that
  /// transition's coordinator if it is animated. Lets the portal dismiss a keyboard and slide its
  /// content out *with* the screen, instead of waiting for the host to unregister at the very end.
  func hostWillDisappear(coordinator: UIViewControllerTransitionCoordinator?)
  /// Hides or restores this portal's content (one-shot hide).
  func setPortalRemoved(_ removed: Bool)
}
#endif
